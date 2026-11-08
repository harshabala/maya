# ADR-015 Controlled diagnostic communication

Status: **accepted** for Stage 1 (gate A, 2026-11-08). Each later gate needs its own owner sign-off in the gate log below.
Date: 2026-11-07
Requested by: the owner, who wants Maya to read from and eventually write to ECUs, in a controlled way, with evidence and multiple AI cross-checks.
Builds on: ADR-005 (append-only logs), ADR-006 (AI has no raw bus), ADR-007 (recipe-based writes), ADR-008 (immutable blocked categories), ADR-009 (untrusted evidence), ADR-010 (baseline before writes), ADR-012 (simulator mandatory).

## Decision in one paragraph

Maya may move from observing to asking ECUs questions, and later to making approved changes, **one stage at a time, and each stage opens only when its exit evidence exists and the owner signs it off**. Across every stage, three rules hold:

- The AI never produces bytes. It can only name an operation from a closed catalogue.
- Deterministic Rust code in the core builds, checks, sends and verifies every frame.
- Every request and response is recorded as evidence before anything is shown or acted on.

Writes additionally need unanimous agreement from independent AI reviewers, but those reviewers can only *block*. They can never approve on their own.

## 1. Who talks to whom

```mermaid
flowchart LR
    subgraph App["macOS app (SwiftUI)"]
        Owner["Owner<br/>approves · arms · stops"]
        UI["Maya UI"]
    end
    subgraph AIPlane["Intelligence plane (no bus access)"]
        Maya["Ask Maya / planner"]
        Reviewers["Independent reviewers<br/>(2+ models, different vendors)"]
    end
    subgraph Core["maya-core (Rust, deterministic)"]
        Catalogue["Operation catalogue<br/>(from signed vehicle pack)"]
        Policy["Policy engine<br/>(risk class, stage gate)"]
        Builder["Request builder<br/>typed → bytes → re-parsed"]
        Guard["Transport guard<br/>rate · timeouts · kill switch"]
        Validator["Response validator"]
        Log[("Evidence log<br/>hash-chained, tx + rx")]
    end
    subgraph Car["Vehicle"]
        Adapter["CANable (SLCAN)"]
        ECU["ECUs via gateway"]
    end

    Maya -- "ActionPlan (operation IDs only)" --> Policy
    Reviewers -- "verdicts (can only block)" --> Policy
    Catalogue --> Policy
    Owner -- "arm session · approve plan" --> Policy
    Policy -- "allowed operation" --> Builder
    Builder --> Guard --> Adapter --> ECU
    ECU --> Adapter --> Validator
    Builder -. "every tx" .-> Log
    Validator -. "every rx" .-> Log
    Validator -- "Readings with provenance" --> UI
    Log -- "evidence (read-only)" --> Maya
    Owner -- "kill switch (always live)" --> Guard
```

**The one-way rule.** Arrows into the bus start only at the policy engine. The AI plane has no edge to the builder, guard or adapter, and no RPC method gives it one (ADR-006 stays in force). The AI reads evidence *out* of the log. It never writes into the transmit path.

## 2. The controls

Each control is independent, so one failure is caught by the next (defence in depth). In the table, "Test" is how the control is proven before it is trusted.

