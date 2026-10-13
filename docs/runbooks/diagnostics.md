# Runbook: diagnostics and recovery

Offline only; none of these touch a vehicle.

- Health: send `{"jsonrpc":"2.0","id":1,"method":"core.health"}` over `maya-daemon --stdio`. Expect `ok: true`, `transmitting: false`, `write_capable: false`. Anything else is a safety bug: stop and see `SAFETY.md`.
- Logs: `RUST_LOG=maya_daemon=debug` (stderr). No VIN/frame data is logged.
- Daemon exits with code 2 and "cannot open local database": check permissions of the data dir, or move `maya.sqlite` aside (back it up first).
- Corrupt capture log: `log.verify` with the recorded SHA-256; `session.export` skips an unreadable log.
- Back up: copy the data directory while the daemon is stopped. Delete a session: `session.delete`.
- Full verification: `./scripts/verify.sh`.
