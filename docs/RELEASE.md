# Release process

Releases are cut by the owner. Automation must not tag, publish or sign.

1. Branch from `develop`; update `CHANGELOG.md` and the version in `core/Cargo.toml` (`[workspace.package]`)  (`maya_rpc::CORE_VERSION` derives from it).
2. `./scripts/verify.sh` must print `verify: OK` with `cargo audit` and `cargo deny` installed (no SKIPPED lines).
3. Confirm `SAFETY.md` is still true: no transmit code, tripwire feature still fails to compile.
4. Build the daemon: `cd core && cargo build --release -p maya-daemon --locked`.
5. In Xcode (not available in CI here): build and run the SwiftUI app, VoiceOver/Dynamic Type pass, run XCTest.
6. Sign and notarize with the owner's Developer ID (owner-only), then tag `vX.Y.Z` and publish.
7. Rollback: re-install the previous notarized build. The SQLite schema migrations are additive (`IF NOT EXISTS`); back up `maya.sqlite` and `logs/` before upgrading.
