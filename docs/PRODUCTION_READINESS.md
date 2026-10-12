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

