# Maya

Local-first native macOS diagnostic app for **Maya** — 2018 Škoda Octavia L&K 1.8 TSI DSG (Octavia III / 5E, MQB).

AI can recommend. The policy engine decides what is executable. The owner decides whether an executable change is performed.

There is no transmit path in this version. No UDS writes, adaptations, or hidden-feature coding.

## Current milestone

**Phase 1 — listen-only capture + fixture replay (hardware optional)**

- JSON-RPC core with hardened allowlist
- `CanSource` trait with **no `send`**
- Replay / simulator sources
- Serial listen-only source (used when CANable is plugged in)
- Append-only hashed raw logs (JSONL / zstd)
- SQLite capture sessions
- SwiftUI shell: Overview, Live Data, Replay Lab

When the CANable arrives, follow `docs/runbooks/canable-bring-up.md`. Development does not wait on that.

## Quick start (no hardware)

```bash
cd core
cargo test --workspace
cd ..
./scripts/phase1_smoke.sh
```

Replay the synthetic fixture:

```bash
cd core
printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"replay.load","params":{"source":"replay","path":"../fixtures/simulated/mqb-idle.jsonl"}}' \
  '{"jsonrpc":"2.0","id":2,"method":"core.shutdown","params":{}}' \
  | cargo run -q -p maya-daemon -- --stdio
```

## Phase 2 prep (offline foundations, merged)

Offline groundwork that still has no transmit path: a SQLite vehicle registry (Maya is the default profile), versioned knowledge packs under `knowledge/packs/` verified by SHA-256, stricter ActionPlan / FeatureRecipe schemas, simulator profiles (`maya`, `generic_obd`, `unsupported`), and a local Unix-socket IPC mode alongside stdio. Details in `PHASE2_PREP_REPORT.md`.

## Development commands

Requires a Rust toolchain; `just` is optional (recipes live in `justfile`).

```bash
just test       # cd core && cargo test
just clippy     # cargo clippy --all-targets -D warnings
just fmt        # cargo fmt
just daemon     # run maya-daemon over stdio
just smoke      # scripts/phase1_smoke.sh
just verify     # full gate: fmt, clippy, tests, tripwire, audit/deny, schemas
just schemas    # python3 scripts/validate_schemas.py
just detect     # scripts/detect_canable.sh
```

`scripts/verify.sh` is the local gate: fmt, clippy, Rust tests, the `transmit` tripwire, cargo audit/deny (if installed), schemas, the asserting smoke test and the Swift package build and tests. CI (`.github/workflows/ci.yml`) mirrors it.

## macOS app

`apps/macos` is a Swift package: `MayaKit` (stdio RPC client and app model) and the SwiftUI `Maya` executable. The app starts `maya-daemon --stdio` itself, lists the fixtures under `fixtures/simulated`, loads them through `replay.load` and shows the frames and sessions.

```bash
(cd core && cargo build -p maya-daemon)
cd apps/macos
swift test        # drives the real daemon with --memory and a temp data dir
swift run Maya    # opens the app; data goes to ~/Library/Application Support/Maya
```

The app looks for the daemon in `MAYA_DAEMON`, next to its own executable, then `core/target/{release,debug}/`. With only the Command Line Tools installed (no Xcode), set `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk` and pass `-Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing` to `swift test`; `scripts/verify.sh` does this for you. A signed `.app` bundle needs Xcode and is not built here.

## Repository layout

```
core/        Rust workspace: maya-daemon, maya-rpc, maya-can, maya-adapter, maya-policy, maya-storage, maya-knowledge, maya-simulator, maya-diag
apps/macos/  Swift package: MayaKit (RPC client, model) + SwiftUI app + tests
contracts/   JSON schemas (RPC v1, action plans, recipes, scan export, source evidence)
knowledge/   Versioned knowledge packs
fixtures/    Simulated and replay data
docs/        Master spec, UI spec, ADRs, protocol stack, hardware, runbooks
scripts/     Bootstrap, smoke test, CANable detection, schema validation
```

Other docs: `ARCHITECTURE.md`, `SECURITY_AND_WRITE_POLICY.md`, `CONTRIBUTING.md`, `AGENTS.md`.

## Hardware

MKS CANable V2.0, OBD-II pins 6/14/GND only, termination **off**. See `docs/runbooks/canable-bring-up.md`.

## Spec

`docs/Maya_App_Master_Build_Spec.md` is authoritative with `/contracts`.

## License

Private project; no license file is included. All rights reserved by the owner.

## Safety, security, privacy

`SAFETY.md` (observer-only, no transmit path), `SECURITY.md`, `PRIVACY.md`, `CHANGELOG.md`, `docs/RELEASE.md`, `docs/PRODUCTION_READINESS.md`.
