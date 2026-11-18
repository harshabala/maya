//! The digital twin: a versioned snapshot of one car's controllers and settings, and the
//! state that reads and rehearsed writes run against. Nothing here touches a bus. The daemon
//! may persist that state under its data directory; this module never writes the shipped snapshot.
//!
//! The only snapshot that ships is a placeholder built from the seed profile. Every field
//! the repository does not state is `unknown`, never a guess. A snapshot read from the car
//! will set `read_from_car` true; until then the label must say it was not.

use crate::{modules_for_kind, seed_profile};
use serde::{Deserialize, Serialize};

pub const SCHEMA_VERSION: u32 = 1;
pub const PLACEHOLDER_LABEL: &str = "Placeholder, not read from the car";

/// The literal `"unknown"` in a snapshot.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum Unknown {
    #[serde(rename = "unknown")]
    Unknown,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(untagged)]
pub enum Maybe<T> {
    Unknown(Unknown),
    Known(T),
}

impl<T> Maybe<T> {
    pub fn unknown() -> Self {
        Maybe::Unknown(Unknown::Unknown)
    }
    pub fn is_unknown(&self) -> bool {
        matches!(self, Maybe::Unknown(_))
    }
}

/// One adaptation channel. `synthetic` channels exist only in the placeholder twin.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Adaptation {
    pub channel: String,
    pub name: String,
    pub value: i64,
    pub unit: String,
    pub min: i64,
    pub max: i64,
    pub synthetic: bool,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Controller {
    pub logical_address: String,
    pub role: String,
    /// Where the address came from, as the profile states it.
    pub address_source: String,
    pub synthetic: bool,
    pub part_number: Maybe<String>,
    pub software_version: Maybe<String>,
    pub coding: Maybe<String>,
    pub adaptations: Maybe<Vec<Adaptation>>,
    pub fault_memory: Maybe<Vec<String>>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct TwinVehicle {
    pub nickname: String,
    pub make: String,
    pub model: String,
    pub generation: String,
    pub model_year: u16,
    pub engine: String,
    pub transmission: String,
    pub platform: String,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Twin {
    pub schema_version: u32,
    pub twin_id: String,
    pub label: String,
    pub placeholder: bool,
    pub read_from_car: bool,
    pub revision: u32,
    pub vehicle: TwinVehicle,
    pub controllers: Vec<Controller>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum TwinError {
    Invalid(String),
    NoSuchChannel,
    NotKnown(String),
    OutOfRange { min: i64, max: i64 },
    NothingToRollBack,
    Conflict,
}

impl std::fmt::Display for TwinError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            TwinError::Invalid(s) => write!(f, "invalid twin: {s}"),
            TwinError::NoSuchChannel => write!(f, "the twin has no such channel"),
            TwinError::NotKnown(s) => write!(f, "not known to the twin: {s}"),
            TwinError::OutOfRange { min, max } => write!(f, "value outside {min} to {max}"),
            TwinError::NothingToRollBack => write!(f, "nothing to roll back"),
            TwinError::Conflict => write!(f, "the twin changed since; refusing to roll back"),
        }
    }
}

impl Twin {
    /// The placeholder, built only from the seed profile and its module list. The one
    /// synthetic controller carries the stand-in channel the rehearsal flow needs.
    pub fn placeholder() -> Twin {
        let p = seed_profile();
        let mut controllers: Vec<Controller> = modules_for_kind("maya")
            .into_iter()
            .map(|m| Controller {
                logical_address: m.logical_address,
                role: m.role,
                address_source: m.source,
                synthetic: false,
                part_number: Maybe::unknown(),
                software_version: Maybe::unknown(),
                coding: Maybe::unknown(),
                adaptations: Maybe::unknown(),
                fault_memory: Maybe::unknown(),
            })
            .collect();
        controllers.push(Controller {
            logical_address: "SYN".into(),
            role: "SYNTHETIC rehearsal controller, not an ECU in the car".into(),
            address_source: "synthetic".into(),
            synthetic: true,
            part_number: Maybe::unknown(),
            software_version: Maybe::unknown(),
            coding: Maybe::unknown(),
            adaptations: Maybe::Known(vec![Adaptation {
                channel: "SYN-01".into(),
                name: "Comfort turn-signal blink count (SYNTHETIC stand-in)".into(),
                value: 3,
                unit: "blinks".into(),
                min: 1,
                max: 5,
                synthetic: true,
            }]),
            fault_memory: Maybe::unknown(),
        });
        Twin {
            schema_version: SCHEMA_VERSION,
            twin_id: "placeholder-maya".into(),
            label: PLACEHOLDER_LABEL.into(),
            placeholder: true,
            read_from_car: false,
            revision: 0,
            vehicle: TwinVehicle {
                nickname: p.nickname,
                make: p.make,
                model: p.model,
                generation: p.generation,
                model_year: p.model_year,
                engine: p.engine,
                transmission: p.transmission,
                platform: p.platform,
            },
            controllers,
        }
    }

