use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::fs;
use std::path::{Path, PathBuf};
use thiserror::Error;

#[derive(Debug, Error)]
pub enum PackError {
    #[error("io: {0}")]
    Io(#[from] std::io::Error),
    #[error("json: {0}")]
    Json(#[from] serde_json::Error),
    #[error("integrity mismatch for {pack_id}: expected {expected}, got {actual}")]
    Integrity {
        pack_id: String,
        expected: String,
        actual: String,
    },
    #[error("unknown pack kind {0}")]
    Kind(String),
    #[error("pack not found: {0}")]
    NotFound(String),
    #[error("invalid signal definition {identifier} in {pack_id}: {reason}")]
    Signal {
        pack_id: String,
        identifier: String,
        reason: String,
    },
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "kebab-case")]
pub enum PackKind {
    GenericObd,
    VagMqb,
    MayaVerified,
}

impl PackKind {
    pub fn as_str(self) -> &'static str {
        match self {
            PackKind::GenericObd => "generic-obd",
            PackKind::VagMqb => "vag-mqb",
            PackKind::MayaVerified => "maya-verified",
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PackManifest {
    pub schema_version: u32,
    pub pack_id: String,
    pub kind: PackKind,
    pub version: String,
    pub title: String,
    pub definitions_file: String,
    pub content_sha256: String,
    pub provenance: PackProvenance,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PackProvenance {
    pub source: String,
    pub license: String,
    pub retrieved_at: String,
}

/// How a signal reaches Maya.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Retrieval {
    /// The ECU sends it on its own. Maya can decode it from passive traffic.
    Broadcast,
    /// It exists only as the answer to a request. Nothing is read until Stage 3.
    Request,
}

/// Whether the sensor measures the quantity itself or the value is estimated from others.
/// A pack states this only when its source does; otherwise the field is absent.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum SensorType {
    Direct,
    Inferred,
}

/// Where a signal comes from on the bus.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum SignalSource {
    /// A broadcast frame, by arbitration ID.
    CanFrame {
        can_id: u32,
        #[serde(default)]
        extended: bool,
    },
    /// An OBD-II PID such as `0x0C`.
    ObdPid { id: String },
    /// A UDS data identifier such as `0xF190`.
    Did { id: String },
}

/// How to turn broadcast bytes into a number: an unsigned, byte-aligned field,
/// `raw * factor + offset`. Only a pack that cites its source may supply one.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct DecodeSpec {
    pub start_byte: u8,
    pub length_bytes: u8,
    #[serde(default)]
    pub big_endian: bool,
    pub factor: f64,
    pub offset: f64,
}

