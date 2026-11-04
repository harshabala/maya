# Maya — Experience PRD (v2)

| | |
|---|---|
| Status | Draft for review |
| Date | 2026-11-04 |
| Owner | Harsha |
| Supersedes | `docs/UI_SPEC.md`; the visual parts of `DESIGN.md` (§ "Design direction v2" below lists what changes) |
| Still binding | `docs/Maya_App_Master_Build_Spec.md` §2 principles, §21 permission model, all ADRs, `PRODUCT.md` safety invariants |
| Visual reference | [`docs/design/reference-home-mockup.webp`](design/reference-home-mockup.webp) |

---

## 0. Summary

Maya today is a well-architected core (Rust daemon, JSON-RPC, RX-only tripwires, append-only logs) wearing a UI that is half placeholder and half fiction. Five of eleven sidebar destinations render one line of text. Most numbers on the other six are string literals. The visual language reads as a raw engineering tool.

This PRD sets a new direction:

1. **A beautiful, warm, considered car app** in the spirit of the reference mockup: hero vehicle, greeting, rich cards, insights, quick actions, an always-present Ask bar.
2. **Every value is true or visibly absent.** Beauty is never bought with fabricated data. Each figure carries provenance (live, recorded, learned, reference, unavailable).
3. **A live 3D twin of the car** as the home surface. Subsystems are hotspots; clicking one shows what the sensors there are seeing and deep-links to the full breakdown.
4. **The car is understood as a system:** an ECU, sensor and actuator graph with per-node state (active, inactive, healthy, out of range, failed, unknown).
5. **Personal baselines:** Maya learns what normal looks like for *this* car in each operating regime, so it can catch drift long before the OEM's deliberately wide tolerance bands would raise a fault.
6. **An offline Library** of owner's manuals, technical specifications, wiring and service knowledge for the connected vehicle, searchable and citable by the assistant.
7. **Universal by design, Octavia first.** Vehicle support lives in community-contributed *vehicle packs*; the 2018 Octavia 5E 1.8 TSI DSG is the reference pack.
8. **The car is the assistant.** You ask *Maya*, and the car answers about itself, in its own voice, from its own data (§9).
9. **Your data is always within reach, and always yours.** Encrypted backups go to storage the user already owns (iCloud Drive, Google Drive, Dropbox/OneDrive, a NAS or external disk), with one-click restore on a new Mac (§6.13). There is no Maya cloud.

---

## 1. Audit of the current app (branch `harsha/path-to-10`, commit `669f05b`)

### 1.1 What is real

| Area | Real source |
|---|---|
| Core connection state | `core.hello`, `CoreClient.state` |
| Fixture list, load, raw frames | `replay.list_fixtures`, `replay.load`, `capture.frames` |
| Recorded sessions | `session.list` |
| Live Data table rows (ID, DLC, data, dir) | Frames from the core |
| Safety posture (`write_capable: false`) | `core.hello` |

### 1.2 What is fabricated or hard-coded

| Screen | Fabricated content (file: `apps/macos/Sources/Maya/RootView.swift` unless noted) |
|---|---|
| Header | Vehicle title is a literal; does not come from `vehicle.get_profile` |
| Overview | Subtitle "Zero faults active across ECUs" (no DTC read exists); topology rows all "Normal / 0 DTC"; events log is four invented rows |
| Metric tiles | `AppModel.swift`: battery, coolant, oil temp seeded as literals; replay "extraction" sets 14.2 V if an ID *contains* `1a0`; bus load is `frames × 0.04 + 18` |
| Health | SoH 98 %, 12.65 V resting, 4.2 mΩ, IAT 28 °C, fan 18 %, clutch slip, 54.2 bar, 64 °C: all literals |
| Faults | "0 ACTIVE FAULTS" literal; four example DTCs marked PASSED; freeze frame literal |
| Modules | Part numbers, SW versions, coding strings literal. The core's own `vehicle.get_module_map` returns `authoritative: false` with a note that the live gateway list is not read yet. The UI ignores this |
| Copilot | `sendCopilotQuery` is keyword `if/else` returning invented facts (e.g. "16.3 km/l", "12 monitored IDs, 0 errors") |
| Status bar | "CAN0: vcan0 (100 Hz)" literal regardless of source |
| Features, Changes, Research, Maintenance, Settings | Empty placeholder |

This directly contradicts `PRODUCT.md` principle 4 ("never fabricate signals"). It is also the root cause of the "screens don't have information" feeling: the hard-coded screens can't grow, because there is nothing behind them.

### 1.3 Design and engineering debt

- `RootView.swift` is a 1,384-line monolith. The card chrome (surface, 6 pt radius, hairline) is re-implemented inline ~15 times instead of via `quietPanel()`.
- Sidebar labels disagree with the model enum ("Home" vs `overview`, "Diagnostics" vs `faults`, "Insights" vs `research`).
- `DESIGN.md` says sentence case, no blue. The UI uses ALL-CAPS section labels everywhere and a cyan (`#6BA8C4`) accent for every ID.
- **Zero motion.** No transitions, no value interpolation, no hover states, no loading states.
- Nothing is clickable beyond navigation. No row opens anything, and no value can be inspected.
- The Live Data table shows the last 1,000 raw frames with no timestamp column and no per-ID view, so it is unreadable at real bus rates (~2,000 frames/s on MQB powertrain CAN).
- The omnibar just forwards text to the chat. It is not a command palette.

### 1.4 The critical architectural blocker

Almost everything this PRD asks for (DTCs, module identity, sensor measurements, battery SoH, knock retard, clutch adaptation) **is not broadcast on the bus. It must be requested** via UDS `0x19` ReadDTCInformation and `0x22` ReadDataByIdentifier, or OBD-II modes 01/03/09. A request is a *transmitted frame*.

Today `TRANSMIT_ENABLED = false` and `CanSource` is RX-only. That is correct for Observer mode, but it caps Maya at decoding passive broadcast traffic.

**Requirement:** implement the Master Spec §21 **Diagnostics mode**. It is a separate, compile-time-allow-listed *read-request* path that can emit only:

- OBD-II modes `01`, `03`, `07`, `09`, `0A`
- UDS `0x19` (sub-functions 01, 02, 04, 06), `0x22` (DIDs from a definition pack), `0x3E` tester present, and `0x10 03` only when a pack declares it necessary for reads

