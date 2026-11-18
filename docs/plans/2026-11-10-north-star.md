# Maya: North Star and the road to 10/10

Written 2026-11-10 from a review of the code, the ADRs, `PRODUCT.md`, `docs/PRD-maya-experience.md`
and a conversation with the owner. This file replaces `2026-10-20-path-to-10.md` as the thing to
work from. That earlier plan scored engineering health (8/10). This one scores whether Maya does
its job.

Any coding agent can pick this up. Read "Rules for agents" first, then take the first workstream
whose "Done when" is not yet true.

## Why Maya exists (the owner's words, tidied)

The car is a 2018 Škoda Octavia 1.8 TSI with the 7-speed DSG. Its sensors are mostly indirect
(piezo knock sensors and the like), and the manufacturer sets alert thresholds very wide, so a
problem can grow for months before any warning light appears. The owner wants to catch problems
before they play out, using the best analysis available. The owner also wants to change comfort
settings by asking in plain language, and possibly tune the car in three or four years, without
ever putting the car at risk.

## North Star

**Maya tells the owner something true about the car that the dashboard would not have told them,
with the evidence attached, before it becomes a repair.**

Supporting measure for the write side: **a setting change asked for in plain language is carried
out correctly the first time, and can always be undone.**

## What 10/10 looks like: four scenarios

An agent may not claim a scenario until it has been demonstrated end to end. Scenarios 1 to 3 can
be fully demonstrated on recordings and the simulator before the car is available. Scenario 4 needs
the car.

1. **"Is my car well?"** The owner opens Maya after a drive. Home shows a short list of findings,
   each with a plain sentence ("Warm-idle fuel trim has risen 4 % over 3 weeks"), the signals
   behind it, the personal band it left, and the raw frames that prove it. Anything Maya cannot
   know says so and says why.
2. **"What can you see right now?"** One screen answers the observability question exactly: which
   controllers are present, which signals are decoded, how fresh each is, which are only available
   by request, and which stage is open. Nothing is shown as a value unless it was read.
3. **"Make the indicator blink five times instead of three."** The owner types this. Maya finds the
   matching catalogue operation, shows the current value, the proposed value, the exact frames, the
   predicted response, what could go wrong, and the rollback. It runs on the digital twin first.
   Only then does it ask for approval.
4. **The same change on the real car**, at Stage 5, with backup, AI quorum, owner approval,
   read-back verification and a tested rollback.

## The two planes (this must stay obvious in the product and the code)

| | Analysis plane | Action plane |
|---|---|---|
| Purpose | Understand the car | Change the car |
| Input | Recorded and live data, read-only | An owner request in plain language |
| AI role | Explain, name, prioritise findings. Never computes thresholds. | Picks an operation from a closed catalogue. Never supplies bytes. |
| Who builds frames | Nobody (Stage 0) or the Rust core for catalogue reads (Stage 3) | The Rust core only |
| Risk | None at Stage 0 to 2; low at Stage 3 | Real; gated by ADR-015 Stage 4 and 5 |
| Always visible in the UI | Which stage is open and what is being transmitted, if anything | The full plan, prediction, approval state and rollback |

The owner has confirmed the heavy safety model is wanted: staged gates, owner approval, two
independent AI reviewers who can only block, and the permanently blocked categories in ADR-008.
Do not lighten it. Make it legible instead.

## Where Maya is today (purpose score: 3/10)

True today:
- Passive capture and replay; per-ID statistics (rate, period, jitter, changed bytes); bus load.
- Stage 1: a full diagnostic stack against simulated ECUs, including hazard scenarios.
- Stage 2 analysis over recordings (`diag.dry_run`).
- Honesty pass: fabricated values removed; unknowns shown as unavailable with a reason.
- Hash-chained, append-only evidence log.

Missing:
- **No decoded signals.** No temperature, voltage, trim, clutch or knock value is shown from data.
- **No findings.** The personal-baseline engine in PRD §7 is not built.
- **No assistant.** "Ask Maya" is a placeholder.
- **No real-car data at all.** The adapter has never been plugged in. The car is at a service shop.
- **No digital twin of this car.** The simulator plays generic ECUs, not a snapshot of Maya.
- **No write path** outside the simulator, by design.
- The Documents checkout (`feat/p0-shell`, 19 uncommitted files) and this worktree (`develop`) have
  diverged.

## Workstreams, in order

### 0. One clean base
- Reconcile `feat/p0-shell` and its 19 uncommitted files with `develop`. Keep what is wanted,
  discard the rest with the owner's say-so, and leave one working tree.
- **Done when:** one checkout, `./scripts/verify.sh` green, `develop` on GitHub equals local.