    pub fn from_json(text: &str) -> Result<Twin, TwinError> {
        let twin: Twin =
            serde_json::from_str(text).map_err(|e| TwinError::Invalid(e.to_string()))?;
        twin.validate()?;
        Ok(twin)
    }

    pub fn validate(&self) -> Result<(), TwinError> {
        let bad = |s: &str| Err(TwinError::Invalid(s.into()));
        if self.schema_version != SCHEMA_VERSION {
            return bad("unsupported schema_version");
        }
        if self.placeholder == self.read_from_car {
            return bad("placeholder and read_from_car must disagree");
        }
        if self.placeholder && !self.label.to_lowercase().contains("not read from the car") {
            return bad("a placeholder label must say it was not read from the car");
        }
        let mut seen = Vec::new();
        for c in &self.controllers {
            if seen.contains(&&c.logical_address) {
                return bad("duplicate controller address");
            }
            seen.push(&c.logical_address);
            if self.placeholder && !c.synthetic {
                let all_unknown = c.part_number.is_unknown()
                    && c.software_version.is_unknown()
                    && c.coding.is_unknown()
                    && c.adaptations.is_unknown()
                    && c.fault_memory.is_unknown();
                if !all_unknown {
                    return bad("a placeholder may not state a value for a real controller");
                }
            }
            if let Maybe::Known(list) = &c.adaptations {
                let mut ch: Vec<&String> = Vec::new();
                for a in list {
                    if ch.contains(&&a.channel)
                        || a.min > a.max
                        || a.value < a.min
                        || a.value > a.max
                    {
                        return bad("adaptation channel duplicated or out of its range");
                    }
                    if self.placeholder && !(c.synthetic && a.synthetic) {
                        return bad(
                            "a placeholder may hold adaptation values only on synthetic channels",
                        );
                    }
                    ch.push(&a.channel);
                }
            }
        }
        Ok(())
    }
}

/// One applied change, enough to undo it.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Change {
    pub controller: String,
    pub channel: String,
    pub before: i64,
    pub after: i64,
    pub revision_before: u32,
    pub revision_after: u32,
}

/// The twin plus its change journal. Reads and rehearsed writes happen here.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct TwinState {
    pub twin: Twin,
    pub journal: Vec<Change>,
}

/// On-disk rehearsal. `schema_version` is the file's, not the twin's.
#[derive(Debug, Serialize, Deserialize)]
struct PersistedRehearsal {
    schema_version: u32,
    twin: Twin,
    journal: Vec<Change>,
}

impl TwinState {
    pub fn new(twin: Twin) -> Self {
        Self {
            twin,
            journal: Vec::new(),
        }
    }

    fn channel_mut(
        &mut self,
        controller: &str,
        channel: &str,
    ) -> Result<&mut Adaptation, TwinError> {
        let c = self
            .twin
            .controllers
            .iter_mut()
            .find(|c| c.logical_address == controller)
            .ok_or(TwinError::NoSuchChannel)?;
        match &mut c.adaptations {
            Maybe::Known(list) => list
                .iter_mut()
                .find(|a| a.channel == channel)
                .ok_or(TwinError::NoSuchChannel),
            Maybe::Unknown(_) => Err(TwinError::NotKnown(format!(
                "adaptations of controller {controller} are unknown"
            ))),
        }
    }

    pub fn adaptation(&self, controller: &str, channel: &str) -> Result<&Adaptation, TwinError> {
        let c = self
            .twin
            .controllers
            .iter()
            .find(|c| c.logical_address == controller)
            .ok_or(TwinError::NoSuchChannel)?;
        match &c.adaptations {
            Maybe::Known(list) => list
                .iter()
                .find(|a| a.channel == channel)
                .ok_or(TwinError::NoSuchChannel),
            Maybe::Unknown(_) => Err(TwinError::NotKnown(format!(
                "adaptations of controller {controller} are unknown"
            ))),
        }
    }