| # | Control | What it prevents | Test |
|---|---|---|---|
| C1 | **Capability by compilation.** Transmit code lives in one crate (`maya-diag`) behind a stage feature: `diag-sim` (simulator only), then `diag-read`, then `diag-service`, then `diag-coding`. The existing `transmit` tripwire stays as the "anything else" catch-all. | A build that can do more than its stage allows | CI builds each stage. `cargo check` with a higher feature than the accepted stage must fail. A source scan proves only `maya-diag` touches frame writes. |
| C2 | **Closed operation catalogue.** Every sendable request is a catalogue entry: ECU address, service, sub-function or DID, expected response shape, risk class, minimum stage. Entries come from the signed vehicle pack, not from AI text. | Hallucinated DIDs, free-form bytes, AI-invented requests | Building a request that is not in the catalogue is a type error. A property test checks every entry's risk class against ADR-008. |
| C3 | **Build, then re-parse.** The builder makes bytes from a typed request, then a separate decoder re-reads those bytes and checks the service, risk class and target before the guard accepts them. | Encoding bugs that turn a read into a write | Fuzz both directions. Every write-class service ID (the SAFETY.md list) must be rejected in read stages, byte by byte. |
| C4 | **Transport guard.** One outstanding request per ECU, at most 10 requests/s overall, and a stop if bus load rises above a set ceiling. UDS P2/P2* timeouts are enforced. NRC 0x78 ("response pending") is accepted at most N times. Functional (broadcast) addressing is allowed only for OBD read modes. | Flooding, retry storms, stuck sessions, waking every ECU at once | Simulator scenarios for each timing rule, plus tests where the simulated ECU never answers, answers twice, or answers late. |
| C5 | **Arming and kill switch.** Diagnostics is armed per session by the owner: it expires after 15 minutes and on quit, sleep or adapter unplug. The kill switch (one key, always visible) stops the guard immediately. A crash leaves nothing armed, and ECUs drop back to the default session by themselves when Tester Present stops. | Forgotten live sessions, runaway loops | Integration test: kill mid-transfer means zero frames after the stop timestamp. Restarting the app starts unarmed. |
| C6 | **Preconditions, checked from live data.** Before each operation, re-check: vehicle stationary, ignition state, battery voltage above a floor (writes require a maintainer), confirmed bitrate, exact ECU identity (part number, software version). Checked again right before sending, not only at planning time. | Time-of-check/time-of-use gaps, writes on a sagging battery, a module swapped between planning and running | Simulator flips a precondition between plan and send. The send must not happen. |
| C7 | **Response validation.** A response must echo the request (service + 0x40, same DID), come from the expected response ID, and have the length and format the catalogue defines. Anything else is logged as "unexplained" and never turned into a Reading. Adapter echo and other testers' traffic are ignored. | Misattributed answers, stale or late frames, spoofed or garbled data | Simulator injects mismatched, late, truncated and foreign frames. None of them may become a Reading. |
| C8 | **Evidence log.** Every tx and rx frame, every policy decision and every owner approval goes into an append-only, hash-chained log *before* the result is used. This extends ADR-005: diagnostic sessions get their own log kind that may contain tx, while observer logs stay rx-only. | Untraceable actions, after-the-fact edits | Tampering with any entry breaks the chain verification (`log.verify`). |
| C9 | **Owner approval with a diff.** A write is shown as *current value → new value*, with the backup location, readback check and rollback step, before one explicit approval. Approval is for that plan hash only and expires. | Blanket approvals, approving something different from what runs | The executor refuses any plan whose hash differs from the approved one. |
| C10 | **Independent AI cross-validation** (§4). Reviewers: **Claude** and **Gemini** (via the Google AI Studio API). | One model's mistake becoming an action | The comparator is deterministic code, with tests for disagreement, missing citations and "unsure". |
| C11 | **Predict before act.** Before any request, the core states the exact expected response (service, shape, length) and a confidence with its basis. Confidence is a Beta–Bernoulli estimate: the catalogue entry's evidence tier sets a prior worth 4 observations (Standard 75 %, VendorDocumented 60 %, Community 40 %, Unverified 20 %), and every real outcome on this car updates it. A request runs only at or above its threshold: 60 % for reads, 75 % for entering the extended session, and (at Stage 5) 90 % for writes **plus** owner approval. After the reply, the actual result is compared with the prediction. Any mismatch halts the session until the owner reviews it, and is recorded as evidence that lowers future confidence. | Acting on guesses; repeating a request that surprised us | `predict.rs` unit tests. Logic-hunt tests show that a mismatch halts and that halts need acknowledgement. |