### 1. Observability map (answers "what can we see?")
- Add one screen and one RPC that list every signal Maya knows about from the packs, with its
  state: `decoded live`, `decoded from recording`, `needs a read request (Stage 3)`, `not in pack`, and (owner decision 2026-11-16) a fifth, `defined, not seen in this capture`, for a broadcast signal a pack defines with no matching frame in the capture held.
- Show per signal: source frame or DID, update rate, last seen, sensor type (direct or inferred),
  and the pack entry that defines it.
- Show the open stage and a live count of transmitted frames (zero until Stage 3).
- **Done when:** on the bundled fixture, the screen lists every pack signal with a correct state,
  and a test fails if a signal is displayed with a value it did not read.
- **2026-11-16 done:** `observability.get_map` + Observability screen. Verified by `./scripts/verify.sh` (Rust, Swift, no-literals) including honesty tests in Rust (`honesty_audit_fails_when_a_signal_shows_a_value_it_did_not_read`) and Swift (`aValueNeverReachesTheScreenUnlessTheCoreReadIt`). On the bundled fixtures all three pack signals are `needs a read request (Stage 3)`; the rest are `not in pack`. Decoded states are exercised only by synthetic test packs. The screen was built and tested but not viewed visually.

### 2. Signal decoding from broadcast traffic
- Extend the `vag-mqb` pack with broadcast signal definitions and decode them in the core.
- Every definition carries its source and a verification state (`unverified` until confirmed
  against this car). Unverified signals are shown, clearly marked.
- **Done when:** replaying a recording yields named, unit-bearing time series, with golden tests.
- **Needs the owner:** a real recording from the car is the only way to verify definitions.

### 3. Findings engine (PRD §7; the heart of the North Star)
- New crate `maya-insight`: regime segmentation, personal bands (median, MAD, percentiles),
  expected-value residuals for coupled signals, drift detection (CUSUM/EWMA), and grouping of
  related anomalies into one finding.
- Findings have two levels (ADR-016): `watch` when first raised, `confirmed` once the drift persists 4 further trips, dropped otherwise.
- Deterministic and LLM-free. Personal bands only ever add "watch" or "drifting"; they never
  suppress a manufacturer fault.
- Build a synthetic-drift fixture generator so the engine can be proven before real data exists:
  inject a slow fuel-trim rise, a creeping clutch engagement point, a longer warm-up.
- **Done when:** each injected drift is detected within a stated number of trips, with zero
  findings on the unmodified fixtures, and each finding links to its evidence frames.
- **2026-11-16 done (engine only):** `maya-insight` with tests: each of three injected drifts (fuel trim +0.25 %/trip, clutch point +6 rpm/trip, warm-up +12 s/trip) is found within 12 trips of onset on 20 seeds each (baseline 25 trips); zero findings on 40 unmodified seeds (measured over 200 seeds: 1 false finding); evidence windows recompute. Not done: expected-value residual models for coupled signals, a t-digest (exact percentiles are used), wiring to RPC/app, and evidence links to raw frames (needs Workstream 2 decoding; evidence is trip and time windows). Drift magnitudes are my choice, not measured from the car.

### 4. Ask Maya (analysis plane only)
- Connect the assistant with the owner's keys. It receives findings, readings and library text,
  never the raw bus (ADR-006).
- Every sentence it says about the car must cite a finding ID or a reading. Uncited claims are
  rejected by the app, not just discouraged by the prompt.
- **Done when:** a question about a fixture finding gets a cited answer; a question about
  something unmeasured gets "I can't know that yet, because…"; an eval set of at least 20
  questions passes.
- **2026-11-18 done (gate only, no keys):** the provider protocol takes findings, readings and library text, never a frame (ADR-006). The app rejects a car sentence that does not cite a finding or an available reading in that context, a citation of an id that was not supplied, a number the citation does not contain, and a library citation used as a car claim. Tested only with a fake provider. Eval set of 25 questions passes, including things Maya cannot know. Not done: the owner's API keys, a live model, streaming, evidence chips. Not a new scoring point.

### 5. Digital twin of this car
- Define a twin snapshot: controller list, part and software numbers, coding, adaptation values,
  fault memory. It is the ADR-010 baseline, stored and versioned.
- Make `maya-simulator` load a twin snapshot so every read and write is rehearsed against this
  car's actual state, not a generic ECU.
- Until the car is read, ship a clearly labelled placeholder twin built from the profile.
- **Done when:** the simulator boots from a snapshot file, and a rehearsed write changes the twin
  and can be rolled back, with tests.
