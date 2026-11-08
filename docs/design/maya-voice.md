# Maya's visual voice

> The canonical design system is now `DESIGN.md` at the repo root (token frontmatter plus rules), with `.impeccable/design.json` as its sidecar. This file keeps the reasoning behind those rules.

Notes for anyone (human or agent) designing screens, so the app keeps its own character instead of drifting back to the generic dark-dashboard kit. The colour rules come from PRD §10. These notes cover the axes the PRD leaves open.

## The four rules

1. **Maya speaks in serif. Data never does.** New York (`MayaType.voice`) is used only where the car speaks in the first person: the Home greeting, its status line, and Ask Maya replies. Labels, values, tables and buttons use SF Pro. If a sentence isn't Maya talking, it isn't serif.
2. **Readouts are instrument numerals.** `MayaType.value` is SF Pro *Expanded*: light at large sizes, tabular digits, units set smaller beside them. Like an instrument cluster, not a stat tile.
3. **One object per page.** Each page has at most one raised `Card` (on Home, the bus-activity instrument). Everything else is a `QuietSection`: a title with a hairline running out to the right, with content sitting on the floor. Selected things that behave like objects (a Health system's detail, a Diagnostics step) may be cards. A grid of identical cards is a smell.
4. **One motion moment.** On load the lotus draws itself and the bus trace sweeps in. Nothing else animates its entrance. Motion otherwise answers an action: the sidebar pill, the Inspector sliding open, a changed byte flashing.

## Colour

| Name | Hex | Use |
|---|---|---|
| Piano black | `#0C0C0D` | Window floor (PRD) |
| Walnut | `#15130F` | The one raised object; the L&K cabin's dark brown trim |
| Instrument white | `#F2EFE8` | Text |
| Ash | `#9B968C` | Secondary text |
| Lotus gold | `#D4AF37` | The only accent: selection, focus, Maya's glyph, key actions |

Status colours (ok, watch, fault) are only for state, and always come with words.

## Copy

- Write sentences, not separator strings. "Replay of mqb-idle.jsonl", not "Replay · mqb-idle.jsonl"; "Observing, read-only", not "Observing · read-only". The PRD's recorded-age suffix ("· 3h ago") is the one exception, by spec.
- Monospace only for things that really are code: CAN IDs, hex payloads, operation IDs.
- No all-caps labels, no `→` on buttons, no exclamation marks.

## Tried and rejected

- **Staggered fade-and-rise on every section.** Removed: it read as generated and slowed the page.
- **Boxed readouts with dividers.** Replaced with spaced expanded numerals inside the single instrument.
