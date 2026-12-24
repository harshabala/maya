---
name: Maya
description: A quiet instrument for one car. Piano black, walnut, wide numerals, one gold mark.
colors:
  piano-black: "#0C0C0D"
  cabin-shadow: "#100F0D"
  walnut: "#15130F"
  walnut-raised: "#1D1A16"
  walnut-hover: "#25221D"
  instrument-white: "#F2EFE8"
  ash: "#ACA69B"
  smoke: "#99938A"
  hairline: "rgba(255, 255, 255, 0.08)"
  hairline-strong: "rgba(255, 255, 255, 0.16)"
  lotus-gold: "#D4AF37"
  lotus-gold-wash: "rgba(212, 175, 55, 0.11)"
  lotus-gold-on-light: "#775C0E"
  parchment: "#F6F4EF"
  parchment-chrome: "#EFECE5"
  cream: "#FFFDF9"
  ink: "#16161A"
  state-ok: "#7FB58A"
  state-watch: "#D9A441"
  state-fault: "#E27A6F"
  state-info: "#9A9A9F"
typography:
  voice-display:
    fontFamily: "New York, ui-serif, Georgia, serif"
    fontSize: "32px"
    fontWeight: 400
    lineHeight: 1.15
  voice-body:
    fontFamily: "New York, ui-serif, Georgia, serif"
    fontSize: "16px"
    fontWeight: 400
    lineHeight: 1.45
  title:
    fontFamily: "SF Pro Text, -apple-system, system-ui, sans-serif"
    fontSize: "22px"
    fontWeight: 500
    lineHeight: 1.3
  headline:
    fontFamily: "SF Pro Text, -apple-system, system-ui, sans-serif"
    fontSize: "14px"
    fontWeight: 500
    lineHeight: 1.35
  body:
    fontFamily: "SF Pro Text, -apple-system, system-ui, sans-serif"
    fontSize: "13px"
    fontWeight: 400
    lineHeight: 1.45
  label:
    fontFamily: "SF Pro Text, -apple-system, system-ui, sans-serif"
    fontSize: "11px"
    fontWeight: 500
    lineHeight: 1.3
    letterSpacing: "0.02em"
  readout-hero:
    fontFamily: "SF Pro Expanded, -apple-system, system-ui, sans-serif"
    fontSize: "40px"
    fontWeight: 400
    lineHeight: 1
    fontFeature: "\"tnum\" 1"
  readout:
    fontFamily: "SF Pro Expanded, -apple-system, system-ui, sans-serif"
    fontSize: "26px"
    fontWeight: 400
    lineHeight: 1
    fontFeature: "\"tnum\" 1"
  code:
    fontFamily: "SF Mono, ui-monospace, Menlo, monospace"
    fontSize: "12px"
    fontWeight: 400
    lineHeight: 1.4
rounded:
  control: "8px"
  card: "14px"
  hero: "20px"
  capsule: "9999px"
spacing:
  s2: "2px"
  s4: "4px"
  s8: "8px"
  s12: "12px"
  s16: "16px"
  s20: "20px"
  s24: "24px"
  s32: "32px"
  s48: "48px"
components:
  button-key:
    backgroundColor: "{colors.lotus-gold-wash}"
    textColor: "{colors.lotus-gold}"
    typography: "{typography.label}"
    rounded: "{rounded.control}"
    padding: "5px 12px"
  button-quiet:
    backgroundColor: "{colors.walnut-raised}"
    textColor: "{colors.instrument-white}"
    rounded: "{rounded.control}"
    padding: "5px 12px"
  button-send:
    backgroundColor: "{colors.lotus-gold}"
    textColor: "#16130A"
    rounded: "{rounded.capsule}"
    size: "28px"
  instrument:
    backgroundColor: "{colors.walnut}"
    textColor: "{colors.instrument-white}"
    rounded: "{rounded.hero}"
    padding: "20px"
  panel:
    backgroundColor: "{colors.walnut}"
    textColor: "{colors.instrument-white}"
    rounded: "{rounded.card}"
    padding: "16px"
  status-capsule:
    textColor: "{colors.state-watch}"
    rounded: "{rounded.capsule}"
    padding: "3px 8px"
  sidebar-item:
    textColor: "{colors.ash}"
    rounded: "{rounded.control}"
    height: "30px"
    padding: "0 8px"
  sidebar-item-selected:
    backgroundColor: "{colors.lotus-gold-wash}"
    textColor: "{colors.instrument-white}"
    rounded: "{rounded.control}"
    height: "30px"
  ask-bar:
    textColor: "{colors.instrument-white}"
    rounded: "{rounded.capsule}"
    height: "44px"
    padding: "0 8px 0 16px"
