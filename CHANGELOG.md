# Changelog

Format: Keep a Changelog. Versioning: SemVer (workspace version in `core/Cargo.toml`).

## [Unreleased]

### Changed
- Insights page: every watched sensor with its verdict, drift chart, evidence against the alarm limit, and the steps behind it, replayable trip by trip. `insight.find` now returns that working as `traces`. A confirmed change can be copied as a workshop note, and a change can be set aside with a reason until Maya quits. Synthetic demo trips only.
- Interface rework. One icon set (Phosphor, MIT) drawn as shapes replaces SF Symbols. Every page shares one frame, one heading and one set of components; the design is in `DESIGN.md`. Text colours now clear 4.5:1 in dark and light. The Inspector is closed until a value is clicked, so pages have the whole window.
- Trips, Maintenance, Library and Insights were four empty pages. They are now one Planned page that says what each is waiting for. The unused Features, Changes and Research destinations are gone.
- The footer no longer repeats the source, so "Not received" and "Listen-only" are never cut off.
- `observability.get_map` no longer puts planning-document references in a signal's reason.

### Added
- `scripts/check_design.py`, run by `verify.sh` and CI: computes text contrast from the tokens, and fails on SF Symbols, raw fonts, raw colours and unused icons.
- The always-on footer names the open stage and the frames-sent count when the observability map has been read, and says they are not read otherwise. Not read is not zero. Workstream 9 is not finished: the owner has not accepted a screen recording.
- Ask Maya analysis-plane gate (workstream 4, no keys): a provider may receive only findings, readings and library text. The app rejects a car sentence that does not cite a finding or an available reading from that context, and does not show the rejected sentence. The only provider in this build is a local stand-in; it does not call a network. An eval set of 25 questions passes. The owner's API keys are not connected.
- Rehearsal state persists across daemon restarts in `<data_dir>/twin/rehearsal.json`. A file is loaded only if its journal rolls back to the shipped snapshot; corrupt or dishonest files are ignored. The shipped snapshot is not written. Still simulator-only (ADR-017).
- Digital twin (workstream 5) and rehearsed requests (workstream 6), simulator only (ADR-017): twin snapshot schema, one placeholder twin built from the profile, `twin.get`, `plan.rehearse`, `twin.rollback`, a closed convenience catalogue with deterministic matching, and a Twin screen with a plan card. The blink-count entry is unverified with a synthetic stand-in; no frames are built for a real car.
- Findings now show every value with its unit, or say the unit is unknown.
- `insight.find` RPC and a Findings section on Home. Findings show only from labelled synthetic demo trips the owner switches on (every card marked "Demo data"); otherwise Home says no findings because there are no decoded signals from the car. Observability screen redesigned: per-state counts, filter and legend, grouped by state, distinct glyph and label per state, loading, empty and error states.
- Finding levels (ADR-016): `maya-insight` findings are `watch` when first raised and `confirmed` after the drift persists 4 further trips; non-persisting alarms are dropped. Measured on 200 unmodified synthetic seeds: 1 watch, 0 confirmed.
- `maya-insight` crate (North Star workstream 3): deterministic, LLM-free findings engine over abstract named time series. Regime segmentation, personal bands (median, MAD, p5/p95; learning until 5 trips and 300 samples), CUSUM drift detection confirmed by an EWMA, grouping of related anomalies into one finding with evidence windows, and a synthetic-drift fixture generator (`synth`). Not yet wired to the daemon or the app.
- Observability map (North Star workstream 1): RPC `observability.get_map` (read-only, audited by `verify_honesty` before it leaves the core), pack signal fields (`signal`, `retrieval`, `source`, `sensor_type`, `decode`, `unit`, `verification`), `contracts/rpc/v1/observability.schema.json`, and an Observability screen (stage, frames-sent counter, per-signal state, source, rate, last seen, sensor type, defining pack entry). No bundled pack has a decoder, so no value is shown on the bundled fixtures.
- `apps/macos` Swift package (`MayaKit`, `Maya`, `MayaKitTests`). The app now starts maya-core, lists and replays fixtures, and shows frames and sessions from the core instead of preview rows. Accessibility labels on status, tables and buttons.
- Swift tests that drive the real daemon; golden replay test against `fixtures/expected/mqb-idle.summary.json`; `phase1_smoke.sh` asserts every response; `verify.sh` runs smoke and Swift.
- `maya-policy`: service-ID classification (deny by default), `transmit` compile-time tripwire feature, `TRANSMIT_ENABLED = false`.
- Source-scan tests proving no transmit path exists (`maya-policy/tests/no_transmit_path.rs`).
- Property tests for SLCAN parsing and raw-log round trips.
- RPC `session.export` and `session.delete` (owner data export/deletion).
- `SAFETY.md`, `SECURITY.md`, `PRIVACY.md`, `docs/RELEASE.md`, `docs/runbooks/diagnostics.md`, `docs/PRODUCTION_READINESS.md`.
- `scripts/verify.sh`, `just verify`, `core/deny.toml`; CI jobs for fmt, MSRV, audit and deny.

### Fixed
- Dropped the `chrono` dependency. cargo-deny rejects it as unmaintained (RUSTSEC-2026-0543) and there is no upgrade. Session timestamps are formatted in the daemon; the string shape is unchanged (`YYYY-MM-DDTHH:MM:SS[.fraction]+00:00`).
- macOS `CoreClient` hung on every call (`readData(ofLength:)` waits for 64 KiB or EOF on a pipe) and never drained the daemon's stderr.
- `log.verify` hashed any local file; it now accepts only logs under `<data dir>/logs`.
- `core.health` reported `database: ok` without checking; it now pings SQLite.
- `capture.frames` limit capped at 5000; session bitrate comes from the opened config.
- SLCAN parser could panic on non-ASCII input; IDs and logged frames are now validated.
- Poisoned locks no longer abort the daemon; panic hook withholds payloads.
- Clippy (1.94) and rustfmt clean.
- Clippy 1.100 `explicit_counter_loop` in the simulator's flow-control replay.
- Upgraded tokio to 1.54.2 (RUSTSEC-2026-0386), rustix to 1.1.6 (RUSTSEC-2026-0486) and pin-project-lite to 0.2.19 (0.2.17 was yanked); the tokio advisory is no longer ignored in `deny.toml`.
- Upgraded serde_json to 1.0.157 (RUSTSEC-2026-0649, RUSTSEC-2026-0650, RUSTSEC-2026-0659) and serde to 1.0.230 (1.0.229 was yanked).

### Changed
- MSRV raised to 1.89: every rusqlite release from 0.41 (needed for RUSTSEC-2026-0459) requires rustc 1.89.

## [0.1.0]
- Phase 0-2 observer foundations: SLCAN listen-only capture, simulator, SQLite storage, knowledge packs, JSON-RPC daemon, SwiftUI shell.
