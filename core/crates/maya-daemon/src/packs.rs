use maya_knowledge::{load_all, LoadedPack};
use maya_storage::{PackImport, Store};
use std::path::Path;

pub fn persist_loaded_pack(store: &Store, pack: &LoadedPack) -> Result<(), String> {
    let provenance =
        serde_json::to_string(&pack.manifest.provenance).unwrap_or_else(|_| "{}".into());
    let rec = PackImport {
        pack_id: pack.manifest.pack_id.clone(),
        kind: pack.manifest.kind.as_str().into(),
        version: pack.manifest.version.clone(),
        title: pack.manifest.title.clone(),
        provenance_json: provenance,
        content_sha256: pack.manifest.content_sha256.clone(),
    };
    let defs: Vec<_> = pack
        .definitions
        .iter()
        .map(|d| {
            (
                d.identifier.clone(),
                d.name.clone(),
                d.kind.clone(),
                d.description.clone(),
            )
        })
        .collect();
    store
        .import_pack_atomic(&rec, &defs)
        .map_err(|e| e.to_string())
}

pub fn import_available_packs(store: &Store, repo_root: &Path) -> Vec<String> {
    let (ok, errors) = load_all(repo_root);
    let mut notes = Vec::new();
    for pack in ok {
        match persist_loaded_pack(store, &pack) {
            Ok(()) => notes.push(format!("imported {}", pack.manifest.pack_id)),
            Err(err) => notes.push(format!(
                "failed to persist {}: {err}",
                pack.manifest.pack_id
            )),
        }
    }
    for (path, err) in errors {
        // Integrity failures must not become the authoritative pack.
        notes.push(format!("skipped {}: {err}", path.display()));
    }
    notes
}
