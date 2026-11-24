"""Reference extractor for SwiftUI token files (pilot for Narada workstream 3d).

Usage: python3 -I extract_swift_tokens.py <repo> <Tokens.swift relative path> [<swift source root>]
Writes <repo>/design/tokens.json and <repo>/design/motion.json (sorted, deterministic).
Recognises: `static let x: CGFloat = n`, `Font.system(size:weight:design:)`, `Color(hex:)`,
`pick(dark:light:)` and `scheme == .dark ? a : b` pairs, `Animation.spring/easeInOut/...`, and `curve(n)`.
"""

import json
import re
import sys
from pathlib import Path

repo = Path(sys.argv[1]).resolve()
token_file = repo / sys.argv[2]
swift_root = repo / (sys.argv[3] if len(sys.argv) > 3 else token_file.parent.as_posix())
lines = token_file.read_text(encoding="utf-8").splitlines()
rel = token_file.relative_to(repo).as_posix()

hexc = lambda h: "#" + h[2:].upper().rjust(6, "0")  # noqa: E731
tokens: dict[str, dict] = {}
motion: dict[str, dict] = {}
scope: list[str] = []
depth_stack: list[int] = []
depth = 0

for no, raw in enumerate(lines, 1):
    line = raw.split("//")[0]
    m = re.match(r"\s*(?:public\s+)?(?:enum|struct|extension)\s+([A-Za-z0-9_]+)", line)
    if m:
        scope.append(m.group(1))
        depth_stack.append(depth)
    depth += line.count("{") - line.count("}")
    while depth_stack and depth <= depth_stack[-1] and "}" in line:
        scope.pop()
        depth_stack.pop()
    owner = scope[-1] if scope else "Global"
    src = f"{rel}:{no}"

    d = re.search(r"static let (\w+): CGFloat = ([\d.]+)", line)
    if d:
        tokens[f"{owner}.{d.group(1)}"] = {"$type": "dimension", "$value": f"{d.group(2)}pt", "source": src}
        continue
    f = re.search(r"static let (\w+) = Font\.system\(size: ([\d.]+), weight: \.(\w+)(?:, design: \.(\w+))?\)", line)
    if f:
        val = {"fontSize": f"{f.group(2)}pt", "fontWeight": f.group(3), "fontFamily": f.group(4) or "system"}
        tokens[f"{owner}.{f.group(1)}"] = {"$type": "typography", "$value": val, "source": src}
        continue
    c = re.search(r"static let (\w+) = Color\(hex: (0x[0-9A-Fa-f]+)\)", line)
    if c:
        tokens[f"{owner}.{c.group(1)}"] = {"$type": "color", "$value": hexc(c.group(2)), "source": src}
        continue
    p = re.search(r"var (\w+): Color \{ pick\(dark: (0x[0-9A-Fa-f]+), light: (0x[0-9A-Fa-f]+)\)", line)
    if p:
        tokens[f"{owner}.{p.group(1)}"] = {"$type": "color", "$value": hexc(p.group(2)), "source": src,
                                           "$extensions": {"modes": {"light": hexc(p.group(3))}}}
        continue
    t = re.search(r"var (\w+): Color \{ (.+?) \}\s*$", line)
    if t:
        expr = " ".join(t.group(2).split())
        tern = re.search(r"(0x[0-9A-Fa-f]+|[\d.]+) : (0x[0-9A-Fa-f]+|[\d.]+)", expr)
        val = {"$type": "color", "$value": expr, "source": src, "$extensions": {"expression": True}}
        if tern:
            val["$extensions"]["modes"] = {"dark": tern.group(1), "light": tern.group(2)}
        tokens[f"{owner}.{t.group(1)}"] = val
        continue
    sh = re.search(r"var (\w+): (\w*Shadow) \{", line)
    if sh:  # multi-line `scheme == .dark ? Shadow(...) : Shadow(...)`
        block = " ".join(lines[no - 1:no + 5])
        found = re.findall(r"\w*Shadow\(color: (.+?), radius: ([\d.]+), y: ([\d.]+)\)", block)
        if found:
            mk = lambda s: {"color": " ".join(s[0].split()), "blur": f"{s[1]}pt", "offsetY": f"{s[2]}pt"}  # noqa: E731
            val = {"$type": "shadow", "$value": mk(found[0]), "source": src}
            if len(found) > 1:
                val["$extensions"] = {"modes": {"light": mk(found[1])}}
            tokens[f"{owner}.{sh.group(1)}"] = val
        continue
    a = re.search(r"static let (\w+) = (curve\(([\d.]+)\)|Animation\.[^\n]+)", line)
    if a:
        spec = " ".join(a.group(2).split())
        entry = {"$type": "transition", "$value": spec, "source": src}
        if a.group(3):
            entry["duration"] = f"{a.group(3)}s"
        s = re.search(r"response: ([\d.]+), dampingFraction: ([\d.]+)", spec)
        if s:
            entry["spring"] = {"response": float(s.group(1)), "dampingFraction": float(s.group(2))}
        e = re.search(r"\.(easeInOut|easeIn|easeOut|linear)\(duration: ([\d.]+)\)", spec)
        if e:
            entry["easing"], entry["duration"] = e.group(1), f"{e.group(2)}s"
        if "repeatForever" in spec:
            entry["repeat"] = "forever"
        motion[f"{owner}.{a.group(1)}"] = entry

reduced = []
for sw in sorted(swift_root.rglob("*.swift")):
    text = sw.read_text(encoding="utf-8", errors="replace")
    for m in re.finditer(r"accessibilityReduceMotion|reduceMotion", text):
        reduced.append(f"{sw.relative_to(repo).as_posix()}:{text.count(chr(10), 0, m.start()) + 1}")

design = repo / "design"
design.mkdir(exist_ok=True)
(design / "tokens.json").write_text(json.dumps({
    "$schema": "https://www.designtokens.org/TR/drafts/format/",
    "$description": f"Extracted from {rel} by the 3d pilot extractor. Dark is the base value; light is a mode. Do not edit by hand.",
    "tokens": dict(sorted(tokens.items())),
}, indent=2, sort_keys=True) + "\n", encoding="utf-8")
(design / "motion.json").write_text(json.dumps({
    "$description": "SwiftUI animation tokens and every reduce-motion check in the app sources.",
    "motion_tokens": dict(sorted(motion.items())),
    "keyframes": {},
    "reduced_motion_sources": sorted(set(reduced)),
}, indent=2, sort_keys=True) + "\n", encoding="utf-8")
types: dict[str, int] = {}
for v in tokens.values():
    types[v["$type"]] = types.get(v["$type"], 0) + 1
print(json.dumps({"tokens": len(tokens), "by_type": types, "motion": len(motion),
                  "reduced_motion_refs": len(set(reduced))}, indent=1))
