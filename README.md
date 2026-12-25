# Maya

> A local-first, native macOS diagnostic companion for one car, a 2018 Škoda Octavia L&K 1.8 TSI DSG (Octavia III / 5E, MQB), built so that it cannot put the car at risk.

![Status](https://img.shields.io/badge/status-observer--only-orange)
![Stack](https://img.shields.io/badge/Rust_%2B_SwiftUI-macOS-black?logo=rust)
![License](https://img.shields.io/badge/license-MIT-gray)

![Maya's Home screen replaying a synthetic recording](docs/screenshots/home.png)

AI can recommend. The policy engine decides what is executable. The owner decides whether an executable change is performed.

There is no transmit path in this version. No UDS writes, adaptations, or hidden-feature coding.

## What it does

- **Listens to the car, never talks to it.** Captures CAN traffic in listen-only mode (or replays recordings), stores it in an append-only, hash-chained log, and shows what was actually read.
- **Says what it can and cannot see.** An observability map lists every signal the knowledge packs define and its state; nothing is shown as a value unless it was read.
- **Rehearses changes on a digital twin, not the car.** Plain-language requests are matched against a closed catalogue and rehearsed on a simulator twin with exact rollback. Nothing reaches a real vehicle.

## Features

| Area | What exists today |
|---|---|
| Capture | `CanSource` trait with **no `send`**; serial listen-only SLCAN source; replay and simulator sources; per-ID statistics and bus load |
| Evidence | Append-only, hashed raw logs (JSONL / zstd); SQLite capture sessions; session export and delete |
| Core API | JSON-RPC over stdio or a local Unix socket (0600), hardened method allowlist, 256 KiB line cap |
| Safety | `transmit` compile-time tripwire, deny-by-default service-ID classification, source-scan tests that no transmit path exists |
| Knowledge | Versioned vehicle packs under `knowledge/packs/`, verified by SHA-256; SQLite vehicle registry |
| Diagnostics (simulated) | Stage 1 UDS / ISO-TP stack against simulated ECUs including hazard scenarios; Stage 2 dry run over recordings |
| Observability | `observability.get_map` RPC and screen; honesty audit before any value leaves the core |
| Findings engine | `maya-insight`: personal bands, CUSUM/EWMA drift detection, `watch` / `confirmed` levels; proven on synthetic drift fixtures only |
| Digital twin | Placeholder twin built from the profile, `twin.get`, `plan.rehearse`, `twin.rollback`, persisted rehearsal journal |
| Ask Maya | Citation gate only: uncited car claims are rejected by the app. No live model or API keys connected |
| macOS app | SwiftUI app (Home with Findings, Insights, Live, Health with the car in 3D and its known weak spots, Faults, Diagnostics, Modules, Observability, Twin, Settings) that starts the daemon itself |

## Quick start

No hardware needed. Requires a Rust toolchain (MSRV 1.88) and Python 3; the app needs macOS with Swift.

```bash
git clone https://github.com/harshabala/maya.git
cd maya
(cd core && cargo test --workspace)
./scripts/phase1_smoke.sh
```

Replay the synthetic fixture through the daemon:

```bash
cd core
printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"replay.load","params":{"source":"replay","path":"../fixtures/simulated/mqb-idle.jsonl"}}' \
  '{"jsonrpc":"2.0","id":2,"method":"core.shutdown","params":{}}' \
  | cargo run -q -p maya-daemon -- --stdio
```

Run the macOS app:

```bash
(cd core && cargo build -p maya-daemon)
cd apps/macos
swift test        # drives the real daemon with --memory and a temp data dir
swift run Maya    # opens the app; data goes to ~/Library/Application Support/Maya
```

The app looks for the daemon in `MAYA_DAEMON`, next to its own executable, then `core/target/{release,debug}/`. With only the Command Line Tools installed (no Xcode), set `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk` and pass `-Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing` to `swift test`; `scripts/verify.sh` does this for you. A signed `.app` bundle needs Xcode and is not built here.

### Development commands

`just` is optional (recipes live in `justfile`).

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

`scripts/verify.sh` is the local gate: fmt, clippy, Rust tests, the `transmit` tripwire, cargo audit/deny (if installed), schemas, the asserting smoke test, the Swift package build and tests, and the no-literals check. CI (`.github/workflows/ci.yml`) mirrors it.

## Architecture

```mermaid
flowchart TD
    App["Maya.app (SwiftUI)<br/>MayaKit RPC client"]
    Core["maya-daemon (Rust core)<br/>policy · storage · knowledge · simulator · diag · insight"]
    Adapter["MKS CANable V2<br/>SLCAN, listen-only"]
    Car["2018 Octavia (MQB)<br/>OBD-II pins 6 / 14 / GND"]
    Replay["Fixtures and recordings"]
    Store[("SQLite + append-only<br/>hashed raw logs")]
    AI["Intelligence plane<br/>(proposals only, no raw bus)"]

    App -- "typed JSON-RPC<br/>(stdio or Unix socket)" --> Core
    Core -- "USB CDC / SLCAN<br/>(receive only)" --> Adapter
    Adapter --- Car
    Replay --> Core
    Core --> Store
    AI -. "structured ActionPlan<br/>checked by policy engine" .-> Core
```

Only `maya-core` opens the serial device. The vehicle control plane is deterministic Rust with an immutable policy; the intelligence plane may only propose operations from a closed catalogue and never supplies bytes. See `ARCHITECTURE.md` and `docs/adrs/`.

### Repository layout

```
core/        Rust workspace: maya-daemon, maya-rpc, maya-can, maya-adapter, maya-policy,
             maya-storage, maya-knowledge, maya-simulator, maya-diag, maya-insight
apps/macos/  Swift package: MayaKit (RPC client, model) + SwiftUI app + tests
contracts/   JSON schemas (RPC v1, action plans, recipes, scan export, source evidence, twin)
knowledge/   Versioned knowledge packs
fixtures/    Simulated and replay data
design/      Design tokens, motion and design-tool sources
docs/        Master spec, UI spec, ADRs, protocol stack, hardware, runbooks, plans
scripts/     Bootstrap, verify gate, smoke test, CANable detection, schema validation
```

## Tech stack

| Layer | Technology |
|---|---|
| Core | Rust 2021 (MSRV 1.88), JSON-RPC 2.0, `rusqlite` (bundled SQLite), `serialport`, `zstd`, `sha2` |
| App | Swift / SwiftUI, Swift Package Manager, swift-testing |
| Hardware | MKS CANable V2.0 on stock SLCAN firmware |
| Contracts | JSON Schema, validated by `scripts/validate_schemas.py` |
| Supply chain | `cargo audit`, `cargo deny` (`core/deny.toml`; GPL `ecu_diagnostics` banned) |

## Status / roadmap

Honest status, from `docs/plans/2026-11-10-north-star.md` (self-scored 3/10 on purpose, not hygiene):

**Done**
- Passive capture and replay, per-ID statistics, bus load, hash-chained evidence log.
- Stage 1 diagnostic stack against simulated ECUs; Stage 2 analysis over recordings.
- Observability map (on the bundled fixtures, pack signals show as "needs a read request").
- Findings engine, proven on synthetic drift only; demo findings are labelled "Demo data".
- Placeholder digital twin and rehearsed plans, simulator only, with a synthetic stand-in channel.
- Ask Maya citation gate, tested with a fake provider.

**Not done**
- No decoded signals from real broadcast traffic, and no real-car data at all: the adapter has not yet been plugged into the car.
- No live assistant (no API keys connected).
- No real twin snapshot of the car (needs Stage 3 reads on the car).
- No write path outside the simulator, by design. Real-car Stage 3 to 5 each need an owner-signed gate (ADR-015).
- Owner acceptance of the app's feel (screen recording of scenarios 1 to 3).

When the CANable is connected, follow `docs/runbooks/canable-bring-up.md` (OBD-II pins 6/14/GND only, termination **off**).

## Documentation

- `docs/Maya_App_Master_Build_Spec.md` is authoritative together with `/contracts`.
- `SAFETY.md` (observer-only, no transmit path), `SECURITY.md`, `PRIVACY.md`, `SECURITY_AND_WRITE_POLICY.md`.
- `ARCHITECTURE.md`, `PRODUCT.md`, `DESIGN.md`, `docs/UI_SPEC.md`, `docs/adrs/`.
- `CHANGELOG.md`, `CONTRIBUTING.md`, `AGENTS.md`, `docs/RELEASE.md`, `docs/PRODUCTION_READINESS.md`.

## Disclaimer

Maya is a personal project for one specific car. It is not affiliated with Škoda or the Volkswagen Group. Connecting anything to a vehicle's diagnostic port is at your own risk.

## License

[MIT](LICENSE) © 2026 Harsha Balakrishnan

Icons: [Phosphor](https://phosphoricons.com), [MIT](apps/macos/PHOSPHOR-LICENSE).
