# Maya design system

Made 2026-11-30 by the coordinator so the owner can refine Maya's design in OpenPencil and hand the changes to a coding
agent. Everything here except `CHANGES.md` is generated from code; do not edit the JSON by hand.
`tokens.json` and `motion.json` were regenerated on 2026-12-25 for the interface rework. `maya.fig` and `fig.json` still show the
earlier look and need rebuilding before the next round of edits in OpenPencil.

| File | What it holds |
|---|---|
| `maya.fig` | Open in OpenPencil. Pages: **Tokens** (colour and dimension variables, with modes), **Motion**, **States**, **Screens**. |
| `tokens.json` | Every design token in W3C format, each with `source: "file:line"`. |
| `motion.json` | Animation tokens, `@keyframes` with steps, and where reduced motion is honoured. |
| `fig.json` | Which tokens play which role (accent, surface…) and which screenshots go on the States and Screens pages. |
| `CHANGES.md` | The owner's change list for the coding agent. |

## The loop

1. Open `maya.fig` in OpenPencil. Change colours and sizes in the Variables panel (collections "Maya / Colour" and
   "Maya / Dimension"); the swatches and the States grid follow. Draw proposals over screenshots on the Screens page.
2. Record each change in `CHANGES.md`: the token name, old and new value, and the source line printed under its swatch.
3. Ask the coding agent: "Apply design/CHANGES.md in Maya." It edits the source lines, regenerates, rebuilds, screenshots.

## Regenerate

    python3 -I design/tools/extract_swift_tokens.py . apps/macos/Sources/MayaUI/Tokens.swift apps/macos/Sources   (the 2026-11-24 pilot extractor)
    python3 -I design/tools/build_fig.py .

The States grid is drawn from tokens, not captured from the app. Lint: `openpencil lint design/maya.fig --preset strict`
(at build time: 0 errors, 423 warnings; the warnings are mostly the reference sheet's own labels).
