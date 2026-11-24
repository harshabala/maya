# Maya design system (machine-readable)

Pilot for Narada workstream 3d, made 2026-11-24 by the coordinator. These files are generated from
`apps/macos/Sources/MayaUI/Tokens.swift`. Do not edit them by hand.

- `tokens.json`: 41 tokens: 20 `MayaPalette` colours (dark as the base value, light as a mode; opacity-based ones
  kept as expressions), 12 radius and space values, 8 `MayaType` styles, and the card shadow. Each has
  `source: "file:line"`.
- `motion.json`: 7 `MayaMotion` animations (springs with response and damping, curves with durations, and
  `breathe` repeating forever), plus every reduce-motion check in the app sources.
- `tools/extract_swift_tokens.py`: the reference extractor. Narada's `narada design extract` must reproduce these
  files exactly (golden test).

Not yet captured: the helper functions `MayaType.value/voice/unit` and `MayaMotion.choose/rise`. They take
parameters, so they are documented in the Motion page of the `.fig`, not as tokens.

Regenerate:

    python3 -I design/tools/extract_swift_tokens.py . apps/macos/Sources/MayaUI/Tokens.swift apps/macos/Sources
