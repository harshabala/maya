# Changelog

Format: Keep a Changelog. Versioning: SemVer (workspace version in `core/Cargo.toml`).

## [Unreleased]

### Added
- `maya-policy`: service-ID classification (deny by default), `transmit` compile-time tripwire feature, `TRANSMIT_ENABLED = false`.
- Source-scan tests proving no transmit path exists (`maya-policy/tests/no_transmit_path.rs`).
- Property tests for SLCAN parsing and raw-log round trips.
- RPC `session.export` and `session.delete` (owner data export/deletion).
- `SAFETY.md`, `SECURITY.md`, `PRIVACY.md`, `docs/RELEASE.md`, `docs/runbooks/diagnostics.md`, `docs/PRODUCTION_READINESS.md`.
- `scripts/verify.sh`, `just verify`, `core/deny.toml`; CI jobs for fmt, MSRV, audit and deny.

### Fixed
- SLCAN parser could panic on non-ASCII input; IDs and logged frames are now validated.
- Poisoned locks no longer abort the daemon; panic hook withholds payloads.
- Clippy (1.94) and rustfmt clean.

### Changed
- Declared MSRV corrected to 1.88 (dependencies require it).

## [0.1.0]
- Phase 0-2 observer foundations: SLCAN listen-only capture, simulator, SQLite storage, knowledge packs, JSON-RPC daemon, SwiftUI shell.
