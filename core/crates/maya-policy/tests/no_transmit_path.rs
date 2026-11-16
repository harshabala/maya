//! Workspace-level proof obligations for "Maya has no transmit path".
//!
//! These tests read the source tree and manifests. They are a tripwire, not a
//! formal proof: a reviewer must still read any change that touches the allowlists
//! below. Weakening them requires an ADR (see SAFETY.md).

use std::fs;
use std::path::{Path, PathBuf};

fn core_dir() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("../..")
        .canonicalize()
        .unwrap()
}

fn crates() -> Vec<PathBuf> {
    let mut v: Vec<PathBuf> = fs::read_dir(core_dir().join("crates"))
        .unwrap()
        .map(|e| e.unwrap().path())
        .filter(|p| p.join("Cargo.toml").is_file())
        .collect();
    v.sort();
    assert!(v.len() >= 8, "expected the workspace crates, found {v:?}");
    v
}

fn rust_files(dir: &Path, out: &mut Vec<PathBuf>) {
    for e in fs::read_dir(dir).unwrap() {
        let p = e.unwrap().path();
        if p.is_dir() {
            rust_files(&p, out);
        } else if p.extension().and_then(|s| s.to_str()) == Some("rs") {
            out.push(p);
        }
    }
}

/// (crate-relative path, production-only source). `#[cfg(test)]` items are dropped;
/// tests may mention forbidden things.
fn production_sources() -> Vec<(String, String)> {
    let mut out = Vec::new();
    for c in crates() {
        let mut files = Vec::new();
        rust_files(&c.join("src"), &mut files);
        for f in files {
            let text = fs::read_to_string(&f).unwrap();
            let prod = strip_cfg_test_items(&text);
            let rel = f
                .strip_prefix(core_dir().join("crates"))
                .unwrap()
                .to_string_lossy()
                .replace('\\', "/");
            out.push((rel, prod));
        }
    }
    out
}

/// Remove every item annotated `#[cfg(test)]` (module, impl, struct, fn) by brace
/// counting, so test-only helpers are not mistaken for production code and nothing
/// else is skipped. String literals are skipped; raw strings are not supported (none are used).
fn strip_cfg_test_items(text: &str) -> String {
    let mut out = String::new();
    let mut rest = text;
    while let Some(i) = rest.find("#[cfg(test)]") {
        out.push_str(&rest[..i]);
        let after = &rest[i + "#[cfg(test)]".len()..];
        // A single-line item such as an enum variant or match arm: `#[cfg(test)]\n Foo(x),`.
        let first_line_end = after
            .trim_start_matches([' ', '\t', '\r', '\n'])
            .find('\n')
            .map(|n| after.len() - after.trim_start_matches([' ', '\t', '\r', '\n']).len() + n);
        if let Some(n) = first_line_end {
            let line = after[..n].trim();
            if line.ends_with(',') && !line.contains('{') {
                rest = &after[n..];
                continue;
            }
        }
        let open = after.find('{');
        let semi = after.find(';');
        let end = match (open, semi) {
            (Some(o), Some(sc)) if sc < o => sc + 1,
            (Some(o), _) => {
                let mut depth = 0usize;
                let mut idx = o;
                let mut in_str = false;
                let mut escaped = false;
                for (j, ch) in after[o..].char_indices() {
                    if in_str {
                        match (escaped, ch) {
                            (true, _) => escaped = false,
                            (false, '\\') => escaped = true,
                            (false, '"') => in_str = false,
                            _ => {}
                        }
                        continue;
                    }
                    match ch {
                        '"' => in_str = true,
                        '{' => depth += 1,
                        '}' => {
                            depth -= 1;
                            if depth == 0 {
                                idx = o + j + 1;
                                break;
                            }
                        }
                        _ => {}
                    }
                }
                assert!(depth == 0, "unbalanced braces after #[cfg(test)]");
                idx
            }
            (None, Some(sc)) => sc + 1,
            (None, None) => panic!("#[cfg(test)] with no item"),
        };
        rest = &after[end..];
    }
    out.push_str(rest);
    out
}

fn without_comments(src: &str) -> String {
    src.lines()
        .filter(|l| !l.trim_start().starts_with("//"))
        .collect::<Vec<_>>()
        .join("\n")
}

#[test]
fn no_send_or_transmit_functions_exist() {
    let banned = [
        "fn send",
        "fn transmit",
        "fn tx_",
        "fn write_frame",
        "fn send_frame",
        "fn write_can",
        "fn inject",
        "fn request_uds",
        "fn uds_",
    ];
    for (path, src) in production_sources() {
        let src = without_comments(&src);
        for b in banned {
            // ADR-015 gate A (2026-11-08): maya-diag may define `send` on its transport
            // seam, whose only implementation is the simulator. The tests below prove that.
            if b == "fn send" && path.starts_with("maya-diag/") {
                continue;
            }
            assert!(!src.contains(b), "{path} defines a banned item `{b}`");
        }
    }
}

