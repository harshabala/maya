# Security

## Supported versions

Only the current `develop` / latest release of Maya is supported. Maya is a single-user local app; there is no hosted service.

## Reporting

Report vulnerabilities, and any way to make Maya transmit on a bus, privately to the repository owner (GitHub private vulnerability reporting, or contact the owner directly). Do not open a public issue for these.

## Threat model (summary)

- **Local only.** `maya-core` speaks JSON-RPC over stdio or a Unix socket created with mode 0600 in a 0700 directory. There is no TCP listener and no outbound network call in the core (a source-scan test enforces this).
- **No transmit.** See `SAFETY.md`. The bus boundary is the primary safety control.
- **Untrusted inputs:** adapter bytes (SLCAN), knowledge packs, source evidence, replay fixtures and AI proposals. SLCAN parsing is panic-free (property tested), RPC lines are capped at 256 KiB, packs require a content SHA-256 before becoming authoritative, and internet sources are inert evidence, never instructions.
- **Secrets:** none are required or stored. `.env` files are git-ignored. Do not commit keys, VINs or logs.
- **Known limits:** `log.verify`, session export and session delete only touch files under `<data dir>/logs`; any other path is rejected. `replay.load` and `pack.import` still read a caller-supplied local path (local, read-only, caller is the owner's own UI). The SwiftUI app only talks to the daemon over stdio and sends the daemon's stderr to /dev/null; it has not been reviewed in Xcode or signed.

## Dependencies

`core/deny.toml` configures `cargo deny` (advisories, licenses, bans, sources). CI runs `cargo audit` and `cargo deny check`; `scripts/verify.sh` runs them when installed. `ecu_diagnostics` (GPL) is banned.