It must stay structurally incapable of `0x2E`, `0x2F`, `0x31`, `0x27`, `0x34`–`0x37`, `0x14` and `0x11`. Keep the existing zero-transmit tripwire as the Observer-mode build and add a policy test that enumerates every byte the request builder can emit.

> **Gate:** `SAFETY.md` currently forbids any transmit path, including read requests (`0x10`, `0x3E` are classified "never read-only"). This section is a *proposal*. Nothing here may be implemented until an ADR is written and the owner explicitly accepts it. Agents must not write that ADR or change the safety policy themselves.

Without this, every screen below falls back to its "Observer only" state. **This is P0 core work and gates P1 UI.**

---

## 2. Product vision

> **Maya is the most beautiful way to understand a car you love: a living, honest portrait of every system in it, that notices what the factory was built to ignore.**

### 2.1 Who

1. **Owner-enthusiast (primary):** owns one car, loves it, is technically curious, and wants to know what's going on and catch problems early. That's Harsha with Maya.
2. **DIY mechanic:** diagnoses, clears doubts before a workshop visit, and verifies a repair worked.
3. **Pack contributor:** an engineer who adds support for their own car via a pull request.

### 2.2 Jobs to be done

- "When I open the app, show me at a glance whether my car is well, and where to look if it isn't."
- "When something feels off, help me find evidence for it before it becomes a fault code."
- "When a warning appears, explain it in plain words, show the data, and tell me what to do."
- "When I'm offline in a garage, give me the manual, the spec and the torque figure."
- "When I service the car, record it and show me whether the data changed afterwards."

### 2.3 Principles (replace `PRODUCT.md` § Product Principles)

1. **Safety over everything.** No path from the intelligence layer to a write. Diagnostics mode reads only.
2. **Truth is the luxury.** A missing value shows as absent, with the reason, never invented. Every figure can be traced to its source in one click.
3. **Warm surface, precise depth.** The first layer is calm, human and beautiful. Every layer beneath gets denser and more technical. One click deeper is always available.
4. **Everything is inspectable.** Any number, row, hotspot or sentence from the assistant opens its evidence.
5. **Keyboard and pointer are equals.** Every action is in the ⌘K palette.
6. **Universal core, specific soul.** The engine is car-agnostic; packs give each car its character, from its 3D model to its quirks.

---

## 3. Data truth model (applies to every screen)

Every displayed value is a `Reading`:

```text
Reading {
  value, unit
  provenance: live | recorded | learned | reference | unavailable
  source: { ecu: "01", did: "0x2001" | pid: "0105" | can_id: "0x288", definition: pack@version }
  observed_at, sample_rate
  range: { oem_min, oem_max, personal_low, personal_high, band_confidence }
  state: ok | watch | out_of_range | fault | inactive | unknown
  reason_unavailable?: "Requires Diagnostics mode" | "Not in vehicle pack" | "Engine off" | …
}
```

### 3.1 Visual treatment of provenance (quiet, always present)

| Provenance | Treatment |
|---|---|
| live | Value in primary text. A 4 pt dot that softly pulses on each update (opacity 1→0.5, 600 ms) |
| recorded | Primary text with a "· 3h ago" suffix in faint text |
| learned | Value plus a dashed underline; hover shows the band and its confidence |
| reference | Muted text, plus a book glyph on hover ("From owner's manual p. 214") |
| unavailable | An em dash `—` in faint text. Hover or click explains why and what would enable it |

Clicking any value opens the **Inspector** (§5.4) with the full `Reading`, a mini chart and the source chain.

**Acceptance:** a lint test fails the build if a SwiftUI view renders a numeric literal with a unit outside previews or fixtures.

---

## 4. Universal platform: vehicle packs

### 4.1 Pack contents (`packs/<make>/<model>-<gen>-<engine>/`)

```text
manifest.json          id, display names, platform, years, VIN patterns, engine & gearbox codes, maintainers
topology.json          ECUs (address, name, bus), sensors, actuators, edges (sensor→ECU, ECU↔gateway)
signals/*.json         broadcast CAN decode (DBC-equivalent): id, bit layout, scale, unit
measurements/*.json    UDS DIDs / OBD PIDs per ECU, scale, unit, OEM range, regime hints
dtc/*.json             code → title, description, likely causes, related signals
health/*.json          domains, which readings feed each, finding rules
model/                 maya.usdz (3D model) + hotspots.json (node name → subsystem id)
library/sources.json   URLs + metadata for manuals and specs (not the copyrighted files themselves)
fixtures/*.jsonl       replay captures for CI
```

### 4.2 Resolution

On connect: VIN (mode 09 PID 02), engine code and gateway identity are matched against installed packs. The best match is shown with its confidence ("Škoda Octavia 5E 1.8 TSI · pack 0.4 · exact match"). If nothing matches, Maya falls back to **Generic OBD-II**: mode 01 PIDs, mode 03 DTCs, a generic sedan model, and a prompt to contribute a pack.

### 4.3 Contribution flow

- `CONTRIBUTING-packs.md` defines the schema with a JSON Schema, validated in CI by `maya-knowledge`.
- Every pack ships at least one fixture capture, and CI replays it against the decoder.
- In the app: **Settings → Vehicle packs** lists installed packs, their versions and verification state. A "Contribute support for this car" button exports an anonymised capture plus a pre-filled pack skeleton.
- Packs are data only. They can never add executable code or write recipes. (Write recipes stay governed by ADR-007/008 and are out of scope here.)

---

## 5. Global shell

```text
┌──────────┬──────────────────────────────────────────────────────────┬──────────────┐
│ Sidebar  │  Toolbar: breadcrumb · ⌘K search · connection · avatar     │              │
│ 220 px   ├──────────────────────────────────────────────────────────┤  Inspector / │
│          │                                                          │  Ask Maya    │
│          │                   Main canvas                            │  340 px      │
│ vehicle  │                                                          │  (toggle ⌘⌥I)│
│ card     │           ┌────────── Ask Maya… ────────────┐            │              │
└──────────┴───────────┴──────────────────────────────────┴───────────┴──────────────┘
```

### 5.1 Sidebar

Grouped, with a 6 pt rounded selection pill (as in the mockup). Item order:

| Group | Items |
|---|---|
| (top) | **Home** |
| Understand | **Health**, **Live**, **Trips** |
| Diagnose | **Faults**, **Modules** |
| Care | **Maintenance**, **Library** |
| Intelligence | **Insights** |
| (bottom) | **Settings**; **Developer** (CAN Monitor, Replay Lab, Definition Inspector), shown only in Developer mode |

`Features` and `Changes` are hidden until write recipes exist (Master Spec Phase 6–7). No empty destinations ship.

The bottom of the sidebar has a connection pill ("Connected · OBD-II · Live", or "Replay · mqb-idle", or "Not connected") with a live RX-rate micro-bar, and a vehicle card (thumbnail render from the pack model, name, year and trim). Clicking the vehicle card switches vehicles.

Badges are allowed only for real counts (active faults, new insights).

### 5.2 Toolbar

- Breadcrumb on the left ("Health › Cooling › Coolant temperature").
- **⌘K palette** in the centre, Raycast/Cursor style, with sections for Go to, Signals, Faults, Modules, Library, Actions ("Start recording", "Load fixture…", "Export health report") and "Ask Maya: …" as the final row.
- On the right: connection dot, light/dark toggle, avatar.

### 5.3 Ask bar

Floating, centred, 560 px wide, at the bottom of the main canvas (as in the mockup), with rotating example prompts drawn from *current* data ("Why was coolant slow to warm up this morning?"). Submitting opens the Maya panel in the right column with the answer streaming in.

### 5.4 Right column: Inspector ⇄ Maya

There is one column with two modes, switching automatically:

- **Inspector:** opens when any value, row or hotspot is selected. It shows the Reading, a 60 s/1 h/24 h/30 d chart with the OEM band and personal band, the source chain, related signals, related faults, Library citations, and an "Ask Maya about this" button.
- **Maya:** the conversation (§9). Its context chips show what is selected.

The column collapses to give the canvas full width.

### 5.5 Status bar (24 px)

Contains: source (`CANable 2.0 · slcan · 500 kbps` or `Replay · mqb-idle.jsonl · 1.0×`), RX frames/s, bus load (computed: `Σ frame bits / bitrate`), mode (`Observer` or `Diagnostics · read-only`), pack id, and core version. Every item is real and clickable.

### 5.6 Global states

| State | Behaviour |
|---|---|
| Core offline | Full-canvas calm panel: what happened, a "Start core" button, the `cargo build` hint in Developer mode |
| No adapter | Home still renders the 3D twin in neutral grey with "Connect your adapter" and an illustrated OBD port location *from the pack* |
| Replay | Amber "Replay" capsule in the toolbar; every live value reads "replayed" in the Inspector |
| Engine off / ignition on | Readings that need a running engine show `—` with "Engine off" |
| First run | §6.12 |

---

## 6. Screens

Each screen lists: **purpose**, **sections**, **data and source**, **interactions**, **empty and degraded states**. "Requires D" means the item needs Diagnostics mode (§1.4).

### 6.1 Home (the twin)

**Purpose:** in five seconds, answer "is my car well, and where should I look?"

**Layout:** follows the reference mockup, with the hero image replaced by the live 3D twin.

1. **Greeting band:** "Good evening, Harsha." (no exclamation mark; time-aware). The subline is a *computed* one-sentence state: "All monitored systems within your normal ranges", "Cooling is running warmer than your usual, Watch", or "Not connected · last seen 2 days ago".
2. **Live 3D twin (hero, ~420 px tall):**
   - The model comes from the vehicle pack (`maya.usdz`). It is rendered with RealityKit `RealityView` on macOS 15+, using an image-based lighting environment that matches the theme (dusk studio in dark mode, overcast in light mode).
   - Idle: a slow turntable (0.6°/s), paused the moment the pointer enters. Drag orbits, pinch or scroll zooms, double-click resets.
   - **X-ray toggle (X):** the body goes to 15 % opacity with a fresnel edge; subsystems (engine, gearbox, battery, brakes ×4, cooling loop, exhaust, ECUs) render as simplified meshes tinted by state (neutral, ok = soft green glow, watch = amber, fault = coral pulse).
   - **Hotspots:** small rings anchored to `hotspots.json` nodes. Only non-ok hotspots show by default; hovering the car reveals all of them. Clicking a hotspot opens an anchored **popover card** with the subsystem name, state, three to five key live readings with sparklines, the latest finding, and **"Open in Health ›"**, which deep-links to §6.2 scrolled to that subsystem with the Inspector open.
   - Live cues: wheels rotate at decoded wheel speed in live mode, brake discs glow when brake temperature or pressure is high (if available), the cooling loop flows at a speed proportional to coolant pump or fan duty. These are subtle, and disabled under Reduce Motion.
   - Fallbacks: no pack model gives a generic sedan silhouette; RealityKit unavailable gives a 2D top-down schematic with the same hotspots.
3. **Vital cards row (4):** each card has a label, a value with provenance, a 30-day sparkline with the personal band shaded, and a delta vs the 30-day median.
   - **Vehicle health:** count of systems in ok/watch/fault, *not* a made-up percentage. A single score may only appear once the Health engine (§7) defines it transparently.
   - **Battery:** voltage now, plus SoH when available (J367 BMS; Requires D).
   - **Next service:** from Maintenance plus the cluster service interval DID (Requires D), else from the user's own log.
   - **Last trip:** distance, duration, average fuel consumption *if* fuel rate is decodable for the pack, otherwise average speed.
4. **Insights for you (right column on Home):** top three findings Maya has noticed (§7.4), each with a one-line title, one-line evidence and a sparkline. "View all ›" goes to Insights.
5. **Recent activity:** timeline of real events (connections, scans, faults appearing or clearing, services logged, baselines learned).
6. **Quick actions:** Run scan (Requires D), Start recording, Log service, Open manual, Load replay. Each is a ⌘K action too.

**Removed from the mockup:** "Fuel efficiency up 3 %"-style claims unless computed; a 98 % health score; the "Trips" sparkline when there are no trips. Each is replaced with its honest empty state.

### 6.2 Health (systems and sensors)

**Purpose:** a complete, structured picture of every system, every sensor in it, and whether each is behaving.

**Layout:** two panes.