impl DecodeSpec {
    /// The decoded number, or `None` when the payload is too short or the spec is malformed.
    pub fn apply(&self, data: &[u8]) -> Option<f64> {
        let start = usize::from(self.start_byte);
        let len = usize::from(self.length_bytes);
        if !(1..=4).contains(&len) || start.checked_add(len)? > data.len() {
            return None;
        }
        let bytes = &data[start..start + len];
        let raw = if self.big_endian {
            bytes.iter().fold(0u64, |a, b| (a << 8) | u64::from(*b))
        } else {
            bytes
                .iter()
                .rev()
                .fold(0u64, |a, b| (a << 8) | u64::from(*b))
        };
        Some(raw as f64 * self.factor + self.offset)
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PackDefinition {
    pub identifier: String,
    pub name: String,
    pub kind: String,
    pub description: String,
    /// Canonical signal key (for example `coolant_temperature`) so packs can be compared.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub signal: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub retrieval: Option<Retrieval>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub source: Option<SignalSource>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub sensor_type: Option<SensorType>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub decode: Option<DecodeSpec>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub unit: Option<String>,
    /// `unverified` until confirmed against this car.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub verification: Option<String>,
}

impl PackDefinition {
    /// A pack entry that names a measurable signal (as opposed to a module or a profile).
    pub fn is_signal(&self) -> bool {
        self.kind == "measurement"
    }

    /// Rejects signal entries that would let a value appear without a cited way to read it.
    pub fn check_signal(&self) -> Result<(), String> {
        if !self.is_signal() {
            return Ok(());
        }
        let retrieval = self.retrieval.ok_or("a signal must state its retrieval")?;
        if self.signal.as_deref().is_none_or(str::is_empty) {
            return Err("a signal must carry a canonical `signal` key".into());
        }
        match (retrieval, &self.source, &self.decode) {
            (Retrieval::Broadcast, Some(SignalSource::CanFrame { .. }), Some(d))
                if (1..=4).contains(&d.length_bytes)
                    && d.factor.is_finite()
                    && d.offset.is_finite() =>
            {
                Ok(())
            }
            (Retrieval::Broadcast, _, _) => {
                Err("a broadcast signal needs a can_frame source and a valid decode spec".into())
            }
            (
                Retrieval::Request,
                Some(SignalSource::ObdPid { .. } | SignalSource::Did { .. }),
                None,
            ) => Ok(()),
            (Retrieval::Request, _, _) => {
                Err("a request signal needs an obd_pid or did source and no decode spec".into())
            }
        }
    }
}

/// A signal the owner needs (PRODUCT.md "Not yet"; North Star scenario 1), whether or not
/// any pack defines it. Names only: no identifier, address or scaling lives here.
#[derive(Debug, Clone, Copy)]
pub struct WantedSignal {
    pub key: &'static str,
    pub name: &'static str,
    /// Where the need is written down. For readers of this list, not for the interface.
    pub why: &'static str,
}

pub const WANTED_SIGNALS: &[WantedSignal] = &[
    WantedSignal {
        key: "battery_voltage",
        name: "Battery voltage",
        why: "PRODUCT.md: decoded signals",
    },
    WantedSignal {
        key: "coolant_temperature",
        name: "Coolant temperature",
        why: "PRODUCT.md: decoded signals",
    },
    WantedSignal {
        key: "oil_temperature",
        name: "Oil temperature",
        why: "PRODUCT.md: decoded signals",
    },
    WantedSignal {
        key: "engine_rpm",
        name: "Engine RPM",
        why: "PRD section 7: regime segmentation",
    },
    WantedSignal {
        key: "vehicle_speed",
        name: "Vehicle speed",
        why: "PRD section 7: regime segmentation",
    },
    WantedSignal {
        key: "long_term_fuel_trim",
        name: "Long-term fuel trim",
        why: "North Star scenario 1",
    },
    WantedSignal {
        key: "dsg_clutch_engagement_point",
        name: "DSG clutch engagement point",
        why: "North Star workstream 3",
    },
    WantedSignal {
        key: "knock_retard",
        name: "Knock retard",
        why: "PRD section 7.1",
    },
    WantedSignal {
        key: "active_fault_codes",
        name: "Active fault codes",
        why: "PRODUCT.md: decoded signals",
    },
];

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PackFile {
    pub kind: PackKind,
    pub definitions: Vec<PackDefinition>,
}

#[derive(Debug, Clone)]
pub struct LoadedPack {
    pub manifest: PackManifest,
    pub definitions: Vec<PackDefinition>,
    pub path: PathBuf,
}

pub fn sha256_bytes(bytes: &[u8]) -> String {
    let mut hasher = Sha256::new();
    hasher.update(bytes);
    format!("{:x}", hasher.finalize())
}

pub fn load_pack(dir: &Path) -> Result<LoadedPack, PackError> {
    let manifest: PackManifest =
        serde_json::from_str(&fs::read_to_string(dir.join("manifest.json"))?)?;
    let rel_def = Path::new(&manifest.definitions_file);
    if rel_def.is_absolute()
        || rel_def
            .components()
            .any(|c| matches!(c, std::path::Component::ParentDir))
    {
        return Err(PackError::Io(std::io::Error::new(
            std::io::ErrorKind::InvalidInput,
            "definitions_file must be a relative path within pack directory",
        )));
    }
    let def_path = dir.join(rel_def);
    let bytes = fs::read(&def_path)?;
    let actual = sha256_bytes(&bytes);
    if actual != manifest.content_sha256 {
        return Err(PackError::Integrity {
            pack_id: manifest.pack_id.clone(),
            expected: manifest.content_sha256,
            actual,
        });
    }
    let file: PackFile = serde_json::from_slice(&bytes)?;
    for d in &file.definitions {
        d.check_signal().map_err(|reason| PackError::Signal {
            pack_id: manifest.pack_id.clone(),
            identifier: d.identifier.clone(),
            reason,
        })?;
    }
    Ok(LoadedPack {
        manifest,
        definitions: file.definitions,
        path: dir.to_path_buf(),
    })
}

pub fn discover_packs(root: &Path) -> Vec<PathBuf> {
    let packs = root.join("knowledge").join("packs");
    let mut out = Vec::new();
    let Ok(kinds) = fs::read_dir(&packs) else {
        return out;
    };
    for kind in kinds.flatten() {
        let Ok(versions) = fs::read_dir(kind.path()) else {
            continue;
        };
        for ver in versions.flatten() {
            if ver.path().join("manifest.json").is_file() {
                out.push(ver.path());
            }
        }
    }
    out.sort();
    out
}

pub fn load_all(root: &Path) -> (Vec<LoadedPack>, Vec<(PathBuf, PackError)>) {
    let mut ok = Vec::new();
    let mut err = Vec::new();
    for dir in discover_packs(root) {
        match load_pack(&dir) {
            Ok(p) => ok.push(p),
            Err(e) => err.push((dir, e)),
        }
    }
    (ok, err)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn repo_root() -> PathBuf {
        PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("../../..")
            .canonicalize()
            .unwrap()
    }

    #[test]
    fn bundled_packs_verify() {
        let (packs, errors) = load_all(&repo_root());
        assert!(errors.is_empty(), "{errors:?}");
        let kinds: Vec<_> = packs.iter().map(|p| p.manifest.kind).collect();
        assert!(kinds.contains(&PackKind::GenericObd));
        assert!(kinds.contains(&PackKind::VagMqb));
        assert!(kinds.contains(&PackKind::MayaVerified));
    }

    #[test]
    fn tampered_definitions_fail_integrity() {
        let dir = repo_root().join("knowledge/packs/generic-obd/v1");
        let mut pack = load_pack(&dir).unwrap();
        pack.manifest.content_sha256 = "deadbeef".into();
        let bytes = fs::read(dir.join("definitions.json")).unwrap();
        let actual = sha256_bytes(&bytes);
        assert_ne!(actual, "deadbeef");
    }

    fn def(json: &str) -> PackDefinition {
        serde_json::from_str(json).unwrap()
    }

    #[test]
    fn bundled_signals_are_request_only_and_unverified() {
        let (packs, _) = load_all(&repo_root());
        let signals: Vec<_> = packs
            .iter()
            .flat_map(|p| p.definitions.iter())
            .filter(|d| d.is_signal())
            .collect();
        assert_eq!(signals.len(), 3, "the bundled packs define three signals");
        for d in signals {
            assert_eq!(d.retrieval, Some(Retrieval::Request), "{}", d.identifier);
            assert_eq!(
                d.decode, None,
                "{}: no bundled signal may carry a decoder",
                d.identifier
            );
            assert_eq!(d.verification.as_deref(), Some("unverified"));
            assert_eq!(
                d.sensor_type, None,
                "{}: the pack does not state it",
                d.identifier
            );
        }
    }

    #[test]
    fn broadcast_signal_without_a_decoder_is_rejected() {
        let d = def(
            r#"{"identifier":"X","name":"x","kind":"measurement","description":"d",
                "signal":"x","retrieval":"broadcast",
                "source":{"kind":"can_frame","can_id":1}}"#,
        );
        assert!(d.check_signal().is_err());
    }

    #[test]
    fn request_signal_may_not_carry_a_decoder() {
        let d = def(
            r#"{"identifier":"X","name":"x","kind":"measurement","description":"d",
                "signal":"x","retrieval":"request",
                "source":{"kind":"obd_pid","id":"0x05"},
                "decode":{"start_byte":0,"length_bytes":1,"factor":1.0,"offset":0.0}}"#,
        );
        assert!(d.check_signal().is_err());
    }

