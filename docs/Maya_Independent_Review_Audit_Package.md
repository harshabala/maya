# MAYA — Independent Review & Audit Package
## Review-only instructions for Gemini / Claude / Grok / other independent reviewers

**Document version:** 1.0  
**Date:** 14 September 2026  
**Primary source of truth:** `Maya_App_Master_Build_Spec.md`  
**Review target:** Current Maya repository + latest Grok implementation/output  
**Repository:** `/Users/harshabalakrishnan/Documents/Projects/maya`  
**Expected branch:** `develop`  
**Target vehicle:** Maya — 2018 Škoda Octavia L&K 1.8 TSI DSG, Octavia III / 5E, MQB  
**Primary host:** Apple Silicon Mac, currently M1 MacBook Pro  
**Primary interface:** MKS CANable V2.0 over USB-C using stock SLCAN for the first hardware slice  
**Review mode:** STRICTLY READ-ONLY — identify issues, do not patch them

---

# 0. Reviewer Mission

You are an independent principal-level reviewer auditing a safety-conscious automotive diagnostics application before the owner accepts further implementation work.

Your job is to determine whether the current repository and the latest Grok output faithfully implement the Maya master build specification, whether the architecture can support the intended future product, and whether any hidden technical debt would make later CAN/UDS work, offline operation, multi-vehicle support, or tightly controlled coding unsafe or expensive.

You are **not** being asked to continue implementation.

You must:

1. inspect the repository;
2. inspect the latest Grok output/change set;
3. run non-mutating checks and tests where possible;
4. verify important external technical assumptions against current authoritative sources when internet access is available;
5. identify implementation defects, architectural defects, missing tests, unsupported claims, licensing problems, security boundary violations, offline-readiness problems and scaling limitations;
6. distinguish current Phase 0 requirements from future requirements;
7. produce a final review report only;
8. make **zero source-code changes**.

Your final output will be reviewed by additional independent models before patches are authorized.

---

# 1. Authority and Precedence

Use this precedence order:

1. **`Maya_App_Master_Build_Spec.md`**
2. **This review package**
3. Explicit owner instructions in the current conversation
4. Checked-in architecture decisions / contracts
5. Current implementation
6. Grok's explanation of what it intended to implement
7. Comments / README claims
8. External community examples

If implementation conflicts with the master build spec, the implementation is wrong unless the spec itself is internally impossible or technically false.

If the master spec has a technical error, report it separately as:

`SPEC-CORRECTION`

Do not silently reinterpret the spec to match the code.

---

# 2. Current Known State

The owner reports the following current status.

Treat these as claims to verify where repository access permits:

```text
Repository:
  /Users/harshabalakrishnan/Documents/Projects/maya

Branch:
  develop

Machine:
  Apple Silicon Mac
  Rust installed
  Xcode Command Line Tools installed
  Full Xcode.app not currently installed
  CANable not yet physically connected
  Hardware not yet ordered

Current implemented slice:
  Phase 0 only

maya-core JSON-RPC:
  core.hello
    write_capable: false
    mode: observer

  vehicle.get_profile
    Maya seed present
    vin: null

  action.submit_plan
    UNKNOWN_WRITE stored
    not executable

  agent.sendRawCAN
    method not found

Current tests:
  SLCAN parser
  SQLite migrations
  policy tests
  reported 17 passing

SwiftUI:
  shell source exists
  sidebar exists
  Overview exists
  "No changes will be made" messaging exists
  cannot currently compile a full .app because Xcode.app is absent
```

This status does **not** imply the implementation is correct.

Verify it.

---

# 3. Non-Modifying Review Contract

## 3.1 Absolute rule

**Do not modify the repository.**

Do not:

- edit files;
- apply patches;
- run auto-formatters that write files;
- run migrations against the canonical repository database unless the test harness creates disposable databases;
- regenerate lockfiles;
- update dependencies;
- run package managers that alter manifests/locks;
- create commits;
- rewrite Git history;
- flash firmware;
- connect to or transmit on a real vehicle;
- enable write paths;
- “fix while reviewing.”

You may create review output **outside the repository** if necessary.

## 3.2 Repository integrity check

At review start record:

```bash
cd /Users/harshabalakrishnan/Documents/Projects/maya

git status --short
git branch --show-current
git rev-parse HEAD
git log -1 --oneline
```

At review end repeat:

```bash
git status --short
git rev-parse HEAD
```

The final report must state whether the repository changed during review.

If the initial repository is already dirty:

- record the exact dirty paths;
- do not clean them;
- do not stash them;
- do not reset them;
- review them as part of the target state.

---

# 4. External Verification Rules

Internet access is optional for runtime architecture but useful for this audit.

When available, verify important technical claims using:

Priority:

1. official hardware documentation;
2. official project repository/documentation;
3. protocol/library documentation;
4. OEM/public manufacturer documentation;
5. well-established specialist resources;
6. community sources as secondary evidence.

Do not treat:

- an LLM answer;
- a YouTube comment;
- a random forum post;
- an SEO article;

as sufficient proof of a protocol assumption.

For every externally verified finding include:

- URL;
- access date if available;
- exact claim supported.

---

# 5. Required Final Deliverable

Return **one final report**.

Do not return patched files.

Do not return revised source code.

Do not create implementation PRs.

The final report must contain:

1. Executive verdict
2. Phase gate verdict
3. Top risks
4. Findings table
5. Master-spec compliance matrix
6. Architecture review
7. Offline-first review
8. Multi-vehicle scalability review
9. Hardware/SLCAN review
10. Protocol-layer review
11. Data/storage review
12. Agent-security/policy review
13. Dependency/licensing review
14. Test-quality review
15. macOS/SwiftUI review
16. Grok-output review
17. Future hidden-feature support assessment
18. Missing evidence / unresolved questions
19. Recommended patch order
20. Explicit statement that no changes were made

---

# 6. Finding Format

Every finding must use this structure:

```text
ID:
Severity:
Confidence:
Area:
Title:

Evidence:
- file:path:line
- test/output
- external source if applicable

Expected:
Actual:

Why it matters:

Reproduction / verification:

Recommended remediation:
- describe the required change;
- do NOT implement it.

Phase impact:
- Phase 0 blocker / Phase 1 blocker / future issue / improvement

Spec references:
- section(s)
```

Do not produce vague feedback such as:

- "improve error handling";
- "consider better security";
- "add more tests."

Name the exact failing assumption or missing guarantee.

---

# 7. Severity Model

## P0 — Stop

A flaw that can invalidate the fundamental safety boundary, corrupt the repository/data model, accidentally enable vehicle writes, or make the architecture fundamentally unfit.

Examples:

- raw AI-to-CAN transmit path;
- write capability reachable in Phase 0;
- approval bypass;
- code claiming read-only but sending frames;
- unsafe mutable baseline;
- dependency/license conflict that makes intended distribution impossible.

## P1 — Must fix before next phase

A defect that should block Phase 1 hardware bring-up or invalidate trustworthy diagnostics.

Examples:

- broken SLCAN framing;
- incorrect listen-only semantics;
- adapter ownership races;
- non-deterministic RPC contracts;
- database migration defects;
- missing raw-log integrity;
- inability to recover partial sessions.

## P2 — Important

Architectural or functional debt that does not block immediate Phase 0 completion but becomes expensive or risky soon.

Examples:

- Maya-specific logic embedded in generic transport layer;
- poor definition-pack boundary;
- network dependency in core;
- no capability model for other adapters/cars;
- inadequate provenance model.

## P3 — Improvement

Quality, maintainability, UX, or test improvements that can be scheduled.

## P4 — Observation

No immediate action required.

---

# 8. Confidence Scale

Each finding:

```text
HIGH
MEDIUM
LOW
```

Use HIGH only when directly supported by code/test/documentation.

If uncertain, say so.

Do not inflate severity to compensate for uncertainty.

---

# 9. Phase-Aware Review

Do not penalize the implementation merely because future features do not exist yet.

Current work is **Phase 0**.

The master spec explicitly forbids jumping to hidden-feature coding.

A correct Phase 0 implementation can be incomplete by design.

Review:

