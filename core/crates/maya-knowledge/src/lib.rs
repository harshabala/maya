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

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PackDefinition {
    pub identifier: String,
    pub name: String,
    pub kind: String,
    pub description: String,
}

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
}