    /// A rehearsed write: changes the twin, and records how to undo it.
    pub fn apply(
        &mut self,
        controller: &str,
        channel: &str,
        value: i64,
    ) -> Result<Change, TwinError> {
        let revision_before = self.twin.revision;
        let a = self.channel_mut(controller, channel)?;
        if value < a.min || value > a.max {
            return Err(TwinError::OutOfRange {
                min: a.min,
                max: a.max,
            });
        }
        let before = a.value;
        a.value = value;
        self.twin.revision += 1;
        let change = Change {
            controller: controller.into(),
            channel: channel.into(),
            before,
            after: value,
            revision_before,
            revision_after: self.twin.revision,
        };
        self.journal.push(change.clone());
        Ok(change)
    }

    /// Undo the most recent change, only if nothing else has touched the channel since.
    pub fn rollback_last(&mut self) -> Result<Change, TwinError> {
        let last = self
            .journal
            .last()
            .cloned()
            .ok_or(TwinError::NothingToRollBack)?;
        let a = self.channel_mut(&last.controller, &last.channel)?;
        if a.value != last.after {
            return Err(TwinError::Conflict);
        }
        a.value = last.before;
        self.twin.revision = last.revision_before;
        self.journal.pop();
        Ok(last)
    }

    /// JSON for `<data_dir>/twin/rehearsal.json`. Not a car snapshot and not evidence.
    pub fn persisted_json(&self) -> Result<String, TwinError> {
        let file = PersistedRehearsal {
            schema_version: SCHEMA_VERSION,
            twin: self.twin.clone(),
            journal: self.journal.clone(),
        };
        serde_json::to_string_pretty(&file).map_err(|e| TwinError::Invalid(e.to_string()))
    }

    /// Load a rehearsal only if rolling its journal back restores `base` exactly.
    /// A file that invents a value, claims a car read, or will not undo is refused.
    pub fn from_persisted_json(text: &str, base: &Twin) -> Result<Self, TwinError> {
        let file: PersistedRehearsal =
            serde_json::from_str(text).map_err(|e| TwinError::Invalid(e.to_string()))?;
        if file.schema_version != SCHEMA_VERSION {
            return Err(TwinError::Invalid(
                "unsupported rehearsal schema_version".into(),
            ));
        }
        file.twin.validate()?;
        if file.twin.twin_id != base.twin_id || file.twin.placeholder != base.placeholder {
            return Err(TwinError::Invalid(
                "rehearsal is not for this twin snapshot".into(),
            ));
        }
        let current = TwinState {
            twin: file.twin,
            journal: file.journal,
        };
        let mut probe = current.clone();
        while !probe.journal.is_empty() {
            probe.rollback_last().map_err(|e| {
                TwinError::Invalid(format!("rehearsal journal does not roll back: {e}"))
            })?;
        }
        if probe.twin != *base {
            return Err(TwinError::Invalid(
                "rehearsal journal does not restore the shipped snapshot".into(),
            ));
        }
        Ok(current)
    }
}

