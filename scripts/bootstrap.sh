#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
echo "Maya bootstrap"
command -v rustc >/dev/null || { echo "Install Rust via rustup"; exit 1; }
command -v python3 >/dev/null
python3 -m venv .venv
# shellcheck disable=SC1091
source .venv/bin/activate
pip install -q python-can cantools udsoncan pyserial
cd core
cargo test
echo "Phase 0 core tests passed."
echo "Full SwiftUI app requires Xcode.app (this machine currently has Command Line Tools only)."
