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

## Hardware

MKS CANable V2.0, OBD-II pins 6/14/GND only, termination **off**. See `docs/runbooks/canable-bring-up.md`.

## Spec

`docs/Maya_App_Master_Build_Spec.md` is authoritative with `/contracts`.
