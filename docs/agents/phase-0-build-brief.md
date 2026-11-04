# Phase 0 build brief: honesty pass, shell and design system

**For:** the implementing agent (Grok, Gemini, Claude or a human)
**Source of truth:** [`docs/PRD-maya-experience.md`](../PRD-maya-experience.md). If this brief and the PRD disagree, this brief wins for Phase 0 scope, and `SAFETY.md` wins over both.
**Base branch:** `develop`. Work on `feat/p0-<task>` branches, **one PR per task below**, in order.

---

## 1. Read these first, in this order

1. `AGENTS.md`
2. `SAFETY.md`
3. `docs/PRD-maya-experience.md`: §0–3, §5, §6.1, §6.10–6.11, §10, §11, §12, §13.2–13.3
4. `docs/design/reference-home-mockup.webp`: the target *feel*. Not a spec: every number in it is illustrative.
5. Current code: `apps/macos/Sources/Maya/*.swift`, `apps/macos/Sources/MayaKit/*.swift`

## 2. Hard rules (a PR that breaks any of these is rejected, however good it looks)

1. **No transmit path. None.** Do not touch `core/crates/maya-policy`, the `no_transmit_path.rs` allowlists, the RPC forbidden list, or the `transmit` feature. PRD §1.4 ("Diagnostics mode") is **out of scope**. It needs an ADR and an explicit owner decision first, which you must not write or make.
2. **No fabricated data.** Never put a measured-looking value in a view or model as a literal (`"14.1 V"`, `"98%"`, `"0 DTC"`, part numbers, coding strings, fake events, fake assistant answers). If no real source exists, render the value as **unavailable** (§4 below). Preview and test fixtures may contain sample values only under `#if DEBUG` preview providers or `Tests/`.
3. **Never weaken a test to make it pass.** Never delete or skip tests. Never edit `scripts/verify.sh` except to add checks.
4. **Never run anything against a real adapter or vehicle.** Use replay fixtures only (`fixtures/simulated/*.jsonl`).
5. **Copy:** sentence case, no exclamation marks, no "AI-powered", no "hack/unlock". The assistant is "Maya" ("Ask Maya"), never "Copilot".
6. **Scope:** do only the current task. No drive-by refactors in other areas.

## 3. What "done" means for every task

Each PR must include, in its description:

- [ ] `./scripts/verify.sh` output tail showing `verify: OK`. If Swift is unavailable on your runner, say so explicitly; do not claim it passed.
- [ ] Screenshots of every screen touched, in **dark mode** with the `mqb-idle` replay loaded **and** with the core disconnected.
- [ ] Output of `scripts/check_no_literals.sh` (created in Task 1) showing zero findings.
- [ ] A short "what is real / what shows unavailable" table for each screen touched.
- [ ] A list of anything you could not do, and why. Unfinished is fine; claiming finished when it isn't is not.

---

## 4. Tasks

### Task 1: `Reading` model and the no-literals guard

**Goal:** a single, provenance-carrying value type, plus a check that stops fabricated values from coming back.

- In `MayaKit`, add `Reading`:
  - `value: Double?`, `text: String?` (for non-numeric values), `unit: String?`
  - `provenance: Provenance` (`.live`, `.recorded`, `.learned`, `.reference`, `.unavailable`)
  - `source: ReadingSource?` (ecu, canId, did/pid, definition)
  - `observedAt: Date?`
  - `state: ReadingState` (`.ok`, `.watch`, `.outOfRange`, `.fault`, `.inactive`, `.unknown`)
  - `unavailableReason: String?`
  - Static helper `Reading.unavailable(_ reason:)`.
- Add unit tests in `Tests/MayaKitTests/ReadingTests.swift` for formatting and for the unavailable state.
- Add `scripts/check_no_literals.sh`. It greps `apps/macos/Sources/` (excluding `#if DEBUG` preview blocks) for quoted strings that match a number followed by a unit (`V`, `°C`, `%`, `bar`, `RPM`, `km`, `Hz`, `mΩ`, `kbps`) and fails if any are found. Call it from `scripts/verify.sh` (adding a check is allowed).
- **Done when:** the script runs, and lists the current fabricated values as findings. That is expected: Task 2 fixes them.

### Task 2: honesty pass on existing screens

**Goal:** every fabricated value is replaced by a real source or by `Reading.unavailable`.

- `AppModel.swift`:
  - Remove the literal telemetry strings (`batteryVoltage`, `coolantTemp`, `oilTemp`, `rxRate`, `busLoad`, `activeDtcs`) and expose `Reading`s instead.
  - Delete the `id.contains("1a0")`-style "extraction" in `applyReplay`.
  - **RX rate** may be computed honestly: the frame count over the timestamp span of the loaded frames.
  - **Bus load** may be computed honestly: Σ (frame bits) over the span divided by the bitrate. Use 500 kbps from the session config, or show unavailable if it isn't known. Unit-test both computations.
  - Battery, coolant, oil temperature and DTC count become `Reading.unavailable("Not decoded yet: needs a vehicle signal pack")`.
- Delete `sendCopilotQuery`'s canned answers. Until a real assistant exists, a question gets one honest reply: "I can't answer questions yet. Assistant support arrives in a later phase."
- `RootView.swift`:
  - Remove the hard-coded topology states, events log, DTC rows, freeze frame, module part numbers and coding strings, and the Health subsystem values.
  - Modules: render the core's `vehicle.get_module_map` (add a `CoreClient` method) with an "Expected from profile, not yet confirmed" banner when `authoritative == false`.
  - The status bar shows the real source (fixture name or "Not connected"), plus the computed RX rate and bus load.
