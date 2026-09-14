# Protocol stack (Phase 1)

```text
USB CDC
  ↓
SLCAN  (listen-only: C verify, S6 verify, L verify; M1+O only if L is explicitly rejected)
  ↓
CAN 2.0 RX frames
  ↓
Raw log (JSONL, optionally zstd) + SHA-256
  ↓
ReplaySource (same CanSource trait as serial)
```

ISO-TP / UDS / VAG discovery are **not** implemented yet and must not transmit.

`CanSource` has no `send`. Serial setup bytes are adapter-MCU commands, not CAN data frames.
