#!/usr/bin/env python3
"""Generate the synthetic traffic fixtures in fixtures/simulated/.

Deterministic: running it twice gives identical files. The IDs, periods and payloads
are MQB-*shaped* for testing only. They are not a capture from Maya and are not
evidence about any ECU (see fixtures/simulated/README.md).

    python3 -I scripts/make_traffic_fixtures.py
"""
import json
import random
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent / "fixtures" / "simulated"
HEADER = {"schema_version": 1, "kind": "maya.raw_can", "write_capable": False}

# (arbitration id, period ms, payload builder taking the frame index)
BROADCASTS = [
    (0x086, 10, lambda i: [i & 0x0F, 0x00, 0x7F, 0x00, 0x00, 0x00, 0x00, 0x00]),
    (0x0FD, 20, lambda i: [0x00, i & 0x0F, 0x10, 0x27, 0x00, 0x00, 0x00, 0x00]),
    (0x101, 20, lambda i: [i & 0x0F, 0x00, 0x00, 0x00, 0x80, 0x00, 0x00, 0x00]),
    (0x3C0, 100, lambda i: [0x00, i & 0x0F, 0x03, 0x00, 0x00, 0x00, 0x00, 0x00]),
    (0x6B4, 500, lambda i: [0x41, 0x55, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00]),
    (0x5F0, 1000, lambda i: [0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00]),
]


def frame(ts_ns, arb, data):
    return {
        "timestamp_ns": ts_ns,
        "direction": "rx",
        "channel": "obd_can",
        "arbitration_id": arb,
        "extended": False,
        "dlc": len(data),
        "data_hex": "".join(f"{b:02X}" for b in data),
        "remote": False,
    }


def broadcasts(duration_ms, rng):
    out = []
    for arb, period, payload in BROADCASTS:
        offset = rng.randint(0, period - 1) if period > 1 else 0
        i = 0
        t = offset
        while t < duration_ms:
            jitter_us = rng.randint(-150, 150)
            ts = max(0, t * 1_000_000 + jitter_us * 1_000)
            out.append(frame(ts, arb, payload(i)))
            i += 1
            t += period
    return out


def other_tester(duration_ms):
    """Another diagnostic tool keeping a session alive on the gateway (0x710 -> 0x77A)."""
    out = []
    for t in range(150, duration_ms, 200):
        out.append(frame(t * 1_000_000, 0x710, [0x02, 0x3E, 0x00, 0xAA, 0xAA, 0xAA, 0xAA, 0xAA]))
        out.append(frame(t * 1_000_000 + 4_000_000, 0x77A, [0x02, 0x7E, 0x00, 0xAA, 0xAA, 0xAA, 0xAA, 0xAA]))
    return out


def write(name, frames):
    frames.sort(key=lambda f: (f["timestamp_ns"], f["arbitration_id"]))
    lines = [json.dumps(HEADER, separators=(",", ":"))]
    lines += [json.dumps(f, separators=(",", ":")) for f in frames]
    (ROOT / name).write_text("\n".join(lines) + "\n")
    print(f"{name}: {len(frames)} frames")


def main():
    write("mqb-traffic.jsonl", broadcasts(2_000, random.Random(5)))
    write("mqb-with-tester.jsonl", broadcasts(1_000, random.Random(7)) + other_tester(1_000))


if __name__ == "__main__":
    main()
