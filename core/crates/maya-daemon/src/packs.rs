use maya_knowledge::{load_all, PackError};
use maya_storage::Store;
use std::path::Path;

pub fn import_available_packs(store: &Store, repo_root: &Path) -> Vec<String> {
    let (ok, errors) = load_all(repo_root);
    let mut notes = Vec::new();
    for pack in ok {
        let provenance =
            serde_json::to_string(&pack.manifest.provenance).unwrap_or_else(|_| "{}".into());
        if store
            .insert_pack(
                &pack.manifest.pack_id,
                pack.manifest.kind.as_str(),
                &pack.manifest.version,
                &pack.manifest.title,
                &provenance,
                &pack.manifest.content_sha256,
                "ok",
            )
            .is_err()
        {
            notes.push(format!("failed to persist {}", pack.manifest.pack_id));
            continue;
        }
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
        let _ = store.replace_pack_definitions(&pack.manifest.pack_id, &defs);
        notes.push(format!("imported {}", pack.manifest.pack_id));
    }
    for (path, err) in errors {
        notes.push(format!("skipped {}: {err}", path.display()));
        if let PackError::Integrity { pack_id, .. } = err {
            let _ = store.insert_pack(
                &pack_id,
                "unknown",
                "0",
                "invalid",
                "{}",
                "",
                "integrity_failed",
            );
        }
    }
    notes
}