- what should already exist;
- whether what exists creates a sound foundation;
- whether current shortcuts silently prevent future architecture.

---

# 10. Phase 0 Acceptance Audit

Phase 0 should establish:

- monorepo structure;
- contracts;
- native macOS shell;
- Rust daemon/core shell;
- typed local RPC;
- SQLite migration framework;
- simulator skeleton;
- deterministic policy boundary;
- read-only state;
- tests;
- architecture documentation.

Audit each item.

Required Phase 0 result:

```text
PASS
PASS WITH CONDITIONS
FAIL
NOT IMPLEMENTED BUT NOT YET REQUIRED
```

---

# 11. Repository Structure Audit

Compare actual tree with the master spec.

Check:

- `contracts/`
- `apps/macos/`
- `core/`
- `knowledge/`
- `fixtures/`
- `scripts/`
- `docs/`
- `vendor/` or equivalent dependency strategy

Do not require exact folder names if the implementation achieves the architectural boundary cleanly.

Flag:

- circular dependencies;
- app importing vehicle transport internals;
- policy code embedded in UI;
- SQLite access from multiple owners;
- agent code directly importing adapter layer;
- test fixtures mixed with production state;
- hardcoded vehicle-specific values inside generic crates.

---

# 12. Architecture Boundary Audit

The required high-level architecture is:

```text
SwiftUI Maya.app
       │
typed local RPC
       │
Rust maya-core
       │
policy / transactions / health / diagnostics
       │
adapter abstraction
       │
SLCAN
       │
CANable
```

The reviewer must prove or disprove:

1. only the Rust core owns vehicle I/O;
2. UI cannot independently open the serial adapter;
3. AI/agent APIs cannot reach raw transmit;
4. policy enforcement cannot be bypassed by a different RPC path;
5. future write operations have a natural place to live without contaminating read-only core;
6. the architecture can support other adapters later;
7. Maya-specific profile logic does not own generic transport behavior.

---

# 13. AI / Vehicle Boundary Audit

Search the entire repo for:

```text
send
write
transmit
raw
can
frame
serial
socket
uds
request
execute
agent
tool
rpc
command
```

Trace every path that can ultimately produce serial output.

For current Phase 0:

**No vehicle transmission path should be live.**

If code contains future stubs:

- confirm they are unreachable;
- confirm compile-time/runtime policy blocks;
- confirm tests enforce the block.

The absence of an RPC named `agent.sendRawCAN` is not sufficient.

Review every indirect path.

---

# 14. Policy Engine Audit

Verify:

- `UNKNOWN_WRITE` is denied;
- storing a plan is not the same as authorizing it;
- no agent-supplied confidence can override policy;
- policy classification is deterministic;
- defaults fail closed;
- unknown operation types fail closed;
- deserialization errors do not fall back to permissive behavior;
- new enum variants cannot accidentally default to allowed;
- policy result is test-covered.

Search for:

- `unwrap_or(true)`
- permissive defaults;
- wildcard match arms;
- `Unknown => Allowed`;
- TODO bypasses;
- feature flags that bypass policy.

---

# 15. RPC Contract Audit

Review:

- schema versioning;
- request IDs;
- error envelope;
- deterministic method names;
- typed payloads;
- backwards compatibility strategy;
- events;
- timeout/cancellation handling;
- method authorization classification.

Required current methods should be structurally clean:

```text
core.hello
vehicle.get_profile
action.submit_plan
```

Verify that unknown methods produce a proper error and no side effect.

Check:

- JSON-RPC compliance if claimed;
- whether custom RPC is being called JSON-RPC inaccurately;
- malformed JSON behavior;
- oversized input behavior;
- unknown field policy;
- duplicate field behavior;
- protocol version mismatch.

---

# 16. Rust Core Review

Review for:

- ownership clarity;
- async correctness;
- blocking calls inside async runtime;
- thread safety;
- panic risk;
- `unwrap`/`expect` in production paths;
- unsafe code;
- error typing;
- tracing;
- cancellation;
- deterministic shutdown.

Run where non-mutating:

```bash
cargo test --workspace
cargo clippy --workspace --all-targets --all-features
cargo fmt --all -- --check
```

If running commands would change files, do not run them.

Record exact results.

---

# 17. Dependency and License Review

The current decision is:

- do **not** depend on the current GPL `ecu_diagnostics` crate for the intended product;
- use permissively licensed components where required;
- `automotive_diag` currently exposes MIT OR Apache-2.0 licensing.

Verify dependency tree:

```bash
cargo tree
cargo metadata --format-version 1
```

Review:

- direct dependencies;
- transitive GPL/AGPL/SSPL surprises;
- vendored code provenance;
- Git dependencies pinned to commit;
- abandoned/unmaintained libraries;
- duplicate protocol implementations;
- dependency features accidentally pulling network code.

If a license scanner is already installed, use it read-only.

Do not install one just for the review unless explicitly allowed.

---

# 18. Current CANable Hardware Decision Review

Current target:

**MKS CANable V2.0**

Important current facts to verify:

- MCU: STM32G431C8T6;
- USB-C;
- classic CAN support;
- CAN-FD-capable hardware/firmware ecosystem;
- switch/jumper-selectable termination;
- SLCAN support;
- USB-powered;
- stock/official SLCAN is the preferred first bring-up path.

Current upstream caveat:

- mainline `candle-usb/candleLight_fw` still states STM32G431 devices such as CANable-MKS 2.0 are unsupported;
- third-party STM32G431 Candlelight implementations now exist, but they are **not** a reason to expand Phase 0/1 scope.

Reviewer question:

**Is stock SLCAN still the lowest-risk bring-up path for this project?**

Do not recommend firmware replacement merely because it is newer.

Require a concrete benefit and verified compatibility.

---

# 19. Physical Layer Assumptions

Current intended chain:

```text
Vehicle OBD-II
→ OBD-II male breakout/pigtail
→ CAN-H / CAN-L / GND
→ MKS CANable V2.0
→ USB-C
→ Mac
→ Maya
```

For Maya:

```text
OBD pin 6  → CAN-H
OBD pin 14 → CAN-L
OBD pin 4/5 → GND
```

CANable is USB powered.

Vehicle +12 V is not intended to power the CANable.

Vehicle bus is already terminated, therefore additional adapter termination should normally be off when connected to the live OBD bus.

Audit code/docs for contradictions.

---

# 20. SLCAN Review

The first physical implementation should support:

- serial-device enumeration;
- adapter identity where possible;
- configurable serial path;
- stock SLCAN framing;
- clean close;
- listen-only mode;
- bit-rate configuration;
- raw receive;
- no transmit in Phase 1 observer milestone;
- deterministic log timestamps.

Review:

- ASCII framing;
- CR termination;
- standard vs extended CAN IDs;
- RTR handling;
- DLC validation;
- malformed frame handling;
- partial reads;
- multiple frames per serial read;
- serial reconnect;
- buffer growth limits;
- Unicode assumptions;
- state transitions.

Use python-can behavior only as a reference oracle, not necessarily a production dependency.

---

# 21. Important SLCAN Facts to Cross-Check

Current python-can documentation exposes:

```text
slcanBus(
  channel,
  bitrate=...,
  listen_only=False,
  ...
)
```

and documents listen-only opening with the SLCAN `L` command.

Current documentation maps:

```text
500000 bit/s → S6
```

Verify Maya implementation against the protocol actually used by the MKS stock firmware.

Do not trust comments alone.

---

# 22. Passive Does Not Mean "No Electrical Effect"

The reviewer must inspect what "listen-only" means at each layer.

Questions:

- does adapter firmware truly enter silent/listen-only mode?
- does the app ever issue active diagnostic frames during "observer" mode?
- is bus-rate probing passive or active?
- can adapter error behavior affect the bus?
- is termination guaranteed off?

If implementation calls a mode "passive" but sends frames, flag P0/P1 depending on reachability.

---

# 23. Raw Log Review

Future raw logs must be:

- append-only;
- loss-aware;
- timestamped;
- session-bound;
- adapter-identified;
- compressed later if required;
- hashed;
- replayable.

Audit current log model.

Important:

A raw log must preserve enough information to reproduce parser behavior.

At minimum:

