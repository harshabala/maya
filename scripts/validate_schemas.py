#!/usr/bin/env python3
"""Minimal JSON existence check for contract files. Full Draft-2020 validation comes later."""
from pathlib import Path
import json
import sys

root = Path(__file__).resolve().parents[1] / "contracts"
ok = True
for path in sorted(root.rglob("*.json")):
    try:
        json.loads(path.read_text())
        print(f"ok  {path.relative_to(root)}")
    except json.JSONDecodeError as err:
        print(f"bad {path}: {err}")
        ok = False
sys.exit(0 if ok else 1)
