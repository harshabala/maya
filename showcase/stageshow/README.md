# Maya Stageshow Product Showcase

This directory contains the **Stageshow** interactive product showcase for the Maya Diagnostic Cockpit, built using `@benjitaylor/stageshow`.

## Contents
- `maya-cockpit/index.tsx`: Interactive React component rendering the 3-column diagnostic cockpit with cursor walkthrough choreography (`Act` API).
- `maya-cockpit/maya.css`: Authentic styling matching the Maya design system (`#0E0E0F` canvas, 1px hairlines, monospace telemetry, zero blue).

## Running with Stageshow
The `stageshow` skill is installed globally at `~/.agents/skills/stageshow`.

To launch the live interactive preview playground:
```bash
cd ~/.agents/skills/stageshow
npm run dev
```
Open `http://localhost:5173/?capture=maya-cockpit` in any browser to watch the animated cursor interact with Live Data stream controls and Copilot diagnostic query flows.