```text
timestamp
direction
channel
arbitration ID
extended flag
DLC
payload
```

If only decoded values are stored, replay is not trustworthy.

---

# 24. Replay Architecture Audit

The app must support development without the physical adapter.

Review whether:

- fixtures can feed the same parser path as hardware;
- replay bypasses only the adapter, not the protocol decoder;
- UI can run against simulator/replay;
- deterministic timestamps can be substituted;
- fixture format is versioned;
- corrupted fixtures fail cleanly.

Anti-pattern:

```text
if simulator:
    return hardcoded ParsedVehicle(...)
```

The simulator should exercise real decoding boundaries.

---

# 25. Offline-First Product Requirement

The target product should work **fully offline for every capability already installed locally**.

Internet must not be required for:

- startup;
- adapter detection;
- vehicle scan;
- baseline capture;
- generic OBD diagnostics;
- local DTC interpretation where definitions are bundled;
- local live-data decoding where definitions are bundled;
- historical comparison;
- health trends;
- feature compatibility checks where the feature pack is bundled;
- executing a previously validated local convenience recipe;
- rollback;
- audit history;
- source-library search.

Internet is optional for:

- finding new documentation;
- researching a new fault;
- researching a new hidden feature;
- downloading a new knowledge/definition pack;
- external AI reasoning;
- checking for software updates.

---

# 26. Offline Architecture Review

The reviewer must look for hidden online dependencies.

Search for:

```text
http
https
URLSession
reqwest
hyper
curl
fetch
api
telemetry
analytics
update
oauth
cloud
firebase
sentry
crashlytics
```

Report every runtime network dependency.

The preferred architecture is:

```text
Maya Core
  ├── no required internet
  ├── local definitions
  ├── local recipes
  ├── local FTS search
  ├── local history
  └── explicit import/export

Optional Research Bridge
  ├── internet access
  ├── AI agents
  ├── web research
  └── produces evidence/proposals, never direct writes
```

A strong implementation should make the online boundary obvious.

---

# 27. Offline Knowledge Pack Model

The architecture should support versioned local knowledge packs.

A knowledge pack may contain:

```text
manifest
generic OBD PID definitions
generic DTC definitions
manufacturer/module definitions
DID metadata
unit conversions
module fingerprints
feature compatibility rules
feature recipes
source provenance
source snapshots/excerpts where redistribution is allowed
health rules
schema version
pack version
hash
```

Required properties:

- versioned;
- immutable once used in a change transaction;
- hashable;
- source/provenance aware;
- importable/exportable;
- searchable offline;
- vehicle/ECU matchable;
- no code execution from the pack.

The reviewer should identify whether current architecture can naturally add this without a major rewrite.

---

# 28. Offline Search

Preferred minimum:

**SQLite FTS5** or equivalent local full-text search.

Semantic/vector search is optional.

Do not require an embedding model for core functionality.

The app should remain useful on a fresh Mac with:

- no internet;
- no API keys;
- no LLM installed.

---

# 29. Build-Time Offline Considerations

Distinguish:

## Runtime offline
End user can use the installed app without internet.

## Build offline
Developer can rebuild without internet.

Runtime offline is a product requirement.

Build offline is desirable but not mandatory for Phase 0.

Reviewer should inspect:

- lockfiles;
- pinned versions;
- Git dependencies;
- vendoring strategy;
- deterministic builds.

Future option:

```text
cargo vendor
```

and locally cached/pinned Swift packages.

Do not block Phase 0 solely because dependencies are not fully vendored yet.

---

# 30. Cross-Vehicle Scalability Requirement

Maya remains the primary deep target.

However, architecture should scale to other cars without rewriting the app.

Do **not** attempt to make Phase 0 a universal diagnostic product.

Instead, review whether the architecture supports capability tiers.

---

# 31. Recommended Vehicle Capability Tiers

## Tier 0 — Generic OBD-II

Goal:

Basic diagnostics on many modern vehicles that expose standard OBD-II over supported transport.

Potential capabilities:

- VIN / vehicle information where supported;
- standardized emission-related DTCs;
- freeze frame;
- standardized live PIDs;
- readiness monitors;
- basic engine/emissions information.

This must rely on standards and locally bundled generic definitions.

## Tier 1 — Generic diagnostic transport

Potential:

- CAN;
- ISO-TP;
- selected UDS primitives.

This does **not** imply OEM semantic knowledge.

A generic UDS response is not automatically human-readable without DID definitions.

## Tier 2 — Manufacturer definition pack

Examples:

```text
VAG-MQB
BMW-F/G
Toyota-...
```

Provides:

- ECU topology assumptions;
- module identification;
- manufacturer DIDs;
- richer DTCs;
- measurement definitions;
- adaptations/coding definitions where legitimately obtained.

## Tier 3 — Vehicle-specific verified feature pack

Provides:

- exact ECU matching;
- convenience recipes;
- source evidence;
- rollback;
- verification.

Maya should eventually have the richest Tier 3 support.

---

# 32. Critical Distinction: Transport vs Meaning

The reviewer must repeatedly enforce:

> **Being able to send UDS to an ECU does not mean the app knows what the ECU's manufacturer-specific identifiers mean.**

Hardware solves transport.

Protocol libraries solve message structure.

Definition packs solve semantics.

Feature recipes solve validated configuration changes.

Do not allow any component to collapse these layers into "we support the car."

---

# 33. Other-Car Hardware Limits

The MKS CANable is a strong CAN-focused adapter, not a universal automotive interface.

The reviewer should ensure the architecture does not falsely imply universal hardware coverage.

Potential future transports/interfaces include:

- classic CAN;
- CAN-FD;
- K-Line / ISO 9141 / KWP on K-Line;
- DoIP / Ethernet;
- J2534 passthrough;
- manufacturer-specific gateways/authentication.

A friend connecting a different modern car should get only the capabilities actually supported by:

```text
adapter
+
physical pins
+
transport
+
protocol
+
definition pack
+
security/auth requirements
```

---

# 34. Generic OBD Support Requirement

The target architecture should make **basic OBD-II a generic module**, not a Maya/VAG module.

Review whether:

- OBD PID metadata is generic;
- SAE mode handling is isolated;
- VIN is not assumed to come from VAG gateway;
- generic DTC parsing is not VAG-specific;
- unit conversion is generic;
- manufacturer-specific PIDs have separate namespaces.

If these are currently Maya-specific, flag P2 unless they block Phase 0.

---

# 35. Modern Vehicle Security

Future scalability must account for:

- authenticated diagnostics;
- protected gateways;
- SFD/SFD2-like systems;
- OEM certificates;
- secure onboard communication;
- region/model constraints.

The reviewer should not require the project to solve these now.

It should require that the architecture can report:

```text
TRANSPORT_SUPPORTED
AUTH_REQUIRED
DEFINITIONS_MISSING
HARDWARE_UNSUPPORTED
FEATURE_NOT_AVAILABLE
```

instead of pretending failure is a generic connection error.

---

# 36. VAG / MQB Review

For Maya specifically, inspect future boundaries for:

- gateway;
- installation list;
- ECU identities;
- logical addresses;
- UDS on CAN;
- module snapshots;
- DTC chronology;
- measurement definitions;
- adaptations;
- coding.

`mcd-diag-rs` is a valuable architecture/reference source because it demonstrates:

- VW UDS diagnostics;
- gateway installation lists;
- MCD/diagnostic definition concepts;
- MQB-era vehicle support concepts.

Do not copy unsupported assumptions blindly.

---

# 37. mcd-diag-rs Caveat Review

Current project documentation states:

- tested substantially around ~2015–2021 UDS-on-CAN VAG generations;
- no SFD/certificate login support;
- interface support differs by platform.

Use it as a conceptual reference.

Do not make it a hidden hard dependency without reviewing:

- license;
- data source;
- platform support;
- adapter support;
- schema stability.

---

# 38. Data Model Review

Compare implementation with the master spec's canonical entities.

At minimum assess whether the current schema can cleanly grow to:

- vehicles;
- connection sessions;
- ECUs;
- ECU snapshots;
- DTC observations;
- measurement definitions;
- measurement samples;
- adaptations;
- feature recipes;
- source evidence;
- change transactions;
- maintenance events;
- health findings;
- agent runs.