/// Write the rehearsal atomically. The shipped snapshot is never this path.
pub fn save_rehearsal(path: &std::path::Path, state: &TwinState) -> Result<(), TwinError> {
    let parent = path
        .parent()
        .ok_or_else(|| TwinError::Invalid("rehearsal path has no directory".into()))?;
    std::fs::create_dir_all(parent).map_err(|e| TwinError::Invalid(e.to_string()))?;
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        let _ = std::fs::set_permissions(parent, std::fs::Permissions::from_mode(0o700));
    }
    let text = state.persisted_json()?;
    let tmp = path.with_file_name("rehearsal.json.tmp");
    std::fs::write(&tmp, text).map_err(|e| TwinError::Invalid(e.to_string()))?;
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        let _ = std::fs::set_permissions(&tmp, std::fs::Permissions::from_mode(0o600));
    }
    std::fs::rename(&tmp, path).map_err(|e| TwinError::Invalid(e.to_string()))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn committed() -> String {
        std::fs::read_to_string(
            std::path::Path::new(env!("CARGO_MANIFEST_DIR"))
                .join("../../../fixtures/twin/placeholder-maya.twin.json"),
        )
        .unwrap()
    }

    #[test]
    fn the_committed_placeholder_is_exactly_what_the_profile_states() {
        let file = Twin::from_json(&committed()).unwrap();
        assert_eq!(file, Twin::placeholder());
        assert!(file.placeholder && !file.read_from_car);
        assert_eq!(file.label, PLACEHOLDER_LABEL);
    }

    #[test]
    fn every_real_controller_field_is_unknown_in_the_placeholder() {
        let t = Twin::placeholder();
        for c in t.controllers.iter().filter(|c| !c.synthetic) {
            assert!(c.part_number.is_unknown() && c.software_version.is_unknown());
            assert!(
                c.coding.is_unknown() && c.adaptations.is_unknown() && c.fault_memory.is_unknown()
            );
        }
        // Addresses are the profile's, no more and no fewer.
        let addrs: Vec<_> = t
            .controllers
            .iter()
            .filter(|c| !c.synthetic)
            .map(|c| c.logical_address.as_str())
            .collect();
        assert_eq!(
            addrs,
            ["01", "02", "03", "08", "09", "16", "17", "19", "5F"]
        );
    }

    #[test]
    fn a_placeholder_that_claims_known_values_is_rejected() {
        let mut t = Twin::placeholder();
        t.controllers[0].part_number = Maybe::Known("5Q0907530".into());
        assert!(t.validate().is_err());
        let mut t = Twin::placeholder();
        t.label = "Maya's twin".into();
        assert!(t.validate().is_err());
        let mut t = Twin::placeholder();
        t.read_from_car = true;
        assert!(t.validate().is_err());
        assert!(Twin::from_json("{}").is_err());
    }

    #[test]
    fn a_rehearsed_write_changes_the_twin_and_rolls_back() {
        let mut s = TwinState::new(Twin::placeholder());
        let original = s.twin.clone();
        assert_eq!(s.adaptation("SYN", "SYN-01").unwrap().value, 3);
        let change = s.apply("SYN", "SYN-01", 5).unwrap();
        assert_eq!((change.before, change.after), (3, 5));
        assert_eq!(s.adaptation("SYN", "SYN-01").unwrap().value, 5);
        assert_eq!(s.twin.revision, 1);
        let undone = s.rollback_last().unwrap();
        assert_eq!(undone, change);
        assert_eq!(s.twin, original, "rollback restores the twin exactly");
        assert_eq!(s.rollback_last(), Err(TwinError::NothingToRollBack));
    }

    #[test]
    fn writes_are_bounded_and_refuse_unknown_state() {
        let mut s = TwinState::new(Twin::placeholder());
        assert_eq!(
            s.apply("SYN", "SYN-01", 6),
            Err(TwinError::OutOfRange { min: 1, max: 5 })
        );
        assert_eq!(
            s.apply("SYN", "SYN-01", 0),
            Err(TwinError::OutOfRange { min: 1, max: 5 })
        );
        assert!(matches!(
            s.apply("09", "anything", 1),
            Err(TwinError::NotKnown(_))
        ));
        assert_eq!(s.apply("SYN", "nope", 1), Err(TwinError::NoSuchChannel));
        assert_eq!(
            s.twin,
            Twin::placeholder(),
            "a refused write changes nothing"
        );
        assert!(s.journal.is_empty());
    }

    #[test]
    fn a_rehearsal_file_loads_only_if_it_rolls_back_to_the_shipped_snapshot() {
        let base = Twin::placeholder();
        let mut s = TwinState::new(base.clone());
        s.apply("SYN", "SYN-01", 5).unwrap();
        let loaded = TwinState::from_persisted_json(&s.persisted_json().unwrap(), &base).unwrap();
        assert_eq!(loaded, s);

        assert!(TwinState::from_persisted_json("{}", &base).is_err());
        assert!(TwinState::from_persisted_json("not json", &base).is_err());

        let mut invented = s.clone();
        invented.twin.read_from_car = true;
        invented.twin.placeholder = false;
        invented.twin.label = "read from the car".into();
        assert!(
            TwinState::from_persisted_json(&invented.persisted_json().unwrap(), &base).is_err(),
            "a rehearsal file may not claim the car was read"
        );

        let mut drifted = s.clone();
        drifted.journal.clear();
        assert!(
            TwinState::from_persisted_json(&drifted.persisted_json().unwrap(), &base).is_err(),
            "a changed twin with an empty journal is not a rehearsal of the snapshot"
        );
    }

    #[test]
    fn rollback_refuses_when_the_channel_moved_on() {
        let mut s = TwinState::new(Twin::placeholder());
        s.apply("SYN", "SYN-01", 4).unwrap();
        s.channel_mut("SYN", "SYN-01").unwrap().value = 2;
        assert_eq!(s.rollback_last(), Err(TwinError::Conflict));
    }
}

#[cfg(test)]
mod generate {
    /// Not a test: `MAYA_WRITE_TWIN=1 cargo test -p maya-simulator write_placeholder` regenerates the file.
    #[test]
    fn write_placeholder() {
        if std::env::var("MAYA_WRITE_TWIN").is_ok() {
            let path = std::path::Path::new(env!("CARGO_MANIFEST_DIR"))
                .join("../../../fixtures/twin/placeholder-maya.twin.json");
            let text = serde_json::to_string_pretty(&super::Twin::placeholder()).unwrap();
            std::fs::write(path, text + "\n").unwrap();
        }
    }
}