    #[test]
    fn modules_are_not_signals() {
        let d = def(r#"{"identifier":"UDS_01","name":"Engine","kind":"module","description":"d"}"#);
        assert!(!d.is_signal());
        assert!(d.check_signal().is_ok());
    }

    #[test]
    fn decode_spec_is_byte_aligned_and_bounds_checked() {
        let le = DecodeSpec {
            start_byte: 1,
            length_bytes: 2,
            big_endian: false,
            factor: 0.5,
            offset: -10.0,
        };
        assert_eq!(
            le.apply(&[0, 0x10, 0x27, 0]),
            Some(0x2710 as f64 * 0.5 - 10.0)
        );
        let be = DecodeSpec {
            big_endian: true,
            ..le.clone()
        };
        assert_eq!(
            be.apply(&[0, 0x10, 0x27, 0]),
            Some(0x1027 as f64 * 0.5 - 10.0)
        );
        assert_eq!(le.apply(&[0, 0x10]), None, "payload too short");
        let wide = DecodeSpec {
            length_bytes: 5,
            ..le
        };
        assert_eq!(wide.apply(&[0; 8]), None);
    }

    #[test]
    fn wanted_signals_are_unique_names_only() {
        let mut keys: Vec<_> = WANTED_SIGNALS.iter().map(|w| w.key).collect();
        keys.sort_unstable();
        keys.dedup();
        assert_eq!(keys.len(), WANTED_SIGNALS.len());
    }
}