- **Done when:** `check_no_literals.sh` reports zero findings, `verify.sh` passes, and the screenshots show `—` with a reason wherever no data exists.

### Task 3: `MayaUI` design system (PRD §10)

**Goal:** one component library, with the visual language from PRD §10.

- New SwiftPM target `MayaUI` (depends on `MayaKit`). `Maya` depends on it.
- Tokens: colours for dark and light, lotus gold `#D4AF37` as the only accent, status colours semantic only, **remove the cyan**. Radii 8/14/20 continuous. The type scale from §10.2.
- Components: `Card`, `SectionHeader`, `ValueView(Reading)` (renders provenance per PRD §3.1), `RangeBar`, `Sparkline` (Swift Charts), `StateChip`, `KVRow`, `EmptyState(reason:action:)`, `SkeletonBlock`, `SegmentedPill`.
- Every component gets a `#Preview` in every relevant state (live, unavailable, loading; dark and light).
- Replace all ~15 inline card re-implementations in `RootView.swift` with `Card`. Delete the legacy aliases in `Theme.swift` (`skodaGreen`, `canvasAsphalt`…).
- **Done when:** no view outside `MayaUI` sets its own background/clip/overlay card chrome, and the previews render.

### Task 4: app shell (PRD §5)

**Goal:** the new frame of the app.

- Split `RootView.swift` into feature folders: `Shell/`, `Home/`, `Health/`, `Live/`, `Faults/`, `Modules/`, `Developer/`, `Settings/`.
- **Sidebar** (§5.1): groups and order as specified. Use a matched-geometry selection pill. Only show destinations that exist. **Hide** Features, Changes and Research. Show Trips, Insights, Maintenance and Library *only if* you implement their honest empty states (an `EmptyState` with what will appear there and what's needed). Fix the label/enum mismatches.
- Put the connection pill and vehicle card at the bottom of the sidebar. The vehicle name comes from `vehicle.get_profile` (add a `CoreClient` method), not a literal.
- **Toolbar:** breadcrumb, ⌘K trigger, connection dot.
- **⌘K command palette:** go-to destinations, "Load fixture…", "Pause stream", and "Ask Maya: <query>" as the last row. Keyboard navigable.
- **Right column:** an Inspector that opens when any `ValueView` is clicked, showing the full `Reading` and its source chain. "Ask Maya" is the other mode of the same column. Toggle with ⌘⌥I.
- **Ask bar:** floating at the bottom of the main canvas (§5.3).
- **Global states** (§5.6): core offline, replay (amber capsule) and not connected, each a designed state.
- **Done when:** every destination is reachable by mouse and by ⌘K, the Inspector opens from any value, and the screenshots cover all global states.

### Task 5: Home, Phase 0 version (PRD §6.1 without the 3D twin)

- Greeting band: time-aware ("Good evening, Harsha." with the name from Settings; no exclamation mark) and a *computed* state sentence. In Phase 0 this is honest: "Observing in replay · 13 frames from mqb-idle" or "Not connected".
- Hero: until the 3D twin exists (Phase 1, needs a macOS 15 decision and a model asset), show the vehicle name, the pack/profile and the connection state in a large, calm hero card with the lotus mark. **No stock car photos.**
- Vital cards (4): each is a `ValueView` that is honestly unavailable where no source exists, plus RX rate and bus load which are real.
- Recent activity: real events only (core connected, fixture loaded, session recorded), from `AppModel`.
- Quick actions: Load replay, Start recording (disabled with an explanation if not supported), and Open developer monitor.
- **Done when:** Home looks finished and warm *while showing unavailable for most values*. This is the hardest part of the task, and the point of it.

### Task 6: motion (PRD §11)

- Implement every row of PRD §11 that applies to the screens that now exist: screen change, sidebar pill, card stagger, `contentTransition(.numericText())` with value updates throttled to 10 Hz, the live dot pulse, hover states, the Inspector slide, the palette, skeletons, and the lotus draw-on at launch.
- Respect `accessibilityReduceMotion` everywhere (cross-fade only).
- **Done when:** a screen recording (≤ 30 s) of navigating every screen is attached to the PR, plus one with Reduce Motion on.

### Task 7: Developer › CAN Monitor upgrade (PRD §6.11)

- Add a timestamp column, a per-ID aggregate view (count, rate, period jitter, last payload) with changed bytes flashing for 400 ms, and a byte-change heatmap (Swift Charts `RectangleMark`).
- Move Replay Lab under Developer, shown when Developer mode is on (a Settings toggle).
- **Done when:** the per-ID view is correct on both fixtures, with unit tests for the aggregation in `MayaKit`.

---

## 5. Out of scope for Phase 0 (do not start these)

- **PRD §1.4 Diagnostics mode, and anything else that transmits.**
- The 3D twin (needs a decision on the macOS 15 minimum and a model asset).
- Vehicle pack schema, signal decoding, DTC reads, personal baselines, Insights logic.
- A real assistant / LLM integration.
- Backup & sync, Library downloads, Maintenance persistence.
- Light-mode polish beyond the token definitions.

## 6. How to hand back

Open each PR against `develop` with the checklist from §3 filled in. Do not merge your own PRs. In the description, include a section headed **"Claims I am not sure about"**. If it's empty, say why.

Lessons from the previous pass that this brief guards against: hard-coded values presented as "live binding", a static table presented as an "interactive DTC memory table", and a summary claiming completeness while five screens were placeholders. Reviewers will check each claim against the code.
