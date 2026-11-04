#!/usr/bin/env bash
# Fails if app views/models contain measured-looking string literals such as
# "14.1 V", "90 °C", "24.2%", "100 Hz". Displayed values must come from a `Reading`
# (apps/macos/Sources/MayaKit/Reading.swift), never from a literal.
# Code between `#if DEBUG` and `#endif` (previews, sample data) is ignored.
# See docs/PRD-maya-experience.md §3 and docs/agents/phase-0-build-brief.md Task 1.
set -euo pipefail
cd "$(dirname "$0")/.."

SRC="apps/macos/Sources"
# A digit, optional decimals, optional space, then a unit that ends the token.
UNITS='V|mV|A|°C|°F|%|bar|kPa|psi|RPM|rpm|km|km/h|km/l|l/100 ?km|Hz|kHz|mΩ|Ω|kbps|Mbps|ms|Nm|kW|hp|mm|L'
PATTERN="\"[^\"]*[0-9]([0-9.,]*)? ?(${UNITS})([^A-Za-z0-9][^\"]*)?\""

findings=$(
  find "$SRC" -name '*.swift' -print0 | sort -z | xargs -0 awk -v pat="$PATTERN" '
    FNR == 1 { depth = 0 }
    /^[[:space:]]*#if DEBUG/ { depth++; next }
    /^[[:space:]]*#endif/ && depth > 0 { depth--; next }
    depth == 0 && $0 !~ /^[[:space:]]*\/\// && $0 ~ pat { printf "%s:%d: %s\n", FILENAME, FNR, $0 }
  '
)

if [ -n "$findings" ]; then
  count=$(printf '%s\n' "$findings" | wc -l | tr -d ' ')
  printf '%s\n' "$findings"
  echo "check_no_literals: FAIL, $count measured-looking literal(s). Use Reading (or Reading.unavailable) instead." >&2
  exit 1
fi
echo "check_no_literals: OK"
