# Privacy

Maya is local-first. It has no accounts, no telemetry, no analytics and makes no outbound network calls. Ask Maya's provider, when one is attached, receives findings, readings and library text only, never a raw frame. This build does not attach a cloud provider and does not send that text anywhere.

## What is stored (on this Mac only)

Under `~/Library/Application Support/Maya` (or `MAYA_DATA_DIR`), directory mode 0700:

- `maya.sqlite`: vehicle profile (nickname, optional VIN you enter, model info), capture session metadata (adapter/firmware identity, serial device path, bitrate, timestamps, frame counts, notes), knowledge packs, stored AI/action-plan proposals.
- `logs/`: raw rx-only CAN capture files for each session (SHA-256 recorded).
- `twin/rehearsal.json`: the digital-twin rehearsal and its undo journal. It is a simulator state, not a reading from the car. A file that does not undo back to the shipped snapshot is ignored.

The seeded profile has no VIN. A VIN is only stored if you enter it.

## Logging

Diagnostic logs go to stderr via `tracing` and do not include VINs, frame contents, locations or file contents. Panics print a fixed message with no payload or source location. Do not paste raw logs or databases into bug reports without reviewing them: capture files can contain vehicle identifiers.

## Your control

- Export a session: RPC `session.export` (`{"id": ...}`) returns the session row plus its frames.
- Delete a session: RPC `session.delete` (`{"id": ...}`) removes the row and its raw log file (only files inside the Maya `logs/` directory).
- Delete everything: quit Maya and remove the data directory.
