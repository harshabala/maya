# Privacy

Maya is local-first. It has no accounts of its own, no telemetry and no analytics. It makes no outbound network calls unless you turn on Google Drive, described below. Ask Maya's provider, when one is attached, receives findings, readings and library text only, never a raw frame. This build does not attach a cloud provider and does not send that text anywhere.

## What is stored (on this Mac only)

Under `~/Library/Application Support/Maya` (or `MAYA_DATA_DIR`), directory mode 0700:

- `maya.sqlite`: vehicle profile (nickname, optional VIN you enter, model info), capture session metadata (adapter/firmware identity, serial device path, bitrate, timestamps, frame counts, notes), knowledge packs, stored AI/action-plan proposals.
- `logs/`: raw rx-only CAN capture files for each session (SHA-256 recorded).
- Coolant tank readings you save on Health stay in the app's own settings on this Mac. They are not part of a recording or a backup.
- `twin/rehearsal.json`: the digital-twin rehearsal and its undo journal. It is a simulator state, not a reading from the car. A file that does not undo back to the shipped snapshot is ignored.

The seeded profile has no VIN. A VIN is only stored if you enter it.

## Google Drive (off until you sign in)

- **What is sent:** recordings made from the car, each locked on this Mac first (ChaCha20-Poly1305, with a key only you hold). Demo data, replays, the database, your name and any VIN stay here. Google sees a random file name, the size and the time.
- **What Maya can see there:** only files it made itself (Google's `drive.file` permission), in a folder called Maya.
- **Where the keys are:** your Google sign-in and recovery key are in this Mac's keychain. Your account's address and the client ID are in Maya's preferences. `backup/ledger.json` in the data directory lists what was uploaded, with paths on this Mac.
- **When a recording leaves this Mac:** only with "Free space on this Mac" on, and only after Google confirms it holds the same bytes.
- **Signing out** withdraws Maya's permission. Files already in Drive stay until you delete them there. Deleting a session in Maya does not delete its copy in Drive.

The core still has no network code. Only the app's `Backup` folder talks to Google.

## Logging

Diagnostic logs go to stderr via `tracing` and do not include VINs, frame contents, locations or file contents. Panics print a fixed message with no payload or source location. Do not paste raw logs or databases into bug reports without reviewing them: capture files can contain vehicle identifiers.

## Your control

- Export a session: RPC `session.export` (`{"id": ...}`) returns the session row plus its frames.
- Delete a session: RPC `session.delete` (`{"id": ...}`) removes the row and its raw log file (only files inside the Maya `logs/` directory).
- Delete everything: quit Maya and remove the data directory.