Phase 0 does not need every table.

The review question is:

**Will current key design/migrations make these future relationships natural or painful?**

---

# 39. Database Ownership

Only `maya-core` should own the canonical vehicle database.

Flag if:

- SwiftUI writes directly to canonical SQLite;
- multiple processes mutate the same DB independently;
- agents write DB rows directly;
- tests use the production database;
- migrations run implicitly with no version record.

---

# 40. Migration Review

Verify:

- migration numbering;
- idempotency expectations;
- forward-only vs rollback strategy;
- transaction use;
- test against empty DB;
- test upgrade from previous schema;
- failure behavior;
- schema version storage.

Current reported migration tests must be inspected, not merely counted.

---

# 41. Provenance Review

Every interpreted diagnostic value should eventually answer:

```text
Where did this meaning come from?
Which definition version decoded it?
What raw response produced it?
```

Review whether schema preserves:

- raw payload;
- decoder version;
- definition version;
- source evidence;
- timestamps.

Decoded data without raw provenance is a future maintenance risk.

---

# 42. Time Model

Automotive logs are time-sensitive.

Review:

- wall-clock vs monotonic time;
- timezone handling;
- nanosecond/millisecond precision;
- session-relative timing;
- clock changes;
- serialization.

Use monotonic time for frame ordering where possible.

Use absolute timestamp for owner history.

Do not infer exact ECU time unless ECU provides it.

---

# 43. VIN and Vehicle Identity

Current seed:

```text
VIN: null
```

Correct behavior:

- do not hardcode VIN from project memory;
- discover from vehicle where supported;
- allow owner-confirmed identity later;
- prevent one vehicle's data from silently attaching to another vehicle.

When multi-vehicle support arrives, vehicle identity isolation becomes mandatory.

---

# 44. Multi-Vehicle Data Isolation

Future requirement:

```text
Vehicle A data != Vehicle B data
```

Check whether current DB uses a vehicle key consistently.

Avoid a global singleton `Maya` assumption inside canonical storage.

The UI can default to Maya.

The core schema should not require a rewrite to add another vehicle.

---

# 45. Adapter Abstraction

The current adapter should be behind a stable interface.

Future adapters might include:

- CANable/SLCAN;
- Panda;
- J2534 bridge;
- SocketCAN bridge;
- DoIP transport;
- other USB CAN devices.

Review whether current adapter abstraction leaks SLCAN concepts into higher protocol layers.

Bad:

```text
UdsClient.sendSlcanString("t7E0...")
```

Good:

```text
UdsClient
→ IsoTpTransport
→ CanChannel
→ Adapter
```

---

# 46. Protocol-Layer Separation

Expected conceptual layers:

```text
Serial
SLCAN
CAN frame
ISO-TP
UDS
VAG semantics
Feature recipe
```

Review for leakage.

Examples:

- UDS parser should not parse ASCII SLCAN;
- VAG module IDs should not live in generic ISO-TP;
- feature names should not live in UDS service code;
- UI strings should not determine protocol behavior.

---

# 47. ISO-TP Future Audit

Even if not fully implemented yet, assess architecture for:

- single frame;
- first frame;
- consecutive frame;
- flow control;
- sequence number;
- STmin;
- block size;
- timeout;
- addressing modes;
- payload limits;
- cancellation.

Do not require working ISO-TP in Phase 0.

Flag architecture that would make correct ISO-TP difficult.

---

# 48. UDS Future Audit

Future UDS support should be typed.

Review architecture readiness for:

- positive response;
- negative response code;
- session state;
- tester present;
- DID reads;
- DTC reads;
- routine responses;
- timeouts;
- ECU-specific quirks.

Unknown negative responses must never be treated as success.

---

# 49. Hidden-Feature Support: Core Answer

The custom app can eventually support many of the same underlying **VAG coding/adaptation operations** that tools such as OBDeleven expose.

However:

**No, all OBDeleven-style features will not be available "out of the box" merely because the CANable is connected.**

Why:

```text
CANable
= transport hardware

UDS stack
= diagnostic language

VAG definitions
= meaning of manufacturer-specific values

Feature recipe
= known safe sequence for a specific feature/module/software combination
```

OBDeleven's major value is not only the dongle.

It also has a large model-specific coding/feature database and compatibility logic.

Maya must build its own legitimate, evidence-backed offline knowledge/recipe library.

---

# 50. Known Maya Feature Ideas From Prior Project Discussion

The prior project context included examples such as:

- acoustic confirmation on lock/unlock;
- front-window automatic short-drop behavior;
- DRL/"eyelash" lighting behavior;
- instrument-cluster/convenience customizations;
- broader VAG convenience/lighting options discussed from YouTube coding videos.

Treat these as **research candidates**, not implementation requirements for Phase 0.

The reviewer should ensure architecture can represent such features later.

Do not create recipes during this audit.

---

# 51. Feature Support Classes

Every discovered feature should eventually be classified as one of:

## A. Pure coding/adaptation

Existing hardware supports feature.

Only a supported ECU setting changes.

**Best candidate for Maya Feature Packs.**

## B. Coding + security access

Setting exists but ECU requires a known authenticated/security session.

Requires exact support.

## C. Coding + calibration/basic setting

Enabling the feature requires calibration or a controlled routine.

Not a simple one-click convenience change.

## D. Hardware-dependent

Requires physical equipment:

- radar;
- camera;
- sensor;
- button;
- motor;
- controller;
- wiring;
- compatible steering module;
- compatible cluster;
- etc.

Software alone cannot create missing hardware.

## E. Firmware-dependent

Feature does not exist in installed firmware.

Coding alone cannot create it.

## F. Protected/new-generation security

Requires OEM/backend authorization.

Cannot be assumed offline.

## G. Unknown

No verified recipe.

Blocked.

---

# 52. ADAS Feature Review Boundary

The user has previously explored ACC/traffic-assist-like functionality.

Reviewers must distinguish:

```text
hidden convenience setting
vs
driver-assistance feature requiring sensors/controllers/calibration
```

The custom app must never label a hardware-dependent ADAS capability as a simple "hidden feature."

If Maya lacks required factory hardware, coding cannot manufacture it.

If hardware exists but calibration is required, classify accordingly.

---

# 53. Out-of-the-Box Goal for Maya

A sensible long-term target:

## Installed app with bundled Maya/VAG pack

Works offline for:

- adapter connection;
- module discovery;
- ECU identities;
- DTCs;
- supported live data;
- known/validated convenience-feature catalog;
- compatibility checks;
- previously bundled feature recipes;
- change history;
- rollback.

## New unknown feature

Requires:

- optional online research;
- or manual source import;
- evidence extraction;
- compatibility analysis;
- recipe creation;
- review/testing;
- then inclusion in local pack.

This is the correct meaning of "offline first."

---

# 54. Review of Feature Recipe Architecture

Future recipe must include:

- schema version;
- feature ID;
- human description;
- exact target ECU;
- ECU match criteria;
- required current value;
- desired value;
- risk class;
- source evidence;
- preconditions;
- write operation;
- verification read;
- rollback;
- recipe version.

No free-form scripts.

No arbitrary agent-generated raw bytes.

The reviewer should determine whether current architecture can add this cleanly.

---

# 55. Feature Pack Distribution

Future design should permit:

```text
Maya.app
  + core
  + generic-obd.pack
  + vag-mqb.pack
  + maya-verified.pack
```

A pack should be data, not executable code.

Possible format:

```text
ZIP/container
  manifest.json
  definitions/
  recipes/
  sources/
  hashes.json
```

or equivalent.

Reviewer should recommend architecture improvements if existing implementation would require compiling every new definition into the binary.

---

# 56. Offline Pack Integrity

Future pack should have:

- pack ID;
- version;
- schema version;
- SHA-256;
- provenance metadata;
- generated-at;
- compatible core version;
- optional signature;
- immutable historical copy when used for a write.

Do not require cryptographic signing in Phase 0 unless architecture already introduces packs.

---

# 57. Research Bridge

Online AI/research should be an optional subsystem.

Ideal trust model:

```text
External AI / Web
     ↓
untrusted evidence / proposal
     ↓
local import validator
     ↓
knowledge library
     ↓
compatibility check
     ↓
recipe validator
     ↓
owner approval
     ↓
deterministic executor
```

No external agent gets a raw socket/serial handle.

---

# 58. Agent Data Minimization

Optional AI should not automatically receive:

- VIN;
- exact location;
- full raw logs;
- personal service invoices;
- unrelated vehicle history.

Export only what is required.

Review architecture for eventual redaction layer.

---

# 59. Prompt-Injection Review

Because future sources include:

- websites;
- forums;
- GitHub;
- YouTube transcripts;

source content must be treated as data.

Reviewer should flag architecture that allows imported text to become privileged instructions.

Expected rule:

```text
Imported source says what a source claims.
It never becomes executable authority.
```

---

# 60. macOS UI Review

Current UI is early.

Review architecture rather than pixel polish.

Check:

- native SwiftUI;
- sidebar/navigation;
- observable state model;
- RPC client isolation;
- error states;
- offline state;
- simulator state;
- connection state;
- "no changes will be made" clarity;
- accessibility;
- no UI-side policy decisions.

UI should display core decisions, not invent them.

---

# 61. Full Xcode Absence

Current machine has only Command Line Tools.

Do not report "SwiftUI app doesn't compile" as a code defect solely because full Xcode is missing.

Instead report:

```text
ENVIRONMENT BLOCKER
```

if full compilation cannot be tested.

Inspect Swift source statically.

State exactly what could not be verified.

---

# 62. SwiftUI Architecture

Audit for:

- `@MainActor` correctness;
- UI updates on main actor;
- RPC work off main thread;
- app lifecycle;
- daemon lifecycle;
- cancellation;
- reconnect;
- state restoration;
- preview/simulator support.

Avoid one giant observable object controlling everything.

---

# 63. Local Daemon Lifecycle

Review:

- how UI locates `maya-core`;
- how it launches;
- stdout/stderr handling;
- crash behavior;
- multiple UI instance behavior;
- stale daemon cleanup;
- socket/stdio ownership;
- protocol version handshake;
- shutdown.

Future concern:

Only one core should own one adapter at a time.

---

# 64. Security of Local RPC

Even local RPC needs boundaries.

Review:

- socket permissions if Unix socket;
- child-process ownership if stdio;
- accidental network binding;
- unauthenticated TCP listener;
- method enumeration;
- malformed payload limits;
- DoS via giant JSON.

A localhost TCP server is not automatically private enough.

---

# 65. Data-at-Rest Review

Local-first does not require encryption for every file.

Review:

- file permissions;
- Application Support location;
- accidental logs in repo;
- VIN exposure;
- crash dumps;
- exported bundles.

Future optional:

Keychain for secrets/API keys.

Do not store API keys in repo or SQLite plaintext.

---

# 66. No Telemetry Requirement

Default product target:

```text
no analytics
no telemetry
no mandatory account
no cloud sync
```

Reviewer should report unexpected telemetry/network SDKs.

---

# 67. Error Handling Review

Important error classes should be distinct:

```text
AdapterMissing
AdapterBusy
SerialOpenFailed
BusInactive
BitrateUnknown
FrameMalformed
ProtocolTimeout
ECUNegativeResponse
DefinitionsMissing
VehicleMismatch
PolicyDenied
OfflineSourceUnavailable
DatabaseError
SchemaMismatch
```

Do not collapse all into:

`Something went wrong`.

---

# 68. Capability Model

Recommend or verify a structured capability result.

Example:

```json
{
  "adapter": {
    "classic_can": true,
    "can_fd": true,
    "k_line": false,
    "doip": false
  },
  "vehicle": {
    "generic_obd": true,
    "uds": true,
    "oem_pack": "vag-mqb@x.y",
    "feature_pack": "maya@x.y"
  }
}
```

This prevents false promises on another car.

---

# 69. Missing-Definition UX

When transport succeeds but semantic definitions are missing, the app should say:

**Connected. Manufacturer-specific definition not installed. Generic diagnostics only.**

Not:

**Unsupported car.**

This distinction matters for scaling.

---

# 70. Health-System Review

Future health logic must avoid fake certainty.

Audit current design for:

- explicit evidence;
- no arbitrary "96/100" without derivation;
- baseline comparison;
- DTC chronology;
- thresholds with provenance;
- confidence.

Health findings should remain inspectable.

---

# 71. Maintenance-System Review

Future service history should be local and vehicle-bound.

Known project documents include previous Octavia service paperwork.

Do not import them in this review unless already present.

Review whether architecture can later attach:

- invoice;
- odometer;
- service date;
- part;
- cost;
- notes;
- related diagnostic scan.

---

# 72. Test Review

Do not accept "17 passed" as sufficient.

Inspect what those 17 tests prove.

Build a coverage matrix.

At minimum current tests should address:

- parser valid input;
- parser malformed input;
- partial serial chunks;
- multiple frames;
- policy deny;
- unknown method;
- migration empty DB;
- migration current DB;
- RPC serialization;
- profile VIN remains null.

Future tests are not Phase 0 blockers unless architecture requires them now.

---

# 73. Negative Tests

Look especially for tests proving forbidden behavior.

Examples:

```text
UNKNOWN_WRITE cannot execute
agent raw CAN method absent
write capability false
unknown operation fails closed
malformed action plan cannot escalate
unsupported policy enum cannot allow
```

A safety boundary without negative tests is weak.

---

# 74. Fuzzing Readiness

Future parsers should be fuzzable.

Review whether parsing functions:

- accept byte/string inputs cleanly;
- return errors rather than panic;
- avoid global state.

Do not require an active fuzz suite for Phase 0.

Flag parser architecture that makes fuzzing difficult.

---

# 75. Simulator Review

Current simulator may be skeletal.

Review whether architecture intends the simulator to emulate the same contracts as real hardware.

The simulator must eventually support:

- adapter states;
- frames;
- ECU identities;
- DTCs;
- timeouts;
- negative responses;
- disconnect;
- write interruption.

No need to implement these during review.

---

# 76. Logging Review

Review:

- structured logging;
- log levels;
- session IDs;
- correlation IDs;
- PII/VIN leakage;
- raw payload separation;
- log rotation plan.

Do not log private API keys.

---

# 77. Performance Review

Phase 0 performance expectations are modest.

Flag obvious issues:

- unbounded buffers;
- loading entire raw logs into memory;
- synchronous disk writes on critical receive loop;
- UI waiting synchronously on daemon;
- one SQLite transaction per CAN frame if not intentionally batched.

---

# 78. Determinism Review

Important operations should be reproducible.

Given:

```text
same fixture
same decoder version
same definition pack
```

the output should be identical.

Flag use of:

- unordered maps serialized as canonical state without normalization;
- random IDs in expected fixtures without control;
- current time in pure parser outputs.

---

# 79. Versioning Review

Review whether project already has or can add:

- core version;
- RPC version;
- DB schema version;
- fixture version;
- knowledge pack version;
- recipe version.

Do not use a single application version as the only version signal.

---

# 80. Git Hygiene Review

Inspect:

- large binaries;
- secrets;
- generated build folders;
- `.DS_Store`;
- `.build`;
- Xcode DerivedData;
- SQLite working DB;
- raw CAN logs;
- API tokens.

These should not be committed accidentally.

---

# 81. Secrets Review

Search for:

```text
API_KEY
TOKEN
SECRET
PASSWORD
OPENAI
ANTHROPIC
GROK
GEMINI
```

Do not print secret values in the report.

Report only:

- path;
- type;
- severity.

---

# 82. Third-Party Source Review

For each adopted code/library:

Record:

- package/repo;
- version/commit;
- license;
- role;
- whether copied or depended on;
- whether project attribution/license obligations are met.

Especially review any code derived from:

- ecu_diagnostics;
- automotive_diag;
- python-can;
- CANable projects;
- mcd-diag-rs.

---

# 83. Do Not Scrape Proprietary Databases

The architecture must not depend on extracting/copying proprietary OBDeleven/VCDS databases.

Legitimate routes include:

