# Architecture

```
Maya.app (SwiftUI)
        typed JSON-RPC (stdio or Unix socket)
maya-core (Rust)
        USB CDC / SLCAN
MKS CANable V2
        CAN-H / CAN-L / GND
Maya MQB
```

Only `maya-core` opens the serial device.

## Planes

1. **Vehicle Control Plane** — deterministic. Adapter, CAN, ISO-TP, UDS, discovery, reads, (later) writes, verification, rollback. Immutable policy.
2. **Intelligence Plane** — untrusted proposals. Structured `ActionPlan` only. No raw bus tools.

## Crate map

| Crate | Owns |
|---|---|
| `maya-rpc` | JSON-RPC types and method names |
| `maya-storage` | SQLite + migrations |
| `maya-policy` | Operation classes, service-ID classification, `transmit` tripwire; blocks writes |
| `maya-can` | SLCAN parse/serialize, CAN frames |
| `maya-adapter` | `CanSource` trait (no `send`); serial listen-only; replay |
| `maya-knowledge` | Vehicle packs, manifest loading, definitions |
| `maya-simulator` | Offline Maya seed vehicle |
| `maya-diag` | Stage 1 simulated diagnostics, UDS, ISO-TP, AI review comparator |
| `maya-daemon` | Process, RPC server, lifecycle |

## Safety and privacy

See `SAFETY.md` (no-transmit boundary and its tests), `SECURITY.md` and `PRIVACY.md`. Verification: `./scripts/verify.sh`.

## License note

`automotive_diag` (MIT/Apache) is the preferred UDS/OBD definition crate. `ecu_diagnostics` migrated to GPL after the MIT fork; do not take it as a runtime dependency. Use it only as a design reference.
