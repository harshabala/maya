# Maya — agent policy

You are contributing to Maya, a native macOS diagnostic and owner-convenience coding application for one 2018 Skoda Octavia 5E/MQB. Treat `docs/Maya_App_Master_Build_Spec.md` and `/contracts` as authoritative.

Build modular, testable code. Never give an LLM direct access to raw CAN transmission. All vehicle writes must pass the policy engine, an exact-module compatibility check, pre-read, backup, explicit owner approval, readback verification and rollback definition. Unknown writes are denied.

Safety-critical, powertrain-calibration, firmware-flash, immobilizer/key, odometer/identity, emissions and security-bypass operations remain blocked. Prefer read-only capability and inspectable evidence. Do not modify safety policy to make tests pass. All protocol changes need fixtures and replay tests.

The target experience is a quiet, native Apple-quality macOS application, not a terminal frontend.

Phase 0 is read-only. Do not add a reachable write path to the adapter.

Read `SAFETY.md` first. Run `./scripts/verify.sh` before finishing. Never add a transmit, write, coding, adaptation or actuation path, never enable the `transmit` feature, and never run anything against a real vehicle or adapter.

## CI

- `.github/workflows/ci.yml` runs on `pull_request` and pushes to `develop` only (not arbitrary branch pushes), with PR-only `concurrency` cancellation to avoid duplicate queued runs.
- Only `app` (daemon build, smoke test, `swift test`) runs on `macos-latest`.
- `core`, `msrv`, `supply-chain`, and `schemas` run on `ubuntu-latest`; `core` and `msrv` install `libudev-dev` and `pkg-config` for `serialport`.
- Keep Rust-only checks off `macos-latest` unless a change requires macOS; `macos-latest` queues frequently time out before a runner is assigned.