/// ADR-015 Stage 1: maya-diag may only depend on these. Anything that could reach an
/// adapter (maya-adapter, serialport, maya-can's sources, I/O crates) is refused.
#[test]
fn maya_diag_has_no_route_to_hardware() {
    let toml = fs::read_to_string(core_dir().join("crates/maya-diag/Cargo.toml")).unwrap();
    let allowed = ["sha2", "thiserror"];
    let mut section = String::new();
    for line in toml.lines() {
        let t = line.trim();
        if t.starts_with('[') {
            section = t.to_string();
            continue;
        }
        if section.contains("dependencies") && !t.is_empty() && !t.starts_with('#') {
            let name = t.split(['=', '.']).next().unwrap().trim();
            assert!(
                allowed.contains(&name),
                "maya-diag depends on `{name}`; Stage 1 allows only {allowed:?} (ADR-015)"
            );
        }
    }
    let banned = [
        "serialport",
        "maya_adapter",
        "maya_can",
        "std::io",
        "std::fs",
        "std::process",
        "std::os",
    ];
    for (path, src) in production_sources() {
        if !path.starts_with("maya-diag/") {
            continue;
        }
        let src = without_comments(&src);
        for b in banned {
            assert!(
                !src.contains(b),
                "{path} uses `{b}`: maya-diag must stay pure in Stage 1"
            );
        }
    }
}

/// ADR-015 Stage 1, as amended 2026-11-08 (owner: "Show it in the app"): only the
/// daemon may depend on maya-diag, and only on `lab` (scripted simulator sessions)
/// and `evidence` (log types). The client, transport and simulator stay private to it.
#[test]
fn only_the_daemon_uses_maya_diag_and_only_its_simulator_lab() {
    for c in crates() {
        let name = c.file_name().unwrap().to_string_lossy().to_string();
        if name == "maya-diag" {
            continue;
        }
        let toml = fs::read_to_string(c.join("Cargo.toml")).unwrap();
        if toml.contains("maya-diag") {
            assert_eq!(
                name, "maya-daemon",
                "{name} depends on maya-diag; only the daemon may, for the simulator lab (ADR-015)"
            );
        }
    }
    for (path, src) in production_sources() {
        if path.starts_with("maya-diag/") {
            continue;
        }
        let src = without_comments(&src);
        let mut rest = src.as_str();
        while let Some(i) = rest.find("maya_diag::") {
            let after = &rest[i + "maya_diag::".len()..];
            assert!(
                after.starts_with("lab") || after.starts_with("evidence"),
                "{path} reaches maya_diag::{}; outside maya-diag only `lab` and `evidence` are allowed",
                after.split(|c: char| !c.is_alphanumeric() && c != '_').next().unwrap_or("")
            );
            rest = after;
        }
    }
}

#[test]
fn only_the_simulator_implements_diag_transport() {
    let impls: Vec<String> = production_sources()
        .into_iter()
        .filter_map(|(path, src)| {
            let src = without_comments(&src);
            src.contains("impl DiagTransport for").then(|| {
                let line = src
                    .lines()
                    .find(|l| l.contains("impl DiagTransport for"))
                    .unwrap()
                    .trim()
                    .to_string();
                format!("{path}: {line}")
            })
        })
        .collect();
    assert_eq!(
        impls,
        vec!["maya-diag/src/sim.rs: impl DiagTransport for SimBus {".to_string()],
        "Stage 1 has exactly one transport, the simulator"
    );
}

#[test]
fn the_build_stage_is_simulated() {
    let (_, src) = production_sources()
        .into_iter()
        .find(|(p, _)| p == "maya-diag/src/catalogue.rs")
        .unwrap();
    assert!(
        src.contains("pub const CURRENT_STAGE: Stage = Stage::Simulated;"),
        "raising the stage needs the next ADR-015 gate signed by the owner, and this test changed with it"
    );
}

#[test]
fn byte_writes_exist_only_in_the_audited_adapter_setup_files() {
    let allowed = [
        "maya-adapter/src/serial.rs",
        "maya-adapter/src/slcan_setup.rs",
    ];
    for (path, src) in production_sources() {
        let src = without_comments(&src);
        if src.contains("write_all(") || src.contains("Write::write(") {
            assert!(
                allowed.contains(&path.as_str()),
                "{path} writes bytes to a stream; only {allowed:?} may (adapter MCU setup)"
            );
        }
    }
}

