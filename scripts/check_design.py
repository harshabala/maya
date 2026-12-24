#!/usr/bin/env python3
"""Fails when the app leaves its design system.

1. Contrast: every text colour in Tokens.swift clears 4.5:1 on every surface it can sit on,
   in dark and light, including hover, selection and status-capsule fills.
2. Sources: icons come from the Phosphor set, and fonts and colours from Tokens.swift.
3. Icons: every IconName case is drawn somewhere.
"""
import re
import sys
from pathlib import Path

SOURCES = Path(__file__).resolve().parent.parent / "apps/macos/Sources"
TOKENS = SOURCES / "MayaUI/Tokens.swift"
MINIMUM = 4.5

LINT = [
    (r"systemName:|systemImage:|(?<!\w)Label\(\"", "SF Symbol: use Icon or IconLabel"),
    (r"\.font\(\s*\.(?!inherit)", "raw font: use MayaType"),
    (r"Color\(hex:|Color\(red:|Color\.(black|white|red|green|blue|yellow|orange|gray|primary|secondary)\b", "raw colour: use MayaPalette"),
    (r"(foregroundStyle|fill|stroke|strokeBorder|tint)\(\.(black|white|red|green|blue|yellow|orange|gray|primary|secondary)\b", "raw colour: use MayaPalette"),
]


def rgb(value):
    return tuple(int(value[i : i + 2], 16) / 255 for i in (0, 2, 4))


def over(top, alpha, base):
    return tuple(t * alpha + b * (1 - alpha) for t, b in zip(top, base))


def luminance(colour):
    linear = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in colour]
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]


def contrast(a, b):
    high, low = sorted((luminance(a), luminance(b)), reverse=True)
    return (high + 0.05) / (low + 0.05)


def one(pattern, text, what):
    found = re.search(pattern, text)
    if not found:
        sys.exit(f"check_design: FAIL, could not read {what} from its source; update this script")
    return found


def contrast_failures(tokens):
    pairs = {}
    for name, dark, light in re.findall(
        r"(?:public var (?=\w+: Color \{ pick)|case \.)(\w+): (?:Color \{ |return )pick\(dark: 0x(\w{6}), light: 0x(\w{6})\)", tokens
    ):
        pairs[name] = {"dark": rgb(dark), "light": rgb(light)}
    texts = ["text", "muted", "faint", "lotus", "ok", "watch", "fault", "info"]
    surfaces = ["background", "chrome", "surface", "raised", "hover"]
    missing = [n for n in texts + surfaces + ["onLotus"] if n not in pairs]
    if missing:
        sys.exit(f"check_design: FAIL, tokens not found: {', '.join(missing)}")

    wash = one(r"var wash.*?\? ([\d.]+) : ([\d.]+)", tokens, "wash")
    soft = one(r"var lotusSoft.*?0x(\w{6}).*?\? ([\d.]+) : ([\d.]+)", tokens, "lotusSoft")
    chrome = (SOURCES / "MayaUI/Chrome.swift").read_text()
    capsule = one(r"background\(color\.opacity\(([\d.]+)\), in: Capsule", chrome, "the capsule fill")

    failures = []
    for index, scheme in enumerate(("dark", "light")):
        ink = (1, 1, 1) if scheme == "dark" else (0, 0, 0)
        fills = {name: pairs[name][scheme] for name in surfaces}
        for name in ("background", "chrome", "surface", "raised"):
            base = pairs[name][scheme]
            fills[f"wash on {name}"] = over(ink, float(wash[index + 1]), base)
            fills[f"selection on {name}"] = over(rgb(soft[1]), float(soft[index + 2]), base)
        checks = [(t, pairs[t][scheme], f, c) for t in texts for f, c in fills.items()]
        checks.append(("onLotus", pairs["onLotus"][scheme], "lotus", pairs["lotus"][scheme]))
        for tone in ("ok", "watch", "fault", "info"):
            for name in ("background", "surface"):
                fill = over(pairs[tone][scheme], float(capsule[1]), pairs[name][scheme])
                checks.append((tone, pairs[tone][scheme], f"its capsule on {name}", fill))
        for text, colour, fill_name, fill in checks:
            ratio = contrast(colour, fill)
            if ratio < MINIMUM:
                failures.append(f"{scheme}: {text} on {fill_name} is {ratio:.2f}:1, needs {MINIMUM}:1")
    return failures


def source_failures():
    failures, used = [], ""
    for path in sorted(SOURCES.rglob("*.swift")):
        source = path.read_text()
        if path.name not in ("IconName.swift", "PhosphorPaths.swift"):
            used += source
        if path == TOKENS:
            continue
        for number, line in enumerate(source.splitlines(), 1):
            if line.lstrip().startswith("//"):
                continue
            for pattern, message in LINT:
                if re.search(pattern, line):
                    failures.append(f"{path.relative_to(SOURCES)}:{number}: {message}")
    cases = re.search(r"enum IconName.*?\{(.*?)\n\}", (SOURCES / "MayaKit/IconName.swift").read_text(), re.S)[1]
    names = [n.split("=")[0].strip() for line in re.findall(r"case ([^\n/]+)", cases) for n in line.split(",")]
    for name in filter(None, names):
        if not re.search(rf"\.{name}\b", used):
            failures.append(f"MayaKit/IconName.swift: {name} is never used")
    return failures


failures = contrast_failures(TOKENS.read_text()) + source_failures()
for failure in failures:
    print(failure)
if failures:
    sys.exit(f"check_design: FAIL, {len(failures)} problem(s)")
print("check_design: OK")