- **Left: system tree (260 px).** Domains come from the pack: Engine, Fuel & ignition, Air & boost, Cooling, Lubrication, Transmission (DQ200), Electrical & battery, Brakes & ABS, Chassis & steering, Body & comfort, Climate, Safety (SRS), Network. Each row shows a state chip and a count ("Cooling · Watch · 1 of 6"). Expanding a domain lists its sensors and actuators.
- **Right: system detail.**
  - Header: system name, state, one-sentence explanation, last evaluated time.
  - **Schematic:** a 2D node graph of this system from `topology.json`. Sensors are circles, actuators squares, ECUs rounded rects, all coloured by state; clicking a node selects it. For Cooling: ECT sensors G62/G83, map-controlled thermostat N265, electric coolant pump V51, radiator fan V7, all to ECU 01.
  - **Readings table:** name, value (live), unit, OEM range bar, personal band bar (overlaid, see §8.3 "range bar"), state, 24 h sparkline, source (ECU and DID).
  - **Findings:** active and resolved findings for this system with evidence charts.
  - **Inventory:** sensor type (e.g. "piezo knock sensor G61/G66"), active or inactive, last seen, update rate.

**Sensor states:** `active` (updating), `inactive` (expected silent, e.g. engine off), `stale` (expected but not updating, a watch item), `out_of_range` (outside the OEM band), `drifting` (inside OEM but outside the personal band, see §7), `fault` (DTC linked), `unknown` (no data source).

**Octavia reference content (pack v0.x):** knock retard per cylinder (1–4), misfire counters per cylinder, fuel trims STFT/LTFT bank 1, rail pressure actual vs specified, boost actual vs specified, wastegate position, oil temp and oil level (thermal sensor G266), ECT inlet and outlet, thermostat duty, DQ200 clutch K1/K2 adaptation values and engagement points, mechatronic temperature, battery V/SoC/SoH (J367), alternator load, ABS wheel speeds ×4, steering angle, ESC lateral acceleration and yaw. Each is marked Requires D or broadcast as the pack defines.

### 6.3 Live (signals)

**Purpose:** watch any signal now, compare several, record.

- **Signal browser (left):** search, grouped by system, with ★ pinning. Curated **profiles** (Master Spec §26.4): Warm-up, Highway, City, DSG observation, Electrical, Cooling/AC.
- **Chart stack (main):** each pinned signal gets a lane chart sharing one time axis (Swift Charts `LineMark` with `AreaMark` for the bands). The window is 10 s, 60 s, 5 min or the session. A crosshair is synced across lanes, with value readouts at the cursor. Drag-select a range to zoom; ⌥-drag to measure Δt and Δvalue.
- **Lane header:** current, min, max, mean, rate (Hz), source.
- **Correlate (C):** pick two signals to get a scatter plot (e.g. RPM vs boost) with the personal envelope.
- **Record:** start/stop, which creates a Session that appears in Trips. Export CSV, JSON or Parquet.
- Pause freezes the charts but keeps buffering, with a "Live +3.2 s" chip to jump back.
- Degraded: Observer mode shows broadcast-decodable signals only, with a line explaining what Diagnostics mode adds.

### 6.4 Trips

**Purpose:** every drive is a document.

- **List:** date, duration, distance, route-free summary (no GPS by default; privacy), and badges for findings.
- **Trip detail:** a regime timeline strip (cold start → warm-up → idle → city → highway, colour-banded), key metrics (distance, time, avg/max speed, fuel if decodable, time to operating temperature, max coolant, DSG shift count, max knock retard), the charts from Live for the trip, and the findings raised during it.
- **Compare:** pick two trips to get overlaid charts aligned on distance or on regime.

### 6.5 Faults

**Purpose:** what the ECUs say is wrong, explained.

- **Scan bar:** "Scan all modules" (Requires D), with progress per module animating into the module list (§8).
- **Grouping (Master Spec §26.5):** Active, Pending/Intermittent, Historical, Cleared since last scan.
- **Row:** code, module, title from the pack DTC DB, status byte decoded (testFailed, confirmed, warningIndicatorRequested…), occurrence count, first and last seen.
- **Detail (opens in the canvas, with the Inspector showing the freeze frame):**
  - plain-language explanation and likely causes, ranked, with Library citations
  - freeze-frame values with their personal-band context ("coolant 104 °C at capture, your 95th percentile is 98 °C")
  - chronology: a timeline of every scan where this code was seen
  - related live signals with a button to open them in Live
  - "Ask Maya"
- Clearing DTCs is a **write (0x14)** and is out of scope. Show "Clearing codes is not available in read-only Maya" in plain text.
- Empty: "No fault codes in 14 modules · scanned 2 min ago". This is the only place a green "all clear" may appear, and only after a real scan.

### 6.6 Modules

**Purpose:** the actual installed electronic architecture.

- **Topology view (default):** a network diagram. The J533 gateway sits at the centre, with buses (Powertrain, Convenience, Infotainment, Extended, Diagnostic) as lanes and ECUs as nodes, sized by DID/DTC richness. Nodes are coloured by reachability and fault state, and hovering shows identity.
- **List view (L):** address, name, part number, HW/SW version, coding (monospace, with a copy button), dataset, fault count, last seen. Sources: `0x22 F187`, `F189`, `F191`, `0600` (Requires D).
- **Module page tabs:** Overview, Identity, Faults, Measurements, Coding (read-only, decoded bit-by-bit when the pack has labels), History (identity changes across scans), Raw (UDS transcript).
- Until a live read exists, the core's `authoritative: false` module map is shown with an "Expected from profile, not yet confirmed" banner and dashed node outlines. This replaces today's hard-coded rows.

### 6.7 Insights (what Maya has noticed)

**Purpose:** what Maya has *noticed*.

- **Feed of findings (§7.4):** title, severity (info, watch, act), affected system, confidence, an evidence chart, "first noticed", and a status (new, watching, resolved, dismissed with reason).
- **Filters:** by system, by severity, by time.
- **Finding detail:** narrative in Maya's voice, deterministic evidence (statistics), contributing signals, similar past findings, and suggested next steps (always advisory: "check coolant level when cold", "mention to the workshop").
- **Weekly digest:** a generated summary card pinned at the top on Mondays.

### 6.8 Maintenance

**Purpose:** the car's service life, connected to its data.

