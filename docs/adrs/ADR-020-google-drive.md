# ADR-020 Recordings in Google Drive

Status: accepted (owner approved upload with Google sign-in, then removing the local copy, 2026-12-24)
Builds on: PRD §6.13. Amends: "no cloud upload".

## Decision

- **The app does it, not the core.** The core keeps its no-network rule and its test. `MayaKit/Backup` is the only code that talks to Google.
- **Order of work:** lock the recording, prove the locked file opens to the same bytes, upload it in resumable pieces, and compare Google's SHA-256 and size with ours. Removing the local copy asks Google again first, and checks that the local file is still the one that was uploaded.
- **Only recordings from the car** (`source_kind` is `serial`). A session is listed after it ends, so nothing is read while it is written.
- **Sign-in:** the system's sheet, PKCE, the `drive.file` scope, no client secret. The owner makes the client ID (`docs/google-drive-setup.md`).
- Uploads avoid hotspots, Low Data Mode and Low Power Mode.

## Changes from the PRD

- ChaCha20-Poly1305 with a key per file, from CryptoKit, instead of XChaCha20. A fresh key per file removes the nonce worry XChaCha20 solves, and adds no dependency.
- A random recovery key instead of a passphrase. It needs no Argon2 and can't be a weak one.
- One file per recording, not deduplicated chunks. Recordings never change, so there is nothing to deduplicate.

## Not built

- The database (trips, findings, settings) is not uploaded yet. It is small and needs a safe snapshot from the core.
- A new Mac can take the recovery key, but can't list or fetch another Mac's recordings yet.
- Any synced folder, iCloud Drive and pruning.
