---
name: Maya Diagnostic Cockpit
description: Calm, dense, precise diagnostic cockpit and vehicle intelligence layer for MQB platform
colors:
  primary: "#F2F2F2"
  neutral-bg: "#0E0E0F"
  neutral-surface: "#151517"
  neutral-surface-raised: "#1B1B1E"
  neutral-border: "rgba(255, 255, 255, 0.06)"
  text-primary: "#ECECEC"
  text-muted: "#8A8A90"
  text-faint: "#5C5C63"
  status-ok: "#7FB58A"
  status-warn: "#D9A441"
  status-fault: "#D9655A"
  status-info: "#8A8A90"
  brand-lotus: "#D4AF37"
  bus-cyan: "#6BA8C4"
typography:
  headline:
    fontFamily: "Inter, Geist, -apple-system, sans-serif"
    fontSize: "15px"
    fontWeight: 500
    lineHeight: 1.4
  body:
    fontFamily: "Inter, Geist, -apple-system, sans-serif"
    fontSize: "13px"
    fontWeight: 400
    lineHeight: 1.5
  mono:
    fontFamily: "JetBrains Mono, Berkeley Mono, Menlo, monospace"
    fontSize: "11px"
    fontWeight: 400
    lineHeight: 1.4
rounded:
  control: "6px"
  panel: "8px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "12px"
  lg: "16px"
  xl: "24px"
components:
  button-ghost:
    backgroundColor: "transparent"
    textColor: "{colors.text-primary}"
    rounded: "{rounded.control}"
    padding: "4px 8px"
  card-panel:
    backgroundColor: "{colors.neutral-surface}"
    textColor: "{colors.text-primary}"
    rounded: "{rounded.panel}"
    padding: "12px 14px"
---

# Design System

<!-- impeccable:design-schema 1 -->

## Overview

Maya is an engineering-grade vehicle diagnostic interface for the Škoda Octavia (MQB chassis 5E). The design aesthetic is calm, dense, and precise — inspired by Linear and Notion rather than consumer automotive apps. Telemetry data and ECU states are the hero; visual chrome stays quiet.

## Colors

- **Surfaces:**
  - Background (`--bg`): `#0E0E0F`
  - Base Surface (`--surface`): `#151517`
  - Raised Surface (`--surface-raised`): `#1B1B1E`
- **Borders:**
  - Structure Hairline (`--border`): `rgba(255, 255, 255, 0.06)`
  - Active / Focus Hairline: `rgba(255, 255, 255, 0.12)`
- **Typography:**
  - Primary Text (`--text`): `#ECECEC`
  - Secondary / Labels (`--text-muted`): `#8A8A90`
  - Subtle / Timestamps (`--text-faint`): `#5C5C63`
- **Accent:**
  - Warm Off-White (`--accent`): `#F2F2F2` (used exclusively for selection, active markers, and primary focus)
  - Zero blue anywhere in the interface.
- **Semantic Status (State-Only, Never Decorative):**
  - Normal / Active (`--status-ok`): `#7FB58A`
  - Warning (`--status-warn`): `#D9A441`
  - Fault (`--status-fault`): `#D9655A`
  - Informational (`--status-info`): `#8A8A90`

## Typography

- **UI Elements:** Inter, Geist, or Apple System Font (`-apple-system`), 13px base, 1.5 line height. Headings 15–18px weight 500. Sentence case for labels, buttons, and status strings. No all-caps slogans.
- **Technical Figures:** JetBrains Mono or Berkeley Mono (`.monospaced`) for CAN arbitration IDs, bitrates, hex payloads, ECU addresses, timestamps, and numeric sensor readings.

## Layout

- **Three-Column Operating Cockpit:**
  - **Header:** 38px height, single horizontal line. Vehicle name on left, search omnibar center (width 340px, ⌘K trigger), single dot + status text on right.
  - **Left Sidebar:** 200px width, `--bg` surface, single 1px right border. Active item marked with brightened text and a 2px left hairline marker.
  - **Main Canvas:** Fluid diagnostic grid with 16px padding.
  - **Right Copilot:** 320px width, `--surface` background, single 1px left border.
  - **Footer:** 24px height, technical status bar in 10px monospace.

## Elevation & Depth

- **Tonal Layering Over Shadows:** Structural boundaries are defined by 1px hairline borders (`rgba(255,255,255,0.06)`) and surface shifts (`#0E0E0F` -> `#151517` -> `#1B1B1E`), never drop shadows or colored glows.
- Floating menus use a single subtle shadow (`shadow(radius: 6, y: 3)`).

## Shapes

- Controls and buttons: 6px corner radius (`--radius-control`).
- Metric tiles and panels: 6px or 8px continuous corner radius (`--radius-panel`).
- Exactly one corner radius per component hierarchy.

## Components

- **Metric Tiles:** Flat grid, no icons per tile, no colored outlines. Label small muted (`10px mono`), value large mono (`17px mono`).
- **Tables and Logs:** Row height 28px, zebra striping off, hover state `--surface-raised`, monospace for all numeric and identifier columns.
- **Buttons:** Ghost by default with hairline border. Primary action uses off-white fill (`#F2F2F2`) with dark foreground (`#0E0E0F`).
- **Search Omnibar:** Flat surface with ⌘K badge; expands focus state with 1px highlight hairline.

## Do's and Don'ts

### Do
- Use semantic colors strictly for machine state (e.g. green only for verified active RX or zero faults).
- Align all numeric sensor figures in tabular monospace font.
- Preserve 1px hairline borders for all panel divisions.
- Keep empty states to a single informative line of muted text.

### Don't
- Never use Apple blue or system accent gradients.
- Never add marketing slogans, consumer dealership tips, or simulated mobile signal bars.
- Never place icons next to metric headings in tiles.
- Never stack colored outlines and tinted backgrounds on the same container.