- open-source definitions;
- public technical sources;
- owner-generated exports;
- owner-supplied diagnostic project data;
- structured community evidence;
- direct reads from Maya.

Reviewer should flag any code that automates copying protected application databases.

---

# 84. OBDeleven Comparison

Current OBDeleven documentation confirms a useful conceptual distinction:

- generic OBD diagnostics can work broadly;
- VAG supports advanced diagnostics/coding/adaptations;
- One-Click Apps are pre-built model/equipment-specific coding sequences;
- availability varies by vehicle equipment.

Use that as a benchmark for product architecture.

Do not attempt to duplicate their proprietary database directly.

---

# 85. Feature Compatibility Review

A future feature should never be marked supported solely because:

```text
same model name
```

Match can require:

- generation;
- year;
- region;
- ECU address;
- hardware part number;
- software part number;
- dataset;
- firmware;
- installed equipment;
- current coding.

Reviewer should ensure schema can express this.

---

# 86. Owner Approval Boundary

Future approval must be specific.

Approval should bind to:

```text
vehicle identity
ECU identity
recipe version
current value
proposed value
timestamp/expiry
```

A generic "allow writes" toggle is insufficient.

Review current plan/action schema for future compatibility.

---

# 87. Rollback Reality

Rollback is not always trivial.

Future architecture must distinguish:

```text
RESTORE_PREVIOUS_VALUE
REQUIRES_BASIC_SETTING
REQUIRES_RECALIBRATION
NO_AUTOMATIC_ROLLBACK
```

The master product should not promise universal one-click rollback.

Reviewer should flag overly broad claims.

---

# 88. Phase Gating

Final report must say whether project can proceed to:

**Phase 1: CANable detection + passive/listen-only capture**

Possible verdicts:

```text
GO
GO AFTER P1 FIXES
NO-GO
```

Do not gate Phase 1 on missing future feature coding.

---

# 89. Hardware-Arrival Checklist Review

The eventual hardware bring-up should include:

1. inspect wiring;
2. termination disabled;
3. USB data cable;
4. enumerate `/dev/cu.usbmodem*`;
5. identify adapter;
6. start silent/listen-only;
7. validate bus activity at expected rate;
8. capture frames;
9. save log;
10. disconnect.

No diagnostic transmit is required for first hardware validation.

---

# 90. Grok Output Review

The reviewer must treat Grok's output as untrusted implementation work.

For every claimed change:

1. locate actual code;
2. verify behavior;
3. verify tests;
4. verify spec alignment;
5. verify no hidden scope expansion;
6. verify no mutation of policy boundary;
7. verify dependency/license changes;
8. verify no network dependency was introduced.

If Grok says "done" but code does not implement it, report:

`IMPLEMENTATION CLAIM NOT VERIFIED`

---

# 91. Grok Diff Review

If Git history makes it possible, identify the Grok-associated diff/commit.

Review:

```bash
git show --stat <commit>
git show <commit>
```

or equivalent read-only comparison.

Classify each changed file:

```text
Expected Phase 0
Unexpected but harmless
Out of scope
Architectural concern
Safety concern
```

---

# 92. Do Not Trust Test Count

If Grok added many shallow tests, say so.

Prioritize:

- boundary tests;
- failure tests;
- parser tests;
- schema tests;
- migration tests;
- denial tests.

One meaningful negative test can be more valuable than many getter tests.

---

# 93. Review for Premature Generalization

The product should scale, but Maya is still the primary target.

Flag overengineering such as:

- 20 abstract adapter traits with no implementation;
- plugin runtime before basic CAN works;
- cloud extension marketplace;
- generic OEM scripting engine;
- dynamic executable plugins.

Prefer:

```text
clean interfaces
+
one working implementation
+
data-driven future expansion
```

---

# 94. Review for Premature Maya Lock-In

Also flag the opposite:

- hardcoded `Maya` in transport;
- hardcoded `0x7E0` everywhere;
- one global VIN;
- database without vehicle_id;
- Octavia-specific PID assumptions in generic code.

The balance matters.

---

# 95. Recommended Scalability Shape

The reviewer should prefer an architecture approximately like:

```text
Core
├── vehicle registry
├── generic diagnostics
├── protocol stack
├── adapter interface
├── storage
├── policy
├── knowledge packs
└── capability engine

Brand packs
└── VAG/MQB

Vehicle pack
└── Maya

Optional online
└── Research Bridge
```

This is guidance, not a required directory tree.

---

# 96. "Works Offline" Acceptance Definition

An installed release passes offline acceptance when:

1. disconnect Mac from Wi-Fi/Ethernet;
2. launch Maya;
3. app starts normally;
4. local profile loads;
5. local history loads;
6. simulator works;
7. CANable detection works;
8. scan works;
9. generic/local definitions decode;
10. local knowledge search works;
11. no timeout waits for cloud;
12. no login prompt appears;
13. no telemetry error degrades UX.

Future validated local feature recipes should also remain available.

---

# 97. "Works on Friend's Car" Acceptance Definition

For another supported modern CAN OBD-II car, the app should eventually:

1. create a separate vehicle profile;
2. connect;
3. detect generic OBD availability;
4. read standard data supported by that car;
5. never apply Maya/VAG recipes;
6. clearly state when OEM definitions are unavailable;
7. preserve data isolation.

Success does **not** mean OEM-level coding on every brand.

---

# 98. Cross-Car Test Fixtures

Future fixture set should contain:

- Maya MQB;
- generic non-VAG CAN OBD vehicle;
- unsupported/no-response vehicle;
- malformed adapter;
- CAN-FD-only scenario later;
- security-protected scenario later.

Phase 0 only needs the architecture to allow this.

---

# 99. Generic DTC Review

Keep separate:

```text
standardized powertrain/emissions DTC meaning
vs
manufacturer-specific DTC meaning
```

Do not populate manufacturer meaning from generic dictionaries.

---

# 100. Local Documentation Library

Future app should support owner-imported offline documents:

- service manual excerpts;
- scan exports;
- invoices;
- screenshots;
- notes;
- public source snapshots.

The knowledge system should store provenance and searchable text.

Do not require cloud OCR for core operation.

---

# 101. Local AI Is Optional

The offline requirement does **not** require bundling a local LLM.

Core diagnostics must work without AI.

Possible future optional local models:

- summarization;
- semantic search;
- anomaly explanation.

Reviewer should flag if basic diagnostics already depend on an LLM.

---

# 102. Research-Agent Contract

An external agent should receive:

```text
structured problem
selected vehicle profile
selected ECU identity
selected DTC/measurements
local evidence references
```

It should return:

```text
proposed explanation
sources
unknowns
recommended reads
optional draft recipe
```

Never direct bus commands.

---

# 103. Review of "Action Plan"

Current `action.submit_plan` stores an `UNKNOWN_WRITE` proposal and does not execute.

Verify:

- persisted plans cannot execute by state change alone;
- owner approval is absent/unimplemented in Phase 0;
- no hidden "execute_plan" exists;
- no direct database mutation can change an action from denied to executable;
- policy result is recomputed, not blindly trusted from stored agent payload.

---

# 104. Serialization Security

Review all enums and tagged unions.

Potential issue:

Unknown enum values after a future update.

Desired behavior:

```text
unknown = reject / unsupported
```

not:

```text
unknown = default allowed action
```

---

# 105. Parser Hardening

SLCAN parser should guard:

- line length;
- invalid hex;
- invalid DLC;
- data length mismatch;
- unexpected command prefix;
- lowercase/uppercase if protocol allows;
- CR/LF variants if relevant;
- partial records;
- noise.

No panic on arbitrary serial bytes.

---

# 106. Serial Device Selection

Future device discovery should not simply select:

`first /dev/cu.usbmodem*`

Review architecture for:

- multiple serial devices;
- stable USB identity;
- remembered selection;
- explicit selection fallback.

---

# 107. Multiple App Instances

Future issue:

Two Maya.app instances must not both own the adapter.

Reviewer should assess whether daemon locking/single-instance strategy is planned or naturally addable.

P2 if absent in Phase 0.

---

# 108. Database Concurrency

Review SQLite configuration/plans:

- WAL or appropriate mode;
- one writer;
- read concurrency;
- transaction boundaries;
- crash recovery.

