# Production readiness

Honest, evidence-based scorecard. 10 means "verifiably complete"; anything that
could only be checked by reading, or that needs hardware / Xcode / a live CI run,
is scored down and listed under "Blocked on owner".

Audit date: 2026-10-12. Branch audited: `develop` at `4f80fff`.

## Baseline (before this work)

| # | Dimension | Score | Evidence |
|---|---|---|---|
| 1 | Build and run reproducible | 6 | `Cargo.lock` committed, `justfile`, smoke script; no single verify entry point, `just` not required but no fallback script, MSRV not verified |
| 2 | Tests | 5 | 66 unit tests pass; no property/fuzz tests on parsers; policy tests cover risk classes only, not service IDs; no "no transmit path" source-level proof |
| 3 | Static quality | 6 | `clippy --all-targets -D warnings` clean; `cargo fmt --check` FAILS |
| 4 | Security and safety | 6 | Allowlist/forbidden RPC, listen-only trait, policy engine; no dependency audit config, no service-ID policy, no compile-time sentinel |
| 5 | Reliability | 5 | `parse_slcan_line` slices `&str` at byte offsets (can panic on non-ASCII input); `expect` on poisoned mutexes; no panic hook; no session export/delete |
| 6 | Config and packaging | 2 | No CHANGELOG, no release doc, version only in Cargo.toml |
| 7 | CI | 4 | One workflow: test + clippy + JSON parse; no fmt, audit/deny, doc or safety-scan job; cannot be run (billing) |
| 8 | Docs | 5 | README, AGENTS, ARCHITECTURE, CONTRIBUTING, SECURITY_AND_WRITE_POLICY exist; no SAFETY.md, SECURITY.md, PRIVACY.md |
| 9 | UX / accessibility / performance | 3 | SwiftUI shell has zero accessibility annotations; no Xcode project; nothing verifiable without Xcode |
| 10 | Operability | 2 | No diagnostics export, no crash handling, no data export/delete |


## After (this branch)

Verified locally on rustc/cargo 1.94 (macOS): `cargo fmt --check`, `cargo clippy --workspace --all-targets -D warnings`, `cargo test --workspace --locked` all pass; `cargo check -p maya-policy --features transmit` fails with the tripwire `compile_error!`; `scripts/validate_schemas.py` passes. Not run: `cargo audit` / `cargo deny` (not installed; configured and wired into CI and `scripts/verify.sh`), CI (billing failure), `just` (not installed), MSRV 1.88 build (toolchain not installed), cargo-fuzz (needs nightly; property tests used instead), anything in Xcode.

| # | Dimension | Before | After | Notes |
|---|---|---|---|---|
| 1 | Build and run reproducible | 6 | 8 | `scripts/verify.sh` / `just verify`; MSRV corrected to 1.88 but unverified; no clean-clone run on another machine |
| 2 | Tests | 5 | 8 | SLCAN property tests, service-ID tests, source-scan no-transmit proofs, session export/delete test; no coverage measurement, no cargo-fuzz target |
| 3 | Static quality | 6 | 9 | fmt and clippy -D warnings clean on 1.94 |
| 4 | Security and privacy | 6 | 8 | Compile-time tripwire, deny-by-default service policy, SECURITY.md, deny.toml; audit not actually run, `log.verify` accepts arbitrary local path |
| 5 | Reliability | 5 | 8 | Parser panic fixed, lock-poison recovery, panic hook, clean DB-open failure, session export/delete; no DB backup tooling |
| 6 | Config and packaging | 2 | 6 | CHANGELOG, RELEASE.md, lockfile, versioning; no app bundle/signing (needs Xcode + owner) |
| 7 | CI | 4 | 7 | fmt, clippy, test, MSRV, tripwire, audit, deny, schemas; cannot be executed (billing), unvalidated by actionlint |
| 8 | Docs | 5 | 9 | SAFETY, SECURITY, PRIVACY, CHANGELOG, RELEASE, diagnostics runbook; ARCHITECTURE/AGENTS/README updated |
| 9 | UX / accessibility / performance | 3 | 3 | SwiftUI untouched: not verifiable without Xcode |
| 10 | Operability | 2 | 6 | core.health, runbook, privacy-safe panic hook, export/delete; no structured JSON log mode wired, no crash reporting (intentionally, privacy) |

## Blocked on owner

- Xcode: build the SwiftUI app, add accessibility labels/VoiceOver/Dynamic Type, run XCTest, UI performance check.
- Developer ID signing, notarization, tagging and publishing releases.
- Install and run `cargo audit` and `cargo deny` (or fix GitHub Actions billing so CI runs them).
- Optional: cargo-fuzz targets on a nightly toolchain.
- Real-vehicle validation with a listen-only CANable (manual; never automated).
- LICENSE: workspace has now been explicitly aligned with the private, all-rights-reserved designation (`license = "UNLICENSED"`, `publish = false`, cargo-deny configured to ignore private crates). Any future public licensing or open-source distribution decision remains with the owner.

## Update 2026-10-20 (branch `harsha/path-to-10`)

See `docs/plans/2026-10-20-path-to-10.md` for the full rating. Changes against the rows above:
UX 3 -> 6 (the app is now a buildable Swift package that drives maya-core, with
accessibility labels; still no visual/VoiceOver check or signed bundle), Tests 8 -> 9
(Swift tests against the real daemon, golden replay, asserting smoke), Security 8 -> 9
(`log.verify` confined to owned logs; audit/deny still not run).
