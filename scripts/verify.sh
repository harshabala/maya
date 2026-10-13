#!/usr/bin/env bash
# Single entry point for local verification. Mirrors .github/workflows/ci.yml.
# Never touches hardware or a vehicle. Optional tools are skipped with a notice.
set -euo pipefail
cd "$(dirname "$0")/.."

cd core
echo "== fmt";    cargo fmt --all -- --check
echo "== clippy"; cargo clippy --workspace --all-targets -- -D warnings
echo "== test";   cargo test --workspace --locked

echo "== transmit tripwire (must FAIL to compile)"
if cargo check -p maya-policy --features transmit >/dev/null 2>&1; then
  echo "FAIL: the 'transmit' feature compiled; the no-transmit boundary is broken" >&2
  exit 1
fi
echo "ok: feature 'transmit' is rejected at compile time"

if command -v cargo-audit >/dev/null 2>&1; then
  echo "== audit"; cargo audit
else
  echo "== audit: SKIPPED (install: cargo install cargo-audit --locked)"
fi
if command -v cargo-deny >/dev/null 2>&1; then
  echo "== deny"; cargo deny check
else
  echo "== deny: SKIPPED (install: cargo install cargo-deny --locked)"
fi
cd ..

echo "== schemas"; python3 scripts/validate_schemas.py
echo "verify: OK"
