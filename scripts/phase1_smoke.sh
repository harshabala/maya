#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export MAYA_ROOT="$ROOT"
export MAYA_DATA_DIR="${TMPDIR:-/tmp}/maya-phase1-smoke"
mkdir -p "$MAYA_DATA_DIR"
cd "$ROOT/core"
FIXTURE="$ROOT/fixtures/simulated/mqb-idle.jsonl"
printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"core.hello","params":{}}' \
  '{"jsonrpc":"2.0","id":2,"method":"capture.start","params":{"source":"simulator"}}' \
  "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"replay.load\",\"params\":{\"source\":\"replay\",\"path\":\"$FIXTURE\"}}" \
  '{"jsonrpc":"2.0","id":4,"method":"capture.frames","params":{"limit":3}}' \
  '{"jsonrpc":"2.0","id":5,"method":"session.list","params":{}}' \
  '{"jsonrpc":"2.0","id":6,"method":"adapter.send","params":{}}' \
  '{"jsonrpc":"2.0","id":7,"method":"core.shutdown","params":{}}' \
  | cargo run -q -p maya-daemon -- --stdio --memory
echo
echo "Phase 1 smoke finished (simulator + fixture replay). Hardware not required."
