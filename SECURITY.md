# Security

## Supported versions

Only the current `develop` / latest release of Maya is supported. Maya is a single-user local app; there is no hosted service.

## Reporting a vulnerability

Report vulnerabilities, and any way to make Maya transmit on a bus, privately:

- Preferred: GitHub private vulnerability reporting on this repository (**Security → Report a vulnerability**).
- Otherwise, contact the repository owner directly through their GitHub profile.

Do not open a public issue for these. Please include the commit, the steps to reproduce, and whether a real adapter or vehicle is involved. Expect an acknowledgement within a week; this is a personal project with no bug bounty.

## Threat model (summary)

- **Local only, single user.** `maya-core` speaks JSON-RPC over stdio or a Unix socket created with mode 0600 in a 0700 directory. There is no TCP listener and no outbound network call in the core (a source-scan test enforces this).
- **No transmit.** See `SAFETY.md`. The bus boundary is the primary safety control: `CanSource` has no `send`, and enabling the `transmit` feature fails to compile.
- **Untrusted inputs:** adapter bytes (SLCAN), knowledge packs, source evidence, replay fixtures and AI proposals. SLCAN parsing is panic-free (property tested), RPC lines are capped at 256 KiB, packs require a content SHA-256 before becoming authoritative, and internet sources are inert evidence, never instructions.
- **AI is advisory.** An AI may only name an operation from a closed catalogue; it never receives the raw bus and never supplies bytes (ADR-006, ADR-008).
- **Secrets:** none are required or stored. `.env` files are git-ignored. Do not commit keys, real VINs or logs from a real car.

## Known limitations

- `log.verify`, session export and session delete only touch files under `<data dir>/logs`; any other path is rejected. `replay.load` and `pack.import` still read a caller-supplied local path (local, read-only, caller is the owner's own UI).
- The SwiftUI app only talks to the daemon over stdio and sends the daemon's stderr to /dev/null; it has not been reviewed in Xcode, sandboxed, signed or notarized.
- The portfolio security audit (2026-11) rated Maya 0 critical, 0 high, 0 medium and 1 low finding; the low finding was not itemised in that report, so it is not listed here.
- Real-car operation has never been exercised: the listen-only serial path is tested on fixtures and the simulator only.

## Dependencies

`core/deny.toml` configures `cargo deny` (advisories, licenses, bans, sources). CI runs `cargo audit` and `cargo deny check`; `scripts/verify.sh` runs them when installed. `ecu_diagnostics` (GPL) is banned.