- **Needs the owner:** the first real snapshot requires Stage 3 on the car.
- **2026-11-16 done (placeholder, coordinator decision on the owner's instruction):** snapshot format (`contracts/twin/twin.schema.json`), `maya-simulator::twin`, one placeholder twin built only from the profile (everything unknown except one SYNTHETIC controller), journalled rehearsed writes with exact rollback, `twin.get`, `twin.rollback`, a Twin screen. Verified by Rust and Swift tests and `./scripts/verify.sh`. See ADR-017. The first real snapshot still needs Stage 3 on the car.

### 6. Plain-language request to rehearsed plan (action plane, simulator only)
- Catalogue entries for convenience settings, starting with the comfort turn-signal count.
  The controller, channel and encoding must be confirmed from a cited source and marked
  `unverified` until read from the car. Do not guess addresses or bytes.
- Flow: request → catalogue match (or an honest "no such operation") → current value → proposed
  value → frames → prediction → rehearsal on the twin → plan card.
- **Done when:** scenario 3 runs end to end against the twin, and a request with no catalogue match
  produces no plan at all.
- **2026-11-16 done on the twin (coordinator decision on the owner's instruction):** `plan.rehearse` and a plan card (matched and no-match cases). Matching is deterministic keywords; no AI call. The blink-count entry is `unverified` with empty addressing and a `needs_source` note, and uses a SYNTHETIC stand-in channel; frames for a real car are refused. Scenario 3 is therefore demonstrated against a synthetic stand-in, not the car. Needs a cited source for the real controller, channel, encoding and range.
- **2026-11-18 done (persistence only):** the daemon writes the rehearsal and its journal to `<data_dir>/twin/rehearsal.json` and reloads it on the next start. A file loads only if rolling the journal back restores the shipped snapshot; otherwise it is ignored. Verified by `rehearsal_survives_a_daemon_restart_and_rollback_does_too` and `a_corrupt_or_dishonest_rehearsal_file_is_ignored`. The shipped fixture is not modified. Not a new scoring point.

### 7. Real-car bring-up (owner present, never automated)
- Stage 2 dry run on the car, then Stage 3 reads, each with its gate signed in ADR-015.
- First real snapshot becomes twin v1. Pack definitions move from `unverified` to `verified`.
- **Done when:** scenarios 1 and 2 are true on the real car.

### 8. Stage 4 and 5 on the car
- Only after workstream 7 and the gate criteria in ADR-015. Scenario 4 is the finish line.

### 9. Feel
- Motion, hover, loading and empty states per `DESIGN.md` and `docs/UI_SPEC.md`. Every value is
  clickable through to its evidence. The stage indicator and the transmit counter are always on
  screen.
- **Done when:** a screen recording of scenarios 1 to 3 has been reviewed and accepted by the owner.
- **2026-11-18 done (footer only):** the always-on footer names the open stage and frames sent when `observability.get_map` has been read, and says "not read" otherwise. Not read is not Stage 1 and not zero. Disconnect clears the map. Not done: an owner-accepted recording of scenarios 1 to 3. Not a new scoring point.

## Rules for agents

- The safety documents (`SAFETY.md`, ADR-006, 007, 008, 010, 015) win over this file. If they
  conflict, stop and ask.
- Never add a transmit path outside the stage that is open. Never weaken the tripwire or the
  dependency allowlist test to make something pass.
- Never show a value that was not read. `scripts/check_no_literals.sh` stays in `verify.sh`.
- Never invent a controller address, DID, adaptation channel or coding byte. Cite a source and mark
  it `unverified`.
- `./scripts/verify.sh` must be green before every commit. GitHub Actions cannot run on this
  account; local verification is the gate.
- Work in one worktree on a branch off `develop`. Record what was done in `CHANGELOG.md` and tick
  the workstream here.
- A scenario is claimed only with a demonstration: a test, plus a screenshot or recording.

## Needs the owner

- Order the CANable adapter once the car is back; be present for every real-car session.
- API keys for the assistant and the two reviewer models.
- Export the car's fault history from the "Cars/Maya" chat project into `docs/history/` so the
  findings engine and the assistant can use it. Agents cannot read that chat.
- Sign each ADR-015 gate.
- Decide the three open questions in ADR-015 §7 (Stage 3 limits, catalogue sources, macOS minimum).

## Scoring

Score purpose, not hygiene. One point per item, ten in all:
scenarios 1, 2 and 3 on recordings and the twin (3); scenarios 1 and 2 on the real car (2);
scenario 4 (1); a finding that proved right in real life (1); zero fabricated values (1);
safety gates intact and signed (1); owner accepts the feel (1).

Today: 3 (no fabricated values, gates intact, and partial credit for the Stage 1 and 2 groundwork).