- **Schedule:** items from the pack's service plan (oil every 15k km or 1 yr, DSG oil on the DQ200 is "lifetime" with an optional interval, spark plugs, brake fluid at 2 yrs, pollen filter…), each with progress bars to due by km and by time. Odometer comes from cluster DID 17 (Requires D) or manual entry.
- **Log:** add a service with date, odometer, items, cost, workshop, notes, and invoice/photo attachments (stored locally by the core).
- **Before/after:** each logged service automatically links scans and trips from ±14 days and shows the delta in related readings (e.g. "after spark plugs: misfire counters cyl 3 −92 %").
- **Reminders:** local notifications.

### 6.9 Library (documentation)

**Purpose:** everything written about this car, offline and searchable.

- **Shelves:** Owner's manual, Technical specifications, Service intervals, Fluids & capacities, Torque specs, Fuses & relays, Wiring/system descriptions, Technical bulletins, Community knowledge (forums, videos with transcripts).
- **Acquisition:** the pack lists source URLs (`library/sources.json`). The user chooses "Download for offline" per source, and the core fetches it into local storage with a content hash. Users can also drop their own PDFs.
  - **Copyright:** the repo and packs store *links and metadata only*, never the copyrighted manuals themselves. Downloaded copies stay on the user's machine for personal offline use.
- **Reader:** PDF/HTML viewer with outline, full-text search (SQLite FTS5 in the core), highlights, and "Ask Maya about this page".
- **Spec sheet view:** a structured table extracted from the sources (engine code CJSA, 132 kW, oil capacity, tyre pressures…), every row citing its page. Mismatches between sources are flagged (Master Spec §18.5).
- **Evidence tiers:** Master Spec §18.4 tiers A–E are shown as a small badge on every community source.
- Maya's answers about specs must cite Library pages and say "not found in your library" otherwise.

### 6.10 Settings

Sections: Vehicle (profile, VIN, odometer offset, nickname), Vehicle packs (§4.3), Connection (adapter, bitrate, auto-connect, mode: Observer or Diagnostics), Assistant (voice: first person on or off, model provider, local vs cloud, what data may leave the device; default is nothing), Units (metric/imperial, km/l vs l/100 km), Appearance (dark, light, auto; reduce motion; twin quality), Storage (sessions size, retention, export all), Backup & sync (§6.13), Privacy, Developer mode, About (versions, safety posture statement).

### 6.11 Developer (hidden by default)

- **CAN Monitor:** the current Live Data table, upgraded. Add a **per-ID view** (one row per arbitration ID: count, rate, period jitter, last payload with **changed bytes flashing** for 400 ms), a byte-heatmap (ID × byte, colour = change frequency), a timestamp column, and decode overlays from the pack.
- **Replay Lab:** fixtures and sessions, a scrubbable timeline, rate 0.25×–8×, loop region.
- **Definition Inspector:** browse pack signals and DIDs, and test a decode against the selected frame.

### 6.12 First run

Five calm screens (Master Spec §29, restyled): Welcome (the lotus mark drawing itself) → Safety promise ("Maya reads. It never writes.") → Choose vehicle / auto-detect pack → Connect adapter, with an illustrated OBD port location from the pack → First scan, with the twin assembling as modules respond → Home. An optional sixth step, "Keep Maya's history safe", offers to restore from an existing backup or set up a backup destination (skippable, never pre-selected).

### 6.13 Backup & sync (Settings › Backup & sync)

**Purpose:** years of trips, baselines, service history and invoices are irreplaceable. They must survive a lost laptop and be reachable from anywhere, without Maya ever running a server or seeing the data.

**Destinations (the user can pick one or more):**

| Destination | Mechanism | Notes |
|---|---|---|
| **iCloud Drive** | The app writes to its iCloud ubiquity container (`NSFileManager.url(forUbiquityContainerIdentifier:)`) | Needs a signed build with the iCloud entitlement. Unsigned dev builds fall back to the plain `~/Library/Mobile Documents/com~apple~CloudDocs/Maya Backups/` folder |
| **Google Drive** | OAuth 2.0 with PKCE via `ASWebAuthenticationSession`, Drive REST v3, resumable uploads | Request **only** the `drive.file` scope (files Maya creates; user-visible "Maya Backups" folder) or `drive.appdata` (hidden app folder). Never full-Drive scope. Refresh token stored in the Keychain |
| **Any synced folder** | Plain folder target | Covers Dropbox, OneDrive, Box, Synology/NAS, SMB shares and external SSDs with zero extra code |
| **Export once** | A single `.mayabackup` file via the save panel | For manual archiving or moving to a new Mac |

**What is backed up** (each category can be toggled, and the size is shown next to it):

- Core database: vehicles, sessions index, readings history, personal baselines, findings, maintenance log, settings. This is a consistent snapshot via the SQLite online backup API, taken by the core and never copied mid-write.
- Raw CAN session logs (append-only, ADR-005). These are the largest; on by default, but the retention window is user-set.
- Maintenance attachments (invoices, photos).
- Assistant conversation history (off by default).
- User-imported vehicle packs.
- Library downloads (off by default: large, and they can be re-fetched from `sources.json`. These are personal copies only and are never shared).
- **Never included:** OAuth tokens, Keychain items, adapter serials beyond what is in session metadata.

**Security and privacy (amends Master Spec §54 "no cloud upload"):** cloud backup is **opt-in and off by default**.