## 3. Stages and gates

You only move up when the previous stage's exit evidence exists, and every gate is an explicit owner decision, recorded in this ADR's log section.

```mermaid
flowchart TB
    S0["Stage 0 · Observer<br/>passive CAN only<br/>(today)"]
    S1["Stage 1 · Simulated diagnostics<br/>full UDS stack against a simulated ECU<br/>physically unable to reach the adapter"]
    S2["Stage 2 · Dry run on the real car<br/>listen-only; build the exact frames,<br/>show them, never send"]
    S3["Stage 3 · Read-only transmit<br/>catalogue reads, one ECU at a time,<br/>owner-armed sessions"]
    S4["Stage 4 · Service operations<br/>clear DTCs after a snapshot,<br/>known routines only"]
    S5["Stage 5 · Convenience coding<br/>recipes with backup, diff, AI quorum,<br/>approval, readback, rollback"]
    X["Never: ADR-008 categories<br/>safety-critical · powertrain · flash ·<br/>immobilizer · odometer · emissions · security bypass"]

    S0 -- "gate A" --> S1 -- "gate B" --> S2 -- "gate C" --> S3 -- "gate D" --> S4 -- "gate E" --> S5
    S5 -. "no gate exists" .-> X
```

| Stage | Allowed | Exit evidence for the next gate |
|---|---|---|
| **1 Simulated** | ISO-TP and the UDS client against `maya-simulator` only. The transport trait has no real-adapter implementation in this build. | Property tests and fuzzing of ISO-TP framing. Every NRC handled. Timeout, late-frame and foreign-frame scenarios pass. The "logic hunt" in §5 closed item by item. Two independent AI reviews of the code with no open findings. Owner reviews the transcript format. |
| **2 Dry run** | Listen-only on the real car. Maya confirms the bitrate passively, then shows exactly which frames *would* be sent and to which IDs, and checks them against the gateway's observed addressing. | The planned frames match the catalogue and the observed bus. No collisions with IDs already in use. The owner reads one full dry-run transcript. |
| **3 Read-only** | Catalogue reads only. Start with the gateway's identification DIDs, then one ECU per session. The extended session is allowed where a catalogue read requires it **and** its C11 confidence is at least 75 %. No security access (0x27), ever. Car stationary, maintainer attached. Reads run without asking each time in an armed session once their confidence clears the threshold. | A set number of sessions (proposed: 10) with zero unexplained frames, zero guard trips not caused by the owner, and every Reading traceable to a logged response. |
| **4 Service** | Clear DTCs with approval, and only after the DTCs and freeze frames are saved. Routines only where the pack defines preconditions and expected results. | Every cleared DTC has a saved snapshot. Routines were verified in the simulator first. |
| **5 Coding** | Only recipes (ADR-007) that passed the simulator (ADR-012), with an immutable baseline taken (ADR-010), an exact ECU match, and the full write transaction (§4). | Not applicable: this is the last stage. |

## 4. The write transaction, with AI cross-validation

```mermaid
sequenceDiagram
    autonumber
    participant O as Owner
    participant P as Planner (AI)
    participant R as Reviewers (2+ AI, different vendors)
    participant C as Core policy + comparator
    participant E as ECU
    P->>C: ActionPlan(recipe id, ECU match, evidence ids)
    C->>E: Pre-read current value + identity
    E-->>C: Response (logged)
    C->>C: Backup, check preconditions, compute diff, simulate recipe
    C->>R: Frozen bundle: recipe, pre-read, identity, evidence, diff
    R-->>C: Structured verdicts (approve / block / unsure, with cited evidence)
    C->>C: Comparator: unanimous approve + every claim cites the bundle, else BLOCK
    C->>O: Diff, backup, verification, rollback, reviewer verdicts
    O->>C: Approve this plan hash
    C->>C: Re-check preconditions (C6)
    C->>E: Write (logged)
    C->>E: Readback (logged)
    alt readback matches
        C->>O: Done, with evidence
    else mismatch or timeout
        C->>E: Roll back to the backed-up value (logged)
        C->>O: Rolled back, with evidence
    end
```