#[test]
fn adapter_writes_only_the_audited_setup_commands() {
    // Adapter-MCU commands: close, bitrate 500k, listen-only, silent-mode fallback, open.
    let allowed_literals = ["C\\r", "S6\\r", "L\\r", "M1\\r", "O\\r"];
    for rel in [
        "maya-adapter/src/serial.rs",
        "maya-adapter/src/slcan_setup.rs",
    ] {
        let (_, src) = production_sources()
            .into_iter()
            .find(|(p, _)| p == rel)
            .unwrap_or_else(|| panic!("{rel} missing"));
        let src = without_comments(&src);
        let mut rest = src.as_str();
        while let Some(i) = rest.find("b\"") {
            let after = &rest[i + 2..];
            let end = after.find('"').unwrap();
            let lit = &after[..end];
            assert!(
                allowed_literals.contains(&lit),
                "{rel}: byte literal b\"{lit}\" is not an audited adapter setup command"
            );
            rest = &after[end + 1..];
        }
    }
}

#[test]
fn no_network_or_bus_transmit_dependencies() {
    let banned_deps = [
        "socketcan",
        "isotp",
        "j2534",
        "passthru",
        "reqwest",
        "hyper",
        "ureq",
        "surf",
        "curl",
        "isahc",
        "openssl",
        "native-tls",
        "rustls",
        "tungstenite",
        "libcanard",
        "can-socket",
    ];
    let lock = fs::read_to_string(core_dir().join("Cargo.lock")).unwrap();
    for name in banned_deps {
        let needle = format!("name = \"{name}\"");
        assert!(
            !lock.contains(&needle),
            "Cargo.lock contains banned crate {name}"
        );
    }
}

#[test]
fn no_outbound_network_in_sources() {
    let banned = [
        "TcpStream",
        "UdpSocket",
        "TcpListener",
        "std::net",
        "tokio::net",
    ];
    for (path, src) in production_sources() {
        let src = without_comments(&src);
        for b in banned {
            assert!(
                !src.contains(b),
                "{path} uses `{b}`: Maya makes no network calls"
            );
        }
    }
}

#[test]
fn only_the_tripwire_feature_may_mention_transmit() {
    for c in crates() {
        let toml = fs::read_to_string(c.join("Cargo.toml")).unwrap();
        let name = c.file_name().unwrap().to_string_lossy().to_string();
        let mut in_features = false;
        for line in toml.lines() {
            let t = line.trim();
            if t.starts_with('[') {
                in_features = t == "[features]";
                continue;
            }
            if !in_features || t.is_empty() || t.starts_with('#') {
                continue;
            }
            let key = t.split('=').next().unwrap().trim();
            assert!(
                name == "maya-policy" && key == "transmit",
                "{name}: unexpected cargo feature `{key}`; features may not add write/transmit paths"
            );
            assert_eq!(
                t.replace(' ', ""),
                "transmit=[]",
                "tripwire must stay empty"
            );
        }
    }
}

#[test]
fn logs_and_storage_record_only_rx() {
    // The log writer and reader refuse any non-rx direction.
    let (_, src) = production_sources()
        .into_iter()
        .find(|(p, _)| p == "maya-can/src/log.rs")
        .unwrap();
    assert!(src.matches("TransmitInLog").count() >= 3);
}

/// The simulator hosts the digital twin and the rehearsal flow. It may build payload bytes
/// for display, so it must have no route to an adapter, a serial port or a socket.
#[test]
fn maya_simulator_has_no_route_to_hardware() {
    let toml = fs::read_to_string(core_dir().join("crates/maya-simulator/Cargo.toml")).unwrap();
    let allowed = ["maya-can", "serde", "serde_json"];
    let mut section = String::new();
    for line in toml.lines() {
        let t = line.trim();
        if t.starts_with('[') {
            section = t.to_string();
            continue;
        }
        if section.contains("dependencies") && !t.is_empty() && !t.starts_with('#') {
            let name = t.split(['=', '.']).next().unwrap().trim();
            assert!(
                allowed.contains(&name),
                "maya-simulator depends on `{name}`; only {allowed:?} are allowed"
            );
        }
    }
    for (path, src) in production_sources() {
        if !path.starts_with("maya-simulator/") {
            continue;
        }
        let src = without_comments(&src);
        for b in [
            "serialport",
            "maya_adapter",
            "std::net",
            "std::process",
            "tokio",
        ] {
            assert!(!src.contains(b), "{path} uses `{b}`");
        }
    }
}
