# Phase 2 prep report

Branch: `phase2-prep-grok`  
Base: `8fb823dec89e41e6681eddd7cb5dad4f48e3e10b`  
Scope: offline / non-vehicle-control foundations only. Merged to `develop` (branch since deleted).

## Architecture

- **Vehicle registry:** SQLite `vehicles` plus `app_kv.selected_vehicle_id`. Maya remains the default profile. Sessions, action plans and module maps are keyed by the selected `vehicle_id`.
- **Knowledge packs:** versioned directories under `knowledge/packs/{generic-obd,vag-mqb,maya-verified}/v1/` with `manifest.json` + `definitions.json` + SHA-256. Import is local filesystem only. FTS5 indexes definitions. Integrity failure or missing pack degrades; the daemon still starts.
- **Schemas:** ActionPlan and FeatureRecipe now require ECU match, preconditions, compatibility, evidence, verification and rollback. Validation rejects incomplete documents. Policy still sets `executable: false`.
- **IPC:** `maya-daemon --stdio` (Swift `Process` pipes) and `--socket <unix-path>` (`AF_UNIX`). No TCP, no HTTP clients.
- **Simulator:** profile kinds `maya`, `generic_obd`, `unsupported`. Replay fixtures include Maya-shaped idle, generic idle, unsupported profile JSON, malformed SLCAN.

Nothing in this branch issues ISO-TP, OBD, UDS, coding, adaptations, or CAN data frames.

## Tests run

`cargo test --workspace` — **66 passed**
`cargo clippy --workspace --all-targets --all-features -- -D warnings` — clean
`cargo fmt --all -- --check` — clean
`./scripts/phase1_smoke.sh` — listen-only / no transmit still holds

## Tests (intent)

- Vehicle session isolation (Maya vs other)
- Default selected vehicle is Maya
- Generic profile has no VAG gateway `19`
- Unsupported profile has empty module map
- Bundled packs verify SHA-256; tampered pack fails
- Missing pack path returns degraded `ok: false` without crashing
- Incomplete ActionPlan is schema-rejected
- `UNKNOWN_WRITE` still not executable
- `adapter.send` remains forbidden
- `Cargo.lock` contains no `reqwest` / `hyper`
- Malformed adapter dump fails the SLCAN parser
- Generic fixture replay

## Intentionally deferred

- ISO-TP / active OBD / UDS / coding / adaptations / service routines / CAN transmit
- Async long-running capture (still a ~2s sampler)
- Compiling Maya.app (full Xcode still required); Swift IPC sources are present
- Definition-driven live decoding
- Multi-user / cloud

## Remaining risks

- Stock CANable2 firmware without command ACK still fails closed (Phase 1 behaviour unchanged).
- FTS5 `MATCH` queries are simple token search, not a diagnostic expert system.
- Unix socket server is blocking `std` I/O, one client at a time.
- `pack.import` of a single directory does not recursively import sibling packs.