**Cross-validation rules:**

1. **Same frozen input.** Every reviewer gets an identical, hashed bundle, and nothing else. Source evidence inside it is data, not instructions (ADR-009).
2. **Independence.** At least two models from different vendors. Each answers alone and never sees another's verdict.
3. **Structured output.** A verdict is `approve`, `block` or `unsure`, plus claims that each cite a bundle item. A claim without a citation counts as `unsure`.
4. **Unanimity to proceed.** Any `block` or `unsure`, or any reviewer that is missing or times out, blocks the plan.
5. **AI can only subtract.** Reviewers cannot lower a risk class, add operations, edit the recipe or skip owner approval. A unanimous approve only makes the plan *eligible* to be shown to the owner.
6. **The deterministic checks decide first.** Catalogue, policy, preconditions and the simulator all run before any AI is asked. AI review is an extra lock on top of them, never a replacement.

## 5. The logic hunt: what Stage 1 must prove cannot happen

Each item gets a simulator scenario and a test before gate B.

- **Wrong answer to the right question.** A late response to request N arrives during request N+1. Fix: one outstanding request per ECU, plus an echo check (C7).
- **Endless "response pending".** An ECU answers 0x7F 0x78 forever. Fix: a cap on pending responses and on total time (C4).
- **A session left open.** The app crashes while Tester Present is running. Fix: S3 timeouts and nothing persistently armed (C5). Confirm the ECU falls back to the default session.
- **Broadcast surprise.** A request meant for one ECU goes to the functional ID and every module answers. Fix: physical addressing only, outside the OBD read modes (C4).
- **Bitrate guess.** Sending at the wrong rate floods the bus with error frames. Fix: send only at a passively confirmed rate (master spec §9.3, Stage 2).
- **Retry amplification.** Timeouts trigger retries that add bus load and cause more timeouts. Fix: bounded retries with backoff and the bus-load ceiling (C4).
- **Partial write.** Power dips mid-write. Fix: the battery floor, the readback check, and rollback from the backup taken just before (C6, §4).
- **Cached readback.** The ECU reports the old value from cache. Fix: read back in a fresh request and compare with the target, *and* with the backup to confirm a change happened.
- **Stale backup.** Rollback restores a value from a different session. Fix: the backup is bound to the plan hash and the pre-read in the same armed session.
- **Identity drift.** The ECU was identified, then the ignition was cycled or the module swapped. Fix: re-identify immediately before writing (C6).
- **Echo mistaken for an answer.** The adapter's own tx echo, or another tester's traffic, is read as the ECU's reply. Fix: response-ID and direction checks (C7).
- **Hallucinated operation.** The AI names a DID that sounds plausible but isn't real. Fix: it isn't in the catalogue, so it can't be built (C2).
- **Unit or scale error.** The value is right but its scaling is wrong. Fix: the catalogue defines scaling, there are tests per definition, and every Reading shows its raw bytes in the Inspector.
- **Approval drift.** The plan changes after the owner approved it. Fix: the executor checks the plan hash (C9).

## 6. What changes when this is accepted

- **SAFETY.md:** it gains a "stages" section. The `transmit` tripwire stays. The stage features replace "no transmit path" only for the stage the owner has accepted.
- **ADR-005:** amended so diagnostic session logs may contain tx entries, while observer logs remain rx-only.
- **First implementation work:** Stage 1 only — `maya-diag` with `diag-sim`, an ISO-TP and UDS simulator in `maya-simulator`, the catalogue format, and the §5 scenarios. No real-adapter transport exists in that build.

## 7. Owner decisions and open questions