---

# Design System: Maya

## Overview

**Creative North Star: "The Instrument Cabin"**

Maya looks like the cabin of the 2018 Octavia L&K it was built for, at night: a piano-black floor, dark walnut trim, the wide numerals of an instrument cluster, and one gold mark that belongs to Maya. Nothing is decorative. Every surface either holds a reading or gets out of its way. The page has a single lit object, and everything else sits on the floor under a hairline title, the way a well-made dashboard puts one cluster in front of you and keeps the rest of the cabin dark.

Two voices share the screen and never mix. When the car speaks in the first person (the greeting, its one-line status, its replies in Ask Maya), it speaks in New York, Apple's serif. When the app shows data, it uses SF Pro, and readouts use SF Pro Expanded so a number reads like a gauge, not a statistic. Unknown values are shown as an em dash with a reason, never a guess. The honesty is part of the look.

The system rejects the generic dark dashboard: grids of identical rounded cards, glowing accents, a fade-in on every section, monospaced numerals everywhere, and labels glued together with middle dots.

**Key Characteristics:**
- Piano black and walnut, warm rather than neutral grey.
- One accent, lotus gold, used sparingly.
- One raised object per page; everything else is a quiet section on the floor.
- A serif voice for the car, instrument numerals for its readings.
- Motion that answers an action; one signature moment on load.

## Colors

A warm, near-monochrome cabin with a single gold accent and four state colours that only ever describe machine state.

### Primary
- **Lotus Gold** (`{colors.lotus-gold}`): Maya's mark and the only accent. It is used for the selected sidebar row and its icon, focus rings, the lotus glyph, the one key action on a screen (Load replay, Send), and the changed-byte flash. On light backgrounds it darkens to Lotus Gold on Light (`{colors.lotus-gold-on-light}`) to keep its contrast. Its wash (`{colors.lotus-gold-wash}`) fills selected rows and key buttons.

