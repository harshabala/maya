# Safety

Maya v0.1 is an **observer**. It reads and records vehicle data. It cannot change anything on the car.

## The boundary

- There is **no transmit path**: no `CanSource::send`, no CAN data-frame writer, no UDS client, no write, adaptation, coding, actuation, routine, reset or flash capability.
- The only bytes written to the adapter are SLCAN setup commands for the adapter MCU (`C`, `S6`, `L`, and `M1` then `O` only if `L` is rejected). They are not CAN frames. Listen-only (silent) mode must be confirmed before the bus is treated as open.
- Stored sessions and raw logs are rx-only. A log containing a non-rx direction is rejected on read, and a session flagged `transmitting` is refused on write.
- The AI (intelligence plane) can only submit an `ActionPlan` proposal. The policy engine decides; the owner decides after that. In this version the policy engine marks **every** plan non-executable, and nothing exists to execute one.

## How it is enforced and tested

| Control | Where | Test |
|---|---|---|
| Compile-time tripwire: `maya-policy` feature `transmit` is a `compile_error!` | `core/crates/maya-policy/src/lib.rs` | `scripts/verify.sh` and CI require `cargo check -p maya-policy --features transmit` to FAIL |
| `TRANSMIT_ENABLED` is a `const false` | same | `transmit_is_compiled_out` |
| Every service ID 0x00-0xFF is denied transmit; write-class UDS/OBD IDs (0x04, 0x08, 0x11, 0x14, 0x28, 0x2C, 0x2E, 0x2F, 0x31, 0x34-0x38, 0x3D, 0x83-0x87) classify as state-changing, session/auth services (0x10, 0x27, 0x29, 0x3E) are never read-only; unknown IDs are hostile | same | `every_service_id_is_denied_transmit`, `write_class_service_ids_are_classified_state_changing` and siblings |
| Every `RiskClass` is non-executable regardless of agent confidence | same | `no_risk_class_is_ever_executable` |
| No `send`/`transmit` functions, byte writes only in audited adapter setup files, only audited setup commands, no network/bus-transmit dependencies, no outbound network, only the tripwire may mention `transmit`, logs/storage rx-only | source scan | `core/crates/maya-policy/tests/no_transmit_path.rs` |
| RPC forbidden list (`adapter.send`, `uds.write`, `agent.sendRawCAN`, ...) and method allowlist (deny by default) | `maya-daemon/src/rpc.rs` | `transmit_methods_are_forbidden`, `unknown_method_errors` |
| Parsers never panic on malformed input | `maya-can` | property tests in `core/crates/maya-can/tests/parser_props.rs` |

The source-scan tests are a tripwire, not a formal proof. A reviewer must read any change that touches their allowlists. Do not weaken policy, tests or the allowlists to make a build pass; adding any transmit capability requires an ADR and an explicit owner decision (see ADR-007/008).

## Stages (ADR-015)

Maya moves from observing towards controlled diagnostics one stage at a time. Each stage opens only when the owner signs its gate in `docs/adrs/ADR-015-controlled-diagnostic-communication.md`.

| Stage | State | What exists |
|---|---|---|
| 0 Observer | live | Passive capture, as described above |
| 1 Simulated | **open since 2026-11-08** | `maya-diag`: ISO-TP and read-only UDS against a scripted simulator. No real transport exists. The daemon uses only its simulator `lab` (RPC `diag.simulate`), shown on the app's Diagnostics screen. |
| 2 Dry run | closed | Frames shown, never sent |
| 3 Read-only transmit | closed | |
| 4 Service | closed | |
| 5 Coding | closed | |

In every stage the AI names catalogue operations and never supplies bytes, each request is predicted and confidence-gated before it is sent (C11), and the ADR-008 categories stay blocked. The `transmit` tripwire above still applies to every crate. `maya-diag` is exempt only from the `fn send` scan, and four further tests in `no_transmit_path.rs` pin it to the simulator.

## Running against a real vehicle

Nothing in this repository's automated tests or CI connects to an adapter or vehicle. Live capture is a manual owner action with a listen-only CANable. Never run Maya's tooling on a vehicle you are not prepared to leave untouched. Follow `docs/runbooks/canable-bring-up.md`.

## Reporting a safety problem

See `SECURITY.md`.
