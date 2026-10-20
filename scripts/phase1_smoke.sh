#!/usr/bin/env bash
# End-to-end smoke of maya-daemon over stdio: simulator + fixture replay, no hardware.
# Fails (non-zero) unless every response matches the observer-only contract.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export MAYA_ROOT="$ROOT"
MAYA_DATA_DIR="$(mktemp -d "${TMPDIR:-/tmp}/maya-phase1-smoke.XXXXXX")"
export MAYA_DATA_DIR
trap 'rm -rf "$MAYA_DATA_DIR"' EXIT
cd "$ROOT/core"
FIXTURE="$ROOT/fixtures/simulated/mqb-idle.jsonl"
OUT="$MAYA_DATA_DIR/responses.jsonl"
printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"core.hello","params":{}}' \
  '{"jsonrpc":"2.0","id":2,"method":"capture.start","params":{"source":"simulator"}}' \
  "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"replay.load\",\"params\":{\"source\":\"replay\",\"path\":\"$FIXTURE\"}}" \
  '{"jsonrpc":"2.0","id":4,"method":"capture.frames","params":{"limit":3}}' \
  '{"jsonrpc":"2.0","id":5,"method":"session.list","params":{}}' \
  '{"jsonrpc":"2.0","id":6,"method":"adapter.send","params":{}}' \
  '{"jsonrpc":"2.0","id":7,"method":"core.health","params":{}}' \
  '{"jsonrpc":"2.0","id":8,"method":"core.shutdown","params":{}}' \
  | cargo run -q -p maya-daemon -- --stdio --memory > "$OUT"
cat "$OUT"

python3 - "$OUT" <<'PY'
import json, sys
r = {}
for line in open(sys.argv[1]):
    msg = json.loads(line)
    r[msg["id"]] = msg
def res(i):
    assert "error" not in r[i], f"id {i}: {r[i]}"
    return r[i]["result"]
assert len(r) == 8, f"expected 8 responses, got {len(r)}"
assert res(1)["write_capable"] is False and res(1)["operating_mode"] == "observer"
for i in (2, 3):
    s = res(i)
    assert s["frame_count"] == 12 and s["transmitting"] is False and s["listen_only"] is True, s
    assert len(s["log_sha256"]) == 64, s
frames = res(4)["frames"]
assert len(frames) == 3 and all(f["direction"] == "rx" for f in frames), frames
assert len(res(5)["sessions"]) == 2
assert r[6]["error"]["code"] == -32601 and "forbidden" in r[6]["error"]["message"], r[6]
h = res(7)
assert h["ok"] is True and h["database"] == "ok" and h["write_capable"] is False and h["transmitting"] is False, h
assert res(8)["ok"] is True
print("smoke assertions: 8/8 responses OK")
PY
echo "Phase 1 smoke finished (simulator + fixture replay). Hardware not required."