### Neutral
- **Piano Black** (`{colors.piano-black}`): the window floor, behind everything.
- **Cabin Shadow** (`{colors.cabin-shadow}`): the sidebar and right column, one step off the floor.
- **Walnut** (`{colors.walnut}`): the one raised object on a page (Home's bus instrument, a Diagnostics step, the car on Health). Taken from the L&K cabin's dark brown trim.
- **Walnut Raised** (`{colors.walnut-raised}`) and **Walnut Hover** (`{colors.walnut-hover}`): quiet buttons and pressed or hovered controls.
- **Instrument White** (`{colors.instrument-white}`): primary text and readouts.
- **Ash** (`{colors.ash}`): secondary text, labels, unselected sidebar rows.
- **Smoke** (`{colors.smoke}`): the faintest text: unit captions, timestamps, the em dash of an unavailable value.
- **Hairline** (`{colors.hairline}`) and **Hairline Strong** (`{colors.hairline-strong}`): dividers, section rules and panel edges.
- **Parchment** (`{colors.parchment}`), **Parchment Chrome** (`{colors.parchment-chrome}`), **Cream** (`{colors.cream}`) and **Ink** (`{colors.ink}`): the light-mode floor, chrome, surface and text.

### State colours
- **Ok** (`{colors.state-ok}`), **Watch** (`{colors.state-watch}`), **Fault** (`{colors.state-fault}`) and **Info** (`{colors.state-info}`) describe a reading's or a session's state, and nothing else. A replay is Watch (amber), a halt is Watch or Fault, an unknown state is Info.

### Named Rules
**The Readable Rule.** Every text colour clears 4.5:1 on every surface it can sit on, in both modes, Smoke included. `scripts/check_design.py` computes it from `Tokens.swift` and fails the build.

**The One Gold Rule.** Lotus gold is the only accent. If a second element on a screen wants to be gold, one of them is wrong.

**The State-Only Rule.** Green, amber and red describe machine state, and always appear with words beside them. They are never decoration, never a category colour, and never a chart palette.

## Typography

**Voice Font:** New York (with ui-serif, Georgia)
**Interface Font:** SF Pro Text (with -apple-system, system-ui)
**Readout Font:** SF Pro Expanded, regular, tabular figures
**Code Font:** SF Mono (with ui-monospace, Menlo)

**Character:** A literary serif for the car's own words beside a precise grotesk for everything else, so you always know whether Maya is speaking or the app is reporting. Readouts are set wide, like engraved cluster figures.

### Hierarchy
- **Voice display** (`{typography.voice-display}`): the Home greeting only, e.g. "Good evening, Harsha". No exclamation mark.
- **Voice body** (`{typography.voice-body}`): Maya's one-line status under the greeting, and Ask Maya replies (at 15 px). Keep it to about 70 characters per line.
- **Title** (`{typography.title}`): page titles (Health, Live, Faults, Diagnostics).
- **Headline** (`{typography.headline}`): section and panel titles.
- **Body** (`{typography.body}`): interface text, row labels and explanations.
- **Label** (`{typography.label}`): the legend above a readout, captions and subtitles. Sentence case, never all caps.
- **Readout** (`{typography.readout}`, and `{typography.readout-hero}` in the Inspector): every measured or counted number. The unit sits beside it, smaller and in Ash.
- **Code** (`{typography.code}`): CAN IDs, hex payloads, operation IDs and request bytes. Nothing else.

### Named Rules
**The Two Weights Rule.** Regular for reading, medium for titles and emphasis. Size, colour and space do the rest. Nothing is set under 11 px.

**The Two Voices Rule.** Serif means Maya is speaking in the first person. If a sentence isn't Maya talking, it isn't serif, and data is never serif.

**The Real Code Rule.** Monospace is only for things that really are code (identifiers, hex, bytes). Numbers people read, like rates, loads and temperatures, use the readout face.

## Layout

A native macOS window: a 200–260 px sidebar and a fluid main canvas. A 320 px right column, the Inspector or Ask Maya, slides in when a value is clicked or a question is asked, and is closed otherwise. The unified toolbar says where the data comes from on the left, and holds the "Search or ask Maya" field (⌘K) and the Inspector button on the right. A 28 px status bar closes the canvas; it never truncates, because it carries the safety words.

Health is the car itself (ADR-019). The body is glass: edges facing away are drawn stronger, so its shape reads without paint. Gold marks one route at a time, from the sensor in hand to the socket. Sensor dots keep one size on screen, and the nearest one within 22 px answers the pointer. The camera follows its target on one critically damped spring, so any move can be interrupted, and it never moves unasked.

Every page uses one frame (`Page`): 32 px gutters, 24 px top and bottom, content capped at 1080 px, a title with an optional status at its end, and one or two sentences on what the page shows. Sections are spaced 32 px apart on Home and 24 px elsewhere. The smallest window, 1100 by 700 with the right column open, must fit every page. Density rises with purpose: Home is airy, Health and Faults are medium, and Live and Diagnostics are dense.

Content scrolls under a floating Ask bar at the bottom of the canvas, with a fade behind it so text never collides with it. The bar hides while the right column is already showing Ask Maya.

### Named Rules
**The One Object Rule.** A page has at most one raised panel. On Home that's the bus-activity instrument. Everything else is a quiet section. A grid of identical cards means the rule was broken.

## Elevation & Depth

A hybrid: the floor is flat, and the single raised object is lifted by light, not by borders. A raised panel has a Walnut surface with a slight downward fade, a 1 px lit top edge (white at 12 % in dark mode) blending into the hairline, and one soft ambient shadow. Everything else has no depth at all.

### Shadow Vocabulary
- **Ambient lift, dark** (`0 8px 24px rgba(0, 0, 0, 0.35)`): under the one raised panel in dark mode.
- **Ambient lift, light** (`0 5px 14px rgba(58, 48, 32, 0.07)`): the same in light mode: short, warm and faint.
- **Floating** (`0 16px 36px rgba(0, 0, 0, 0.5)`): the command palette, over a dimmed window, and the Ask bar.

### Named Rules
**The Lit Edge Rule.** Depth comes from a light catching the top edge, never from a heavier border. A panel never gets both a coloured outline and a tinted fill.

## Shapes

Continuous (squircle) corners in three steps, by role: controls 8 px, panels 14 px, the hero object and the palette 20 px. Status labels and the Ask bar are full capsules. Selection is a soft gold wash, not an outline or a marker. The lotus mark is drawn as a stroke, never filled.

## Components

Machined and quiet: like a well-made switch. Precise edges, a small press, and gold only for the one key action.

### Buttons
- **Shape:** gently rounded (8 px).
- **Key action:** Lotus Gold text on its wash, with a gold hairline at 50 %. Medium 13 px, padding 5 × 12 px. One per screen.
- **Quiet:** Instrument White text on Walnut Raised with a hairline. Disabled dims to Smoke text at half the surface.
- **Send:** a 28 px gold circle with a bold upward arrow in near-black. It stays visible but turns Walnut Raised when there's nothing to send.
- **Press:** every button dips to 0.97 and springs back. Hover changes the fill, never the position.
- **Focus:** a 2 px gold ring.

### Choices
- **Chips** (`ChoiceChip`): filters and scenarios. An icon, a name and an optional count; the chosen one gets the gold wash.
- **Segments** (`SegmentedPill`): two to four views of the same thing. The thumb slides with a spring.

### Icons
- Phosphor, regular weight at 16 px and larger, bold at 12 px. The names are `IconName`; the drawings are generated by `scripts/phosphor.py` and drawn as shapes, so they take any colour and need no assets. No SF Symbols, and one icon never means two things in the same list.

### Status capsules
- **Style:** a 6 px state-coloured dot and caption text in the same colour, on that colour at 12 %. Full capsule, padding 3 × 8 px. Always words, never colour alone ("Replay of mqb-idle.jsonl", "Failed, halted").
- **Behaviour:** when the status changes, the dot dims twice, then holds still.

### Panels and the instrument
- **Corner:** 14 px for panels, 20 px for the hero instrument.
- **Background:** Walnut. Only the hero fades slightly downward.
- **Edge:** a hairline for panels; the lit top lip and the shadow for the hero alone.
- **Padding:** 16 px for panels, 20 px for the instrument.

### Quiet sections
- **Style:** a Headline title, then a hairline running out to the right edge (with an optional accessory such as quick actions at the end), then an optional Label subtitle, then the content directly on the floor. No background, no border, no shadow.

### Readouts
- **Style:** a Label legend in Ash, then the number in the readout face with its unit smaller in Ash, then one provenance line ("From replay" for a loaded recording file, "Recorded" only for a stored capture from the car, "Live" with a small green dot). An unavailable value is an em dash in Smoke, with its reason stated once for the group.
- **Behaviour:** clicking any readout opens the Inspector, which shows its source as a chain from origin to computation to value.

### Navigation
- **Sidebar:** sentence-case rows, 30 px tall, with a 16 px Phosphor icon. The selected row gets the gold wash, which slides between rows with a spring. Section labels are small and faint. The lotus, "Maya" and the car's name sit together at the top, once.
- **Planned:** work that has no data yet is listed on one page, with what each part is waiting for. A page never exists only to say it is empty.
- **Command palette:** a 600 px solid sheet at 20 px radius over a dimmed window, rows with a muted icon, a gold wash on the current row, and hints for move and open.

### Ask bar
- **Style:** a floating 44 px capsule with the lotus, a field, and the Send button. Focus gives it the 2 px gold ring.

### Lotus glyph (signature)
- The Maya mark: three stroked petals in Lotus Gold. It draws itself once per launch. It breathes (opacity 0.7 to 1 over 2.4 s) only while Maya is working, and dims to Smoke when the core is offline.

## Do's and Don'ts

### Do:
- **Do** keep one raised object per page, and put everything else in quiet sections.
- **Do** set Maya's first-person words in New York, and nothing else.
- **Do** set measured and counted numbers in SF Pro Expanded with tabular figures, units smaller beside them.
- **Do** show an unavailable value as an em dash in Smoke, and state its reason once per group.
- **Do** write sentences: "Replay of mqb-idle.jsonl", "Observing, read-only".
- **Do** keep motion fast and answering an action: springs for things that move, a 180 ms cross-fade between pages. Respect Reduce Motion with a short cross-fade.

### Don't:
- **Don't** build grids of identical rounded cards with the same shadow.
- **Don't** add a second accent colour, gradients on text, or glows of any kind.
- **Don't** use monospace for numbers people read. Keep it for IDs, hex and bytes.
- **Don't** join labels with middle dots ("A · B · C"). The PRD's recorded-age suffix ("· 3h ago") is the one exception.
- **Don't** use all-caps labels, exclamation marks, or an arrow tacked onto button text.
- **Don't** animate entrances on every section, or anything that moves on its own forever.
- **Don't** show a number without a source. If it isn't measured, counted or from the profile, it's a dash.
