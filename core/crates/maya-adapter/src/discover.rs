use serde::{Deserialize, Serialize};
use std::fs;
use std::path::PathBuf;

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct AdapterCandidate {
    pub path: String,
    pub kind: String,
}

/// Enumerate likely USB CDC serial devices. Never opens the port.
pub fn discover_serial_candidates() -> Vec<AdapterCandidate> {
    let mut out = Vec::new();
    let Ok(entries) = fs::read_dir("/dev") else {
        return out;
    };
    for entry in entries.flatten() {
        let name = entry.file_name();
        let name = name.to_string_lossy();
        if name.starts_with("cu.usbmodem")
            || name.starts_with("cu.usbserial")
            || name.starts_with("cu.wchusbserial")
        {
            out.push(AdapterCandidate {
                path: PathBuf::from("/dev")
                    .join(name.as_ref())
                    .display()
                    .to_string(),
                kind: "usb_cdc".into(),
            });
        }
    }
    out.sort_by(|a, b| a.path.cmp(&b.path));
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn discovery_does_not_panic() {
        let _ = discover_serial_candidates();
    }
}