- Every bundle is **end-to-end encrypted on the Mac before upload** (XChaCha20-Poly1305 per chunk; key derived with Argon2id from a backup passphrase).
- The key is kept in the macOS Keychain (optionally iCloud Keychain-synced, so another Mac of the same user restores without retyping).
- The cloud provider only ever sees opaque chunk files plus an encrypted manifest.
- A recovery key is shown once at setup (printable, like FileVault's). Losing both the passphrase and the recovery key means losing the backup, and the UI says so plainly.
- The VIN and any location data are inside the encryption, never in file names or metadata.

**Format: incremental, verifiable**

- Content-addressed chunks (≈4 MB, BLAKE3-hashed), deduplicated. A daily backup after a short drive uploads megabytes, not the whole history.
- `manifest.json` (encrypted) lists snapshots, chunk hashes, app and core versions, and schema version.
- The raw-log hash chain (`log.verify`) is re-checked on restore, so a tampered or corrupted backup is detected, not silently loaded.
- Snapshot retention: hourly for 24 h, daily for 30 days, monthly forever (configurable), pruned server-side by deleting unreferenced chunks.

**Schedule and triggers:** automatically after each recorded drive or scan ends, daily otherwise, and only on power or above 30 % battery. Uploads are paused on metered or Low Data networks. Never during an active capture.

**Restore**

- Settings › Backup & sync › Restore, or first run on a new Mac. The user picks a destination and snapshot, and enters the passphrase (or it comes from iCloud Keychain).
- A preview shows what will be restored (vehicles, date range, sizes) before anything is replaced.
- Restore goes into a fresh data directory, the core is verified on it, and then the switch is atomic. The previous local data is kept as a dated folder until the user removes it.
- Partial restore: a single vehicle, or maintenance records only.

**"Within reach" from other devices:** alongside the encrypted backup, the user may opt to also write a **readable summary** to the same destination. That's a monthly PDF health report and `maintenance.csv` with invoices, unencrypted by explicit choice, so service history can be opened on a phone at the workshop without Maya installed. It's clearly labelled as *not* end-to-end encrypted.

**UI:**

- A status row in Settings: destination icons, "Last backup 12 min ago · 2.4 GB · verified", and a "Back up now" button.
- A quiet cloud glyph in the status bar shows syncing (gentle progress ring) or an error (amber, clickable).
- Never a modal interruption. A failure becomes an Insights-style card after 3 consecutive misses ("Backups to Google Drive have failed since Tuesday · Reconnect").

**Architecture constraint:** the Rust core deliberately has **no HTTP stack** (enforced by the `cargo_lock_has_no_http_stack` test). Keep it that way.

- The **core** produces encrypted chunks into a local staging directory and restores from one (`backup.*` RPC).
- The **Swift app** owns all network I/O (URLSession for Drive, the file system for iCloud and folders).
- The vehicle-facing process never talks to the internet, and the uploader never sees plaintext.

---

## 7. Intelligence: system understanding and personal baselines

### 7.1 Why

OEM limits are set wide so that a fleet of millions never raises false alarms. A coolant sensor may be "in range" from −40 to 130 °C. Knock control tolerates large retard before it logs anything, and the ECU adapts silently. So a single car can drift for months inside the OEM band. Maya's opportunity is to learn the narrow band that is normal *for this car, in this operating condition*, and notice when it leaves it.

### 7.2 How (deterministic core, AI on top)

Statistics run in the Rust core (`maya-knowledge` or a new `maya-insight` crate). They are deterministic, testable on fixtures, and require no LLM.

1. **Regime segmentation:** each sample is tagged with an operating regime from pack-defined rules (cold start, warm-up, warm idle, cruise, high load, decel/overrun) using coolant temperature, RPM, load and speed.
2. **Personal bands:** per signal and regime, keep robust rolling statistics (median, MAD, p5/p95 via t-digest). A band is `learning` until it has ≥ N samples across ≥ M trips (pack-tunable defaults: 5 trips, 30 min in the regime), then `learned`, with a confidence.
3. **Expected-value models:** for coupled signals, a small regression gives the expected value and the anomaly is the residual. Examples: coolant temperature vs (load, ambient, fan duty, speed); boost vs (RPM, throttle, IAT); battery voltage vs (alternator load, RPM).
4. **Drift detection:** CUSUM/EWMA on daily per-regime medians and on residuals. This catches slow trends such as rising LTFT, creeping DSG clutch engagement point, or longer warm-up times.
5. **Event grouping:** anomalies across related signals within a window are clustered into one *finding*. For example, IAT high plus knock retard on all cylinders plus a boost shortfall become "Heat soak on a hot day", not three alarms.

**The LLM's role (Ask Maya):** naming, explaining and prioritising findings; relating them to Library knowledge and history; answering questions. The assistant **never** computes thresholds and never decides state on its own. Every claim it makes must reference finding IDs or Readings.

### 7.3 Guardrails

- Personal bands only ever *add* "watch"/"drifting" signals. They never suppress OEM faults.
- A finding needs ≥ 2 independent occurrences or a CUSUM trigger before it is shown as "watch". A single spike is noted in the trip, not alerted.
- A false-alarm budget per week is enforced; the user's dismissals with reason ("I was towing") are fed back as regime context.
- Everything is explainable: the finding detail shows the exact rule, the band and the data window.

### 7.4 Finding object

`{ id, system, title, severity, confidence, first_seen, last_seen, status, evidence: [Reading windows], rule, narrative (assistant), citations }`

---

## 8. Visualization catalogue

Researched against what SwiftUI, Swift Charts (macOS 14/15) and RealityKit support natively. A ✓ means native support; "custom" means building on `Canvas`.

| Visualization | Used in | Tech |
|---|---|---|
| Sparkline with personal band | cards, tables, insights | Swift Charts `LineMark` + `AreaMark`, axes hidden ✓ |
| Lane time-series with bands, synced crosshair | Live, Trips, Finding | Swift Charts, `chartXSelection`, `chartScrollableAxes` ✓ |
| **Range bar** (OEM band, personal band, current marker) | Health tables, Inspector | custom `Canvas` (tiny, very important) |
| State timeline (on/off/regime strips) | Trips, Health | Swift Charts `RectangleMark` ✓ |
| Per-cylinder bars (knock, misfire) | Health › Ignition | `BarMark` ✓ |
| Heatmap (RPM × load operating map; ID × byte) | Health, CAN Monitor | `RectangleMark` grid ✓ |
| Scatter with envelope (correlate) | Live | `PointMark` + `AreaMark` ✓ |
| Histogram / distribution vs band | Inspector | `BarMark` binned ✓ |
| Drift chart (daily median + CUSUM) | Insights | `LineMark` + `RuleMark` ✓ |
| System schematic graph | Health | custom `Canvas` with pack-provided layout coordinates |
| Network topology | Modules | custom `Canvas`; layered layout from `topology.json` |
| 3D twin with x-ray and hotspots | Home | RealityKit `RealityView` (macOS 15) with `ModelEntity` and attachments for popovers ✓. (SceneKit is soft-deprecated; avoid it.) |
| Progress-to-due bars | Maintenance | `Gauge(.linearCapacity)` restyled ✓ |
| Radial gauge | **Not used.** Dashboard-skeuomorph clutter; numbers plus range bars read better | — |

Performance targets: live charts at 30 fps with 8 lanes × 60 s at 50 Hz (24k points). Decimate in the core (LTTB) before sending over RPC. The twin holds 60 fps at a 1280 × 820 window on Apple silicon, with an auto-quality step-down.

---

## 9. The assistant: Ask Maya

### 9.1 Identity: the car speaks for itself

There is no separate "copilot" character. **The assistant is Maya, the car.** You don't consult a tool about your car; you ask the car how it is. The name already carries the story: Maya, the beautiful thing that seduced its owner, now explains itself honestly. That honesty is the point. The car that won you over on build quality never flatters you about its own health.

- **Entry points:** "Ask Maya" (Ask bar, ⌘K last row, Inspector button), "Maya noticed…" (Insights), and the Home greeting subline, which is Maya's own one-line status.
- **Voice:** first person in conversation only ("I ran about 4 °C warmer than usual on this morning's drive. Here's the coolant trace."). Everywhere else (tables, charts, chips, states) stays neutral and third person, so data never reads as a personality.
- **Personality bounds:** calm, precise, quietly proud of its engineering, dryly self-aware at most. It never jokes about a fault, never minimises a safety issue, and never claims a feeling or a sensation it can't measure ("I can't measure tyre pressure directly; TPMS is indirect on this car").
- **Universal:** the assistant takes the *vehicle's nickname* from Settings. Your car answers as Maya; someone else's might answer as "Bluebird". The app and brand stay Maya, and the lotus stays the mark. If no nickname is set, it is "your Octavia" (make/model from the pack).
- **Visual identity:** a small golden lotus glyph that *breathes* (opacity 0.7↔1, 2.4 s) while Maya is thinking and settles when the answer is complete. Never a gradient blob or a chat bubble avatar.

### 9.2 Behaviour

- Runs on structured context only: Readings, findings, DTCs, Library chunks, and Maintenance entries. It has **no raw bus access** (ADR-006) and no tools that can transmit.
- Every answer streams, and ends with **evidence chips** (`Coolant temp · 30 d`, `P0299 · 3 scans`, `Owner's manual p. 214`). Clicking a chip opens the Inspector or Library.
- Context chips at the top of the composer show the current selection (system, signal, fault, trip). Removing a chip removes it from the context.
- Speaking as the car raises the bar for grounding: a first-person sentence is a claim *by the vehicle*. Every "I" statement must map to a Reading or finding, or it is not said.
- If data is missing it says so and names what would enable it ("Connect in Diagnostics mode to read battery SoH").
- Suggested prompts are generated from current state.
- Providers: local first (Settings choice). Cloud is opt-in, with a preview of exactly what would be sent.

---

## 10. Design direction v2

The goal: **the warmth of the reference mockup, with the precision of Linear and the restraint of Claude.** It should feel like a premium object, not a terminal.

### 10.1 What changes from `DESIGN.md`

| Topic | v1 (current) | v2 |
|---|---|---|
| Mood | "Raw tool", hairlines only | Layered, atmospheric, warm; photographic hero, soft depth |
| Labels | ALL-CAPS mono everywhere | Sentence case in Inter/SF. Mono is reserved for values, IDs and codes |
| Icons | Forbidden in tiles | Allowed: SF Symbols, 1.5 pt, one per card title, muted |
| Accent | Off-white only; cyan for IDs | **Lotus gold** `#D4AF37` as the single brand accent (selection pill edge, focus ring, Ask Maya glyph, key CTAs). Cyan removed. Status colours stay semantic only |
| Radius | 6/8 | Controls 8, cards 14, hero/sheets 20 (continuous) |
| Depth | No shadows | Cards: surface plus a 1 px top inner highlight (`white 6 %`) plus a soft ambient shadow (`black 35 %, r 24, y 8`). Hero: vignette and IBL reflections |
| Background | Flat `#0E0E0F` | `#0C0C0D` with a very subtle radial warm glow behind the hero (gold at 4 %) and 2 % film grain |
| Light mode | None | First-class; parchment `#F6F4EF` surfaces, ink `#16161A` |
| Density | Uniform | Progressive: Home is airy, Health is medium, Developer is dense |

### 10.2 Type scale

Display 34/40 semibold (greeting), Title 20/26 semibold, Headline 15/20 semibold, Body 13/18, Caption 11/14, Mono value 13–28 tabular. Large numerals use `.monospacedDigit()` on SF Pro Rounded or Inter Display, not a terminal font, so hero numbers feel crafted.

### 10.3 Component inventory (build as a `MayaUI` module, delete the inline copies)

`Card`, `SectionHeader`, `ValueView(Reading)` (provenance-aware), `Sparkline`, `RangeBar`, `StateChip`, `KVRow`, `DataTable`, `TimelineRow`, `HotspotPopover`, `InspectorPanel`, `CommandPalette`, `AskBar`, `EmptyState(reason:action:)`, `SkeletonBlock`, `SegmentedPill`.

### 10.4 Joy, carefully placed

- The lotus mark *draws itself* (stroke trim 0→1, 900 ms) on launch and on first connect.
- The greeting changes with the time of day, and with the car's state ("Maya is warming up" when ECT < 60 °C).
- Milestones are noted quietly in Recent activity: "10,000 km together", "Baseline learned for Cooling".
- The twin's headlights turn on when ignition-on is decoded, and the brake lights when the brake switch is.
- A satisfying "scan sweep": a gold light ribbon passes over the twin as each module responds.
- Sound is off by default. One optional soft chime when a scan completes.
- Never: confetti, exclamation marks, gamification scores.

---

## 11. Motion specification

All timings are springs unless noted. Everything respects **Reduce Motion** (cross-fade at 150 ms instead).

| Interaction | Motion |
|---|---|
| Screen change | Content cross-fades with an 8 pt upward drift. `spring(response 0.35, damping 0.9)` |
| Sidebar selection pill | `matchedGeometryEffect` slide between rows, `spring(0.3, 0.85)` |
| Card appear (first load) | Staggered 30 ms, opacity plus 6 pt rise, max 6 items staggered |
| Numeric value update | `contentTransition(.numericText())` with `.animation(.snappy)`; no flicker at high rates (throttle display to 10 Hz) |
| Live dot | Pulse on update, 600 ms ease-out |
| Sparkline new point | The line extends; the old segment does not redraw |
| Hover on card/row | Surface lightens 3 %, 120 ms ease-out; cursor becomes a pointer for inspectable values |
| Inspector open | Slide from the trailing edge, 280 ms spring; the canvas reflows rather than being covered |
| ⌘K palette | Scale 0.98→1 plus fade, 180 ms; results reorder with `.animation(.snappy)` |
| Hotspot popover | Anchored grow from the hotspot point, 220 ms |
| 3D camera to subsystem | 700 ms ease-in-out orbit and dolly to the hotspot's preset camera |
| Skeleton loading | Shimmer 1.2 s linear, low contrast (4 %) |
| State change ok→watch | Chip colour cross-fades with one gentle 1.0→1.06→1.0 scale. Faults pulse twice, then hold |
| Assistant streaming | Token fade-in; evidence chips pop in after completion, staggered 40 ms |

There is no motion on the safety or write-adjacent surfaces beyond fades (Master Spec §27).

---

## 12. Copy guidelines

- Calm and human. "Cooling is running warmer than usual" beats "COOLANT TEMP ANOMALY".
- Always pair a status colour with words.
- Numbers come with units and context ("98 °C · your usual 92–95").
- No exclamation marks, no "AI-powered", no "hack/unlock".
- Technical detail one level down: plain sentence first, then code or DID in mono.

---

## 13. Engineering requirements

### 13.1 New or extended core RPC

| Method | Purpose | Phase |
|---|---|---|
| `mode.get` / `mode.set` (observer, diagnostics) | Read-request path (§1.4) | P0 |
| `vehicle.identify` | VIN, gateway identity, pack match | P1 |
| `signal.list`, `signal.subscribe`, `signal.history(range, decimate)` | Decoded broadcast and polled measurements as `Reading`s | P1 |
| `dtc.scan`, `dtc.list`, `dtc.get` | Fault memory with status bytes and freeze frames | P1 |
| `module.scan`, `module.get` | Live identity, coding read | P1 |
| `health.systems`, `health.system(id)` | Domain states, sensor inventory | P2 |
| `insight.list`, `insight.get`, `insight.dismiss` | Findings (§7) | P2 |
| `trip.list`, `trip.get`, `trip.compare` | Sessions segmented into trips | P2 |
| `maintenance.*` | CRUD and attachments | P2 |
| `library.sources`, `library.fetch`, `library.search`, `library.get` | Offline documentation with FTS5 | P2 |
| `assistant.ask` (streamed) | Ask Maya: assistant with structured context | P3 |
| `events.subscribe` | Push stream (state changes, findings, scan progress) instead of polling | P1 |
| `backup.plan`, `backup.create(staging_dir)`, `backup.verify`, `backup.list_snapshots`, `backup.restore(staging_dir, snapshot, scope)` | Encrypted, chunked snapshots to and from a local staging dir; the app handles upload and download (§6.13) | P2 |

### 13.2 App architecture

- Split `RootView.swift` into feature folders (`Home/`, `Health/`, `Live/`…) and a `MayaUI` design-system target.
- Feature view models observe `AppModel` slices, and every displayed value is a `Reading`.
- Use SwiftUI previews with fixture-backed `Reading`s for every screen in every state (live, replay, unavailable, loading, error).

### 13.3 Quality gates

- No numeric-literal-with-unit in views (lint).
- Snapshot tests per screen and state, in light and dark.
- VoiceOver labels for every value, read as "Coolant temperature 96 degrees, your usual range, live".
- Performance budgets per §8.

---

## 14. Phasing

| Phase | Ships | Gate |
|---|---|---|
| **P0 Honesty and shell** | Remove all fabricated values; `Reading` + provenance; new shell (sidebar, toolbar, ⌘K, Inspector, Ask bar, status bar); design system v2 and motion; Home with a static twin (pack model, hotspots, neutral state); Developer CAN Monitor per-ID view; Diagnostics mode in the core | Zero literals; policy test on the request builder |
| **P1 Read the car** | `vehicle.identify`, DTC scan, module scan, broadcast decode for the Octavia pack, Live lanes, Faults, Modules topology, live twin states | Real car capture plus fixtures in CI |
| **P2 Understand the car** | Health systems and schematics, regimes and personal bands, Insights, Trips, Maintenance, Library, **Backup & sync** (folder + iCloud first, Google Drive next) | Band stability tests on recorded drives; restore-to-fresh-Mac drill passes with hash-chain verification |
| **P3 Ask Maya and joy** | Assistant with evidence chips, weekly digest, twin live cues, first-run polish, light mode | Answer-grounding eval set (every claim cites) |
| **P4 Universal** | Pack schema 1.0, contribution kit, Generic OBD-II pack, second community pack | An external contributor merges a pack |

---

## 15. Non-goals (this PRD)

Writes of any kind (coding, adaptations, clearing DTCs); feature recipes; a Maya-hosted cloud or Maya accounts (backups go only to user-owned storage, §6.13); live multi-Mac sync of an open database (backup/restore only); mobile apps; GPS route maps; remote/telematics.

---

## 16. Open questions

1. **Assistant voice:** should Maya answer in first person ("I ran warm today") or third person ("Maya ran warm today")? Recommendation: first person in conversation only (§9.1).
2. **3D model source for the Octavia:** commission a stylised model, license one (e.g. a Sketchfab commercial licence), or start with a stylised low-poly "x-ray" model that avoids photoreal licensing entirely? The recommendation is stylised: it ages better and sidesteps brand-likeness issues.
3. **Diagnostics mode UX:** is it a per-session toggle or a default after first-run consent? (Recommendation: consent once, with an always-visible mode chip.)
4. **Assistant provider:** a local model (MLX) by default, or Claude via API with explicit opt-in per question?
5. **Brand naming in the UI:** can "Škoda"/"Octavia" appear as text? (Yes, as factual identification. No logos.)
6. **Backup readable summary:** is it acceptable to offer an *unencrypted* PDF/CSV summary in the user's Drive for phone access, or should it stay encrypted-only and wait for a future iOS companion? (Recommendation: offer it, off by default, clearly labelled.)
7. **Apple Developer account:** iCloud container sync needs a signed, entitled build. Until then, is the plain iCloud Drive folder fallback acceptable?
8. Should `PRODUCT.md` and `DESIGN.md` be rewritten now from §2.3 and §10 so agents stop enforcing the v1 rules?