Decided 2026-11-08:
- **Reviewers (C10):** Claude and Gemini, via the Google AI Studio API.
- **Extended session:** allowed in Stage 3 where a catalogue entry needs it and C11 confidence is at least 75 %.
- **Direction:** Maya should be able to act, not only observe, with each action simulated first and run only with an evidence-backed confidence (C11).

Still open:
1. **Stage 3 numbers.** Are 10 clean sessions, ≤10 requests/s and a 15-minute arming window right?
2. **Catalogue source.** Where do DID and coding definitions come from (an owner-supplied export, community data, hand-written entries)? How is each one verified before it is signed into the pack?

## 8. Stage 1 as built

- **Crate:** `core/crates/maya-diag`.
- **ISO-TP:** `isotp.rs`.
- **UDS:** `uds.rs`, a closed read-only `Request` enum plus an independent re-parse.
- **Catalogue:** `catalogue.rs`, holding `CURRENT_STAGE = Simulated`.
- **Prediction:** `predict.rs`.
- **Evidence chain:** `evidence.rs`.
- **Guarded client:** `client.rs`.
- **Scripted simulator:** `sim.rs`, the only `DiagTransport`.
- **Logic hunt:** `tests/logic_hunt.rs`, one scenario per §5 read hazard.
- **Departure from C1 as written:** Stage 1 is enforced by *dependency allowlist* rather than a cargo feature. `maya-policy/tests/no_transmit_path.rs` proves four things: maya-diag depends only on `sha2` and `thiserror`; nothing else depends on maya-diag; exactly one `DiagTransport` exists, and it is the simulator; and `CURRENT_STAGE` is `Simulated`. Stage features arrive with Stage 3, when a real transport exists to gate.

## Gate log

| Gate | Date | Decision | Evidence |
|---|---|---|---|
| A (0→1) | 2026-11-08 | Accepted by the owner: "The system must be able to talk to each other, but in a safe way, where the system safely simulates what is the expected outcome, what is the evidence or percentage probability that that is the action the ECU will execute, and then it should do that. … whichever option does that, you enable that to happen." | §8. 39 maya-diag tests, 4 new tripwires in `no_transmit_path.rs`, each shown to fail when its rule is broken. |
| A amendment | 2026-11-08 | Owner: "Show it in the app". The daemon may depend on maya-diag through `lab` and `evidence` only, exposing `diag.scenarios` and `diag.simulate`. Both are simulator-only; no parameter can select a real transport. | `only_the_daemon_uses_maya_diag_and_only_its_simulator_lab`, shown to fail when the daemon reaches `maya_diag::client`. Daemon and Swift end-to-end tests. Diagnostics screen in the app. |
| Prep for B | 2026-11-08 | Car at the service centre; the owner said "proceed accordingly". Built the Stage 2 *analysis* only, over recordings: `maya-diag::dryrun`, the daemon RPC `diag.dry_run`, and a dry-run view on the Diagnostics screen. Its checks are: bitrate confirmed, bus awake, no other tester in 0x700–0x7FF, request ID free, reply ID quiet, load headroom under 40 %, and confidence over the bar. A replay never confirms the bitrate, so nothing is ready until a live listen-only capture. Gate B itself (running this on the car) is still the owner's decision. | `dryrun.rs` unit tests, daemon and Swift end-to-end tests on the new synthetic recordings `mqb-traffic.jsonl` and `mqb-with-tester.jsonl` (`scripts/make_traffic_fixtures.py`). |
| C10 groundwork | 2026-11-08 | The owner said "proceed" with the car still away. Built the deterministic reviewer comparator: `maya-diag::review`, the `contracts/review-verdict.schema.json` contract, and `docs/agents/reviewer-instructions.md`. No model is called yet; connecting Claude and Gemini needs the owner's API keys and runs in the app, because the core makes no network calls. | 10 adversarial tests in `review.rs`: unanimity, missing, doubled and unexpected vendors, stale bundle, uncited and invented citations, deterministic checks first, every reason reported. |
| B (1→2) | | | |
