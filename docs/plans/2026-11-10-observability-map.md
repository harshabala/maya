# Observability Map Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task.

**Goal:** Implement Workstream 1 from `docs/plans/2026-11-10-north-star.md`: Add the Observability Map RPC (`observability.get_map`), signal pack definitions, macOS UI destination, and honesty verification tests answering "What can we see right now?".

**Architecture:**
- Extend knowledge pack `vag-mqb` with signal definitions carrying identifier, name, source (CAN ID or DID), sensor type (direct or inferred), retrieval mode (broadcast vs request), and verification state (`unverified`).
- Add core RPC method `observability.get_map` in `maya-daemon` evaluating loaded capture frames and pack definitions to return signal visibility state, open stage indicator, and live transmit frame count.
- Add contract schema in `contracts/rpc/v1/observability.schema.json` and register `observability.get_map` in `requests.schema.json`.
- Add `ObservabilitySignal` and `ObservabilityMap` in `MayaKit`, expose on `AppModel`, and create `ObservabilityView` in `Maya` shell.
- Unit and integration tests in Rust and Swift, including the required honesty test asserting no signal displays an unread value.

**Tech Stack:** Rust (serde, tokio, maya-daemon, maya-knowledge), Swift 5.10 / SwiftUI (macOS 14+), Swift Testing (`Testing`).

> **Revised 2026-11-16 (agent review).** Where this draft and the North Star rules disagree, the
> rules won. Task 1 as drafted would have added broadcast signals (coolant, oil, battery, RPM,
> speed) and Stage 3 DIDs (clutch slip, mechatronics pressure, battery health) with CAN IDs and
> DIDs, but the repository holds no cited source for any of them, and inventing one is forbidden.
> What was built instead: the pack format gains optional signal fields (`signal`, `retrieval`,
> `source`, `sensor_type`, `decode`, `unit`, `verification`); the three SAE J1979 measurements the
> `generic-obd` pack already defined are annotated as request signals (`unverified`); signals the
> owner needs but no pack defines appear as `not in pack`; no bundled pack carries a decoder, so
> on the bundled fixtures no signal has a value. A fifth state, `defined, not seen in this
> capture`, exists because a broadcast signal with no matching frame can be none of the four
> required states honestly. `frames_sent` replaces "transmitted" in identifiers because
> `no_transmit_path.rs` reserves that word. The `Observability` screen sits under "Understand".
> The result is audited in the core (`verify_honesty`) and the RPC returns an error rather than a
> map that claims a reading it did not make.

---

### Task 1: Signal Definitions in `vag-mqb` Knowledge Pack
**Files:**
- Modify: `knowledge/packs/vag-mqb/v1/definitions.json`
- Modify: `knowledge/packs/vag-mqb/v1/manifest.json` (update `content_sha256`)
- Test: `core/crates/maya-knowledge/src/lib.rs`

**Step 1: Write/Update the pack definitions with signal items**
Add broadcast signals (coolant temp, oil temp, battery voltage, RPM, vehicle speed) and Stage 3 request signals (active DTCs, clutch slip K1/K2, mechatronics pressure, battery health, internal resistance, resting voltage).

**Step 2: Update content SHA-256 in manifest**
Recompute SHA-256 of `definitions.json` and update `manifest.json`.

**Step 3: Run cargo tests to verify pack loading**
Run: `cargo test -p maya-knowledge`
Expected: PASS

**Step 4: Commit**
`git commit -m "feat(knowledge): add broadcast and request signal definitions to vag-mqb pack"`

---

### Task 2: Core RPC `observability.get_map` & Schema Contract
**Files:**
- Modify: `contracts/rpc/v1/requests.schema.json`
- Create: `contracts/rpc/v1/observability.schema.json`
- Modify: `core/crates/maya-daemon/src/rpc.rs`
- Test: `core/crates/maya-daemon/src/rpc.rs`

**Step 1: Add JSON schema for observability response and update requests.schema.json**
Add `"observability.get_map"` to allowed methods enum.

**Step 2: Write failing RPC test in `rpc.rs`**
Write test `test_observability_get_map_reports_signals_and_zero_transmits`.

**Step 3: Implement `observability.get_map` handler in `maya-daemon`**
Inspects loaded frames, compares against knowledge pack signals, calculates update rates and states (`decoded from recording`, `decoded live`, `needs a read request (Stage 3)`, `not in pack`). Returns stage ("Stage 1 (Simulated)") and transmitted frames count (0).

**Step 4: Verify tests pass**
Run: `cargo test -p maya-daemon -- test_observability`
Expected: PASS

**Step 5: Commit**
`git commit -m "feat(core): implement observability.get_map RPC and contract schema"`

---

### Task 3: MayaKit Models & CoreClient Integration
**Files:**
- Create: `apps/macos/Sources/MayaKit/Observability.swift`
- Modify: `apps/macos/Sources/MayaKit/CoreClient.swift`
- Modify: `apps/macos/Sources/MayaKit/AppModel.swift`
- Test: `apps/macos/Tests/MayaKitTests/ObservabilityTests.swift`

**Step 1: Define Observability domain models**
Create `ObservabilitySignal`, `ObservabilitySignalState`, and `ObservabilityMap` structs in `MayaKit`.

**Step 2: Add `core.observabilityMap()` and `AppModel.observabilityMap`**
Wire RPC call through `CoreClient` and cache in `AppModel`.

**Step 3: Write tests for deserialization and honesty assertions**
Test:
1. `ObservabilityMap` decodes correctly from RPC output.
2. Signal states match fixture data.
3. Test fails if a signal without matching captured frames displays `.live` or `.recorded`.

**Step 4: Verify Swift tests pass**
Run: `swift test --package-path apps/macos`
Expected: PASS

**Step 5: Commit**
`git commit -m "feat(kit): add Observability models, CoreClient method, and honesty tests"`

---

### Task 4: Observability UI View & Shell Navigation
**Files:**
- Create: `apps/macos/Sources/Maya/Observability/ObservabilityView.swift`
- Modify: `apps/macos/Sources/MayaKit/ShellModel.swift`
- Modify: `apps/macos/Sources/Maya/Shell/MainCanvas.swift`
- Modify: `apps/macos/Sources/Maya/Shell/SidebarView.swift`
- Modify: `apps/macos/Sources/Maya/Shell/CommandPalette.swift`

**Step 1: Add `SidebarItem.observability`**
Add `.observability = "Observability"` under the "Understand" section in `ShellModel.swift`.
Add palette command for "Observability".

**Step 2: Implement `ObservabilityView`**
Create clean, instrument-cabin style view showing:
- Header with "Observability map", open stage indicator ("Stage 1 · Simulated"), and transmit counter ("0 frames sent").
- Filter pill (`All`, `Available`, `Needs request`).
- Signal rows with status chips, technical identifiers, source frames / DIDs, update rates, sensor types, and `unverified` badges.

**Step 3: Run full verification suite**
Run: `./scripts/verify.sh`
Expected: `verify: OK`

**Step 4: Commit**
`git commit -m "feat(ui): add Observability map screen and navigation"`

---

### Task 5: Documentation & Roadmap Progress Update
**Files:**
- Modify: `CHANGELOG.md`
- Modify: `docs/plans/2026-11-10-north-star.md`

**Step 1: Update CHANGELOG.md with Workstream 1 deliverables**
**Step 2: Update North Star checklist for Workstream 1**
**Step 3: Commit and Push**
`git commit -m "docs: complete Workstream 1 observability map in North Star roadmap"`
