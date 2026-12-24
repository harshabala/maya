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
echo "== smoke";   ./scripts/phase1_smoke.sh >/dev/null && echo "ok: phase1 smoke assertions passed"

# macOS app (SwiftPM). Its tests drive the real maya-daemon over stdio with --memory.
if [ "${MAYA_SKIP_SWIFT:-0}" != "1" ] && command -v swift >/dev/null 2>&1; then
  echo "== swift (apps/macos)"
  (cd core && cargo build -q -p maya-daemon)
  swift_test_args=()
  CLT=/Library/Developer/CommandLineTools
  if [ "$(xcode-select -p 2>/dev/null)" = "$CLT" ]; then
    # Command Line Tools only (no Xcode): the newest CLT SDK can lack the SwiftUI macro
    # plugin, and swift-testing's macro plugin is not on the default search path.
    if [ -z "${SDKROOT:-}" ] && [ -d "$CLT/SDKs/MacOSX26.sdk" ]; then
      export SDKROOT="$CLT/SDKs/MacOSX26.sdk"
    fi
    swift_test_args=(-Xswiftc -plugin-path -Xswiftc "$CLT/usr/lib/swift/host/plugins/testing")
  fi
  (cd apps/macos && swift build 2>&1 | grep -v "ld: warning: search path" && \
    swift test ${swift_test_args[@]+"${swift_test_args[@]}"} 2>&1 | grep -v "ld: warning: search path")
else
  echo "== swift: SKIPPED (no swift toolchain, or MAYA_SKIP_SWIFT=1)"
fi

echo "== no-literals"
./scripts/check_no_literals.sh

echo "== design"
python3 scripts/check_design.py

echo "verify: OK"