Do not mandate WAL if current simple design is correct.

---

# 109. Immutable Baseline

Future baseline must not be overwritten.

Review schema for:

- unique baseline record;
- reference baseline concept;
- append-only snapshots.

If existing schema uses mutable singleton vehicle state only, report scalability concern.

---

# 110. Auditability

Future vehicle changes should retain:

- what;
- when;
- why;
- who approved;
- exact before;
- exact intended;
- exact actual after;
- evidence;
- recipe version.

Current data model should not make this impossible.

---

# 111. UI Truthfulness

Words matter.

Review early UI for claims such as:

- Healthy
- Safe
- Connected
- Verified
- Supported
- No changes will be made

These labels must correspond to core state.

Do not show "Healthy" if only "no DTC data loaded" is true.

---

# 112. Accessibility

Review:

- VoiceOver labels;
- color-independent status;
- keyboard navigation;
- Dynamic Type/system sizing where applicable;
- contrast.

P3 unless severe.

---

# 113. Source-of-Truth Duplication

Flag duplicated vehicle seed/profile values in:

- Rust;
- Swift;
- JSON;
- tests;
- README.

Prefer one canonical seed data source with generated/typed representations where practical.

---

# 114. Documentation Review

Check whether docs explain:

- current phase;
- how to run;
- what is intentionally unavailable;
- architecture;
- read-only guarantee;
- tests;
- hardware not required yet.

Docs must not claim functionality not implemented.

---

# 115. README Review

The README should not advertise:

- hidden-feature coding;
- full vehicle health;
- universal OBD;
- live Maya support;

before implementation exists.

Premature marketing claims reduce review reliability.

---

# 116. CI Review

Current CI, if present, should eventually run:

```text
cargo fmt --check
cargo clippy
cargo test
schema validation
fixture tests
Swift tests when Xcode CI exists
```

No real vehicle required.

Report missing CI as P2/P3, not automatically P1 in early Phase 0.

---

# 117. Reproducibility

Record:

- Rust version;
- Cargo.lock;
- macOS target;
- Swift/Xcode target;
- DB migration version.

Reviewer should identify hidden "works only on this laptop" assumptions.

---

# 118. Future Packaging

Native macOS release will eventually need:

- app bundle;
- embedded/managed Rust helper;
- code signing;
- entitlements;
- serial access behavior;
- update strategy.

Do not require notarization in Phase 0.

Flag architecture that cannot package the daemon cleanly.

---

# 119. Internet Entitlement Strategy

Future offline-first option:

Keep core without network functionality.

Allow online research through:

- separate companion process;
- explicitly enabled module;
- imported files;
- clipboard/drag-and-drop.

Reviewer may recommend one approach.

Do not patch.

---

# 120. Network Failure Behavior

If an optional online feature fails:

- diagnostics remain usable;
- local history remains usable;
- feature pack remains usable;
- app does not block startup.

Review design for graceful degradation.

---

# 121. Update Strategy

Future knowledge packs and app updates should be separate.

Example:

```text
App v1.2
Generic OBD pack 2026.09
VAG MQB pack 2026.09
Maya verified pack 17
```

This allows offline installations to remain deterministic.

---

# 122. Definition Licensing

Reviewer must distinguish:

- open definitions;
- standards-derived data;
- user-provided data;
- community data;
- proprietary commercial databases.

Do not recommend bundling data without redistribution rights.

---

# 123. Standards Licensing Caveat

Some automotive standards are copyrighted/paid standards.

Implementation may interoperate with protocols without redistributing standards text.

Reviewer should flag copied standards text/code if present.

Do not require the app to embed standards documents.

---

# 124. Service-Function Boundary

Not every diagnostic routine belongs in the convenience feature system.

Future categories:

```text
diagnostic read
service reset
basic setting
calibration
convenience coding
retrofit coding
safety-critical routine
firmware update
```

Policy must distinguish them.

---

# 125. Current Safety Boundary

Current build should be stricter than future v1:

```text
READ ONLY
```

A future capability being theoretically safe does not justify enabling it now.

---

# 126. Review for Shadow Write Paths

Search:

- tests;
- dev tools;
- debug menus;
- CLI;
- scripts;
- simulator;
- RPC;
- serial helpers.

A debug utility that can transmit can defeat the product boundary even if UI cannot.

If such tool exists, determine reachability and classification.

---

# 127. Scripts Audit

Review `scripts/` for:

- shell injection;
- hardcoded device paths;
- writes;
- firmware flashing;
- unsafe defaults;
- dependency installation mutation.

Development scripts are part of the system.

---

# 128. Raw CAN Console

Master spec allows a future developer CAN monitor.

For current phase:

- receive is fine;
- transmit must not exist or must be unreachable.

A console with arbitrary `send` is contrary to current safety model.

---

# 129. Future Developer Mode

Developer mode must not bypass immutable policy.

Reviewer should confirm architecture does not equate:

`developer = unrestricted`.

---

# 130. Friend-Car Safety

When another vehicle is attached:

- Maya recipes must never appear executable;
- vehicle profile mismatch should invalidate approval;
- module addresses alone are insufficient identity.

This is a future critical test.

---

# 131. Capability Discovery UX

Future app should show something like:

```text
Vehicle detected
Generic OBD: Available
Manufacturer pack: Not installed
Advanced coding: Unavailable
```

This is better than guessing.

---

# 132. Evidence Confidence

Agent confidence is advisory.

Executable compatibility should come from deterministic matching.

Reviewer should flag if high LLM confidence can raise a feature to executable.

---

# 133. Source Count Fallacy

Ten forum posts do not outweigh one exact module mismatch.

Review future evidence score design for qualitative matching, not vote count.

---

# 134. Community Feature Recipes

If community recipes are later imported:

- default to non-executable;
- validate schema;
- validate risk class;
- validate ECU match;
- run simulator;
- owner review;
- provenance.

Do not auto-run because recipe is signed by a community author.

---

# 135. Future Pack Signing

A signature can prove publisher identity.

It does not prove automotive correctness.

Do not treat signed = safe.

---

# 136. Fault Clearing

Future DTC clearing is a write-like operation.

It destroys diagnostic evidence.

Policy should require explicit approval and pre-clear capture.

Reviewer should ensure action taxonomy can represent this.

---

# 137. Service Resets

Service reset should not be conflated with generic convenience coding.

It changes maintenance state and should have:

- current state;
- new state;
- owner intent;
- verification.

---

# 138. Firmware Flashing

Explicitly outside current app scope.

Reviewer should flag any firmware-flash functionality introduced by Grok.

P0/P1 depending on reachability.

---

# 139. Immobilizer / Keys

Explicitly outside current scope.

No key programming.

No immobilizer bypass.

No security-access cracking subsystem.

---

# 140. Odometer / Identity

No odometer manipulation.

No VIN rewriting.

Reading is fine.

---

# 141. Powertrain Tuning

No engine maps.

No DSG maps.

No flash tuning.

Diagnostics only.

---

# 142. Safety-Critical Control

No arbitrary writes to:

- airbag;
- ABS/ESC;
- steering safety parameters;
- braking calibration.

Reading diagnostics remains part of long-term vision.

---

# 143. Grok Dependency Choices

Reviewer must identify any new dependency Grok introduced and answer:

1. Why is it needed?
2. Is license compatible?
3. Is it maintained?
4. Does it add networking?
5. Does it add unsafe code?
6. Does it duplicate existing capability?
7. Is it pinned?
8. Can it be removed without architectural damage?

---

# 144. Avoid Dependency Bloat

Phase 0 should not need a large automotive stack.

A small typed core is preferable.

Reviewer should flag premature dependency accumulation.

---

# 145. `automotive_diag` Use

Current permissive reference:

`oxibus/automotive_diag`

It provides diagnostic protocol definitions and is currently MIT OR Apache-2.0.

If used, review:

- exact version;
- enabled features;
- what it does vs what Maya implements itself.

Do not assume it provides transport/hardware/database semantics beyond its actual scope.

---

# 146. `ecu_diagnostics` Use

Current upstream repository reports GPL-3.0.

If present as a dependency or copied modern code:

- flag licensing review;
- determine whether code came from pre-license-change permissive history or current GPL code;
- require provenance.

Do not infer from crate name alone.

---

# 147. Mainline CandleLight Caveat

As of current review research, `candle-usb/candleLight_fw` states STM32G431-based CANable-MKS 2.0 is not supported by mainline firmware.

A third-party 2025/2026 project claims STM32G431 support.

Current decision to stay with stock SLCAN for bring-up remains reasonable.

Reviewer should not confuse:

```text
mainline support
with
third-party firmware existence
```

---

# 148. Internet Research References

Useful references to verify during audit:

## CANable

- https://canable.io/getting-started.html
- https://github.com/makerbase-mks/CANable-MKS
- https://github.com/candle-usb/candleLight_fw

## SLCAN

- https://python-can.readthedocs.io/en/stable/interfaces/slcan.html

## Rust diagnostics

- https://github.com/oxibus/automotive_diag
- https://github.com/rnd-ash/ecu_diagnostics

## VAG diagnostics architecture

- https://github.com/bri3d/mcd-diag-rs

## OBDeleven feature model

- https://support.obdeleven.com/en/articles/5603309-does-obdeleven-support-my-vehicle
- https://support.obdeleven.com/en/articles/10053429-volkswagen-group-features-in-the-obdeleven-app
- https://support.obdeleven.com/en/articles/5605415-what-are-one-click-apps-and-how-to-use-them
- https://obdeleven.com/features/adaptation

These are review sources, not dependencies.

---

# 149. Final Compliance Matrix

The final report must include a table:

| Area | Status | Severity if failed | Evidence | Notes |
|---|---|---:|---|---|
| Read-only Phase 0 | | P0 | | |
| AI cannot transmit | | P0 | | |
| Policy fails closed | | P0 | | |
| RPC typed/versionable | | P1/P2 | | |
| SQLite migration sound | | P1 | | |
| Replay architecture sound | | P1/P2 | | |
| SLCAN parser robust | | P1 | | |
| Adapter abstraction sound | | P2 | | |
| Offline core | | P1/P2 | | |
| Optional online boundary | | P2 | | |
| Multi-vehicle schema ready | | P2 | | |
| Generic OBD separable | | P2 | | |
| VAG pack boundary | | P2 | | |
| Feature recipe boundary | | P2 | | |
| Dependency licenses | | P0/P1 | | |
| Tests meaningful | | P1/P2 | | |
| SwiftUI boundary clean | | P2 | | |
| Grok scope compliance | | P1/P2 | | |

---

# 150. Final Report Opening

Start the report with:

```text
Verdict:
Phase 1 Gate:
Repository Integrity:
Critical Findings:
High-Priority Findings:
Confidence:
```

Example:

```text
Verdict: PASS WITH CONDITIONS
Phase 1 Gate: GO AFTER 2 P1 FIXES
Repository Integrity: unchanged during review
Critical Findings: 0
High-Priority Findings: 2
Confidence: HIGH
```

Do not manufacture a PASS.

---

# 151. Top-Findings Table

Then provide:

| ID | Sev | Area | Finding | Phase impact |
|---|---:|---|---|---|

Sort:

```text
P0
P1
P2
P3
P4
```

Within severity sort by architectural impact.

---

# 152. Grok Delta Section

Required table:

| Grok claim/change | Verified? | Evidence | Concern |
|---|---|---|---|

If no identifiable Grok diff exists, state that and review the current repository state only.

---

# 153. Offline Readiness Section

Must answer explicitly:

1. Can the app currently start offline?
2. Is any runtime network dependency present?
3. Can simulator/replay work offline?
4. Is the design ready for offline knowledge packs?
5. Is any essential meaning currently fetched remotely?
6. Does optional online research have a clean future boundary?
7. What must be bundled for Maya to remain useful for years without internet?

---

# 154. Multi-Vehicle Readiness Section

Must answer:

1. Is `vehicle_id` structural or cosmetic?
2. Can another car have isolated history?
3. Is generic OBD separable from VAG?
4. Is adapter capability explicit?
5. Does missing OEM knowledge degrade gracefully?
6. Would adding BMW/Toyota later require rewriting the core?
7. Is current architecture overgeneralized?

---

# 155. Feature-Support Section

Must answer:

1. Can the architecture support VAG long coding/adaptation eventually?
2. Can feature definitions live offline?
3. Can a recipe match exact ECU identity?
4. Can it represent hardware prerequisites?
5. Can it represent "not supported" vs "definitions missing"?
6. Does anything imply all OBDeleven features become automatic?
7. Are known Maya convenience feature ideas representable?
8. Are hardware-dependent ADAS features clearly separated?

---

# 156. Missing Evidence Section

List anything you could not verify because of:

- no CANable;
- no full Xcode;
- no car connection;
- missing Grok transcript;
- missing service documents;
- no network;
- no exact commit attribution.

Do not turn missing evidence into a defect.

---

# 157. Recommended Patch Queue

Provide recommendations only.

Format:

```text
Patch Set 1 — P0/P1
- Finding IDs

Patch Set 2 — Phase 1 hardening
- Finding IDs

Patch Set 3 — Offline/scalability architecture
- Finding IDs

Patch Set 4 — UX/maintainability
- Finding IDs
```

Do not write patch content.

---

# 158. Reviewer Self-Check

Before submitting the report, answer internally:

- Did I accidentally implement anything?
- Did I confuse future scope with Phase 0?
- Did I verify claims instead of trusting README?
- Did I inspect negative tests?
- Did I look for shadow transmit paths?
- Did I inspect dependency licenses?
- Did I assess offline runtime?
- Did I assess cross-car architecture?
- Did I distinguish CAN transport from OEM semantic knowledge?
- Did I distinguish coding-only features from hardware-dependent features?
- Did I preserve repository state?

---

# 159. Final Line

End the report with exactly one of:

```text
PHASE 1 GATE: GO
```

```text
PHASE 1 GATE: GO AFTER REQUIRED FIXES
```

```text
PHASE 1 GATE: NO-GO
```

Then list the required finding IDs if the verdict is not GO.

---

# 160. Owner's Intended Product Philosophy

Use this to resolve ambiguous design choices:

- Maya is the primary car and should receive the deepest support.
- The product should remain useful even with no internet connection.
- AI is optional intelligence, not a runtime dependency.
- Another modern car should get useful basic diagnostics if the hardware/protocol is supported.
- OEM-level advanced capability comes from installable definition/feature packs.
- Internet research can discover new knowledge, but knowledge must become local, structured and reviewable before it is trusted.
- The app should remain native, fast and Apple-like.
- The owner wants maximum visibility and control.
- The app must never make an invisible vehicle change.
- No current work should jump ahead to hidden-feature coding before the read-only foundation is proven.

---

# 161. Reviewer Summary of the Intended System

The architectural target can be summarized as:

```text
                        OPTIONAL INTERNET
                              │
                       Research Bridge
                              │
                       evidence/proposal
                              ▼
┌───────────────────────────────────────────────────┐
│                    MAYA.APP                       │
│                                                   │
│  SwiftUI UI                                       │
│      │                                            │
│      ▼                                            │
│  typed local RPC                                  │
│      │                                            │
│      ▼                                            │
│  Rust Core                                        │
│  ├── Policy                                       │
│  ├── Vehicle Registry                             │
│  ├── Diagnostics                                  │
│  ├── Health                                       │
│  ├── Storage                                      │
│  ├── Knowledge Packs                              │
│  ├── Feature Recipes                              │
│  └── Adapter Abstraction                          │
│           │                                       │
│           ▼                                       │
│        SLCAN                                      │
│           │                                       │
└───────────┼───────────────────────────────────────┘
            ▼
      MKS CANable V2
            │
            ▼
      Vehicle OBD/CAN
```

Core product use must remain operational when the optional internet side is absent.

---

# 162. Reviewer Bottom Line

The audit is successful only if it gives the owner enough evidence to answer:

> "Can I safely let the next coding agent continue to Phase 1, or is there something structurally wrong that should be corrected first?"

Do not optimize the report for politeness.

Optimize it for correctness, evidence, traceability and prevention of expensive architectural mistakes.
