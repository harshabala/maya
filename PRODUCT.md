# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

Maya is a native macOS app (SwiftUI, macOS 14+). `ios` is recorded because Impeccable's platform values are web, ios, android and adaptive, and Apple's Human Interface Guidelines are the design language Maya renders. Rules specific to iPhone (tab bars, 44 pt touch targets, safe areas) do not apply to a pointer-driven Mac app.

## Users

- **Primary: the owner.** The owner and diagnostician of one car: a 2018 Škoda Octavia L&K 1.8 TSI with a 7-speed DSG (Octavia III, 5E, MQB), named Maya. They use it at home, in the garage or on a bench, before a trip, and to review logged drives. The job: understand what the car is doing and whether it is well, from evidence rather than guesses, and eventually make small, controlled, approved changes.
- **Later: other owners of their own cars.** The app is meant to become universal. Support for other vehicles arrives as vehicle packs contributed by pull request, with the Octavia first.

## Product Purpose

Maya is a companion for one car that reads its bus, records what it hears, and explains its state honestly. Success means the owner can see, at a glance and with provenance, what the car is saying and what cannot be known yet, and can move toward reading diagnostics and making approved changes without ever risking the car.

## Positioning

A single-car companion where the car itself speaks ("Ask Maya"), built on safety that is enforced by the code rather than promised in the docs:

- **Receive-only today.** A compile-time tripwire stops any build that could transmit outside the stages the owner has opened.
- **Talking to ECUs opens stage by stage** (ADR-015). It goes from simulation, to a dry run on the car, to read-only requests, service operations, and finally convenience coding. Each gate is signed by the owner.
- **The AI never supplies bytes.** It can only name an operation from a closed catalogue. Deterministic Rust code builds, checks, sends and verifies every frame, and logs each one to a hash-chained evidence log before it is used.
- **Predict before act.** Every request is predicted first, with a confidence earned from evidence, and runs only above a threshold. A surprise halts the session.
- **Writes need the owner and two independent AIs.** A write always needs the owner's approval of the exact plan, plus unanimous, citation-backed review by two models from different vendors (Claude and Gemini), who can only block.
- **Some changes are never possible.** The ADR-008 categories are blocked permanently: safety-critical systems, powertrain calibration, firmware flashing, immobiliser or key, odometer or identity, emissions, and security bypass.

## Operating Context

- **Connection:** a MKS CANable V2.0 on stock SLCAN over USB-C, on the OBD-II port, in listen-only mode. Also offline replay of recorded `.jsonl` traces.
- **Bitrate:** 500 kbit/s is the expected rate on MQB diagnostic CAN, but it is assumed until a live listen-only capture confirms it. On MQB cars the gateway may keep that bus quiet when no tester is talking.
- **Architecture:** a native SwiftUI app that talks to the Rust `maya-daemon` core over local JSON-RPC (stdio or a domain socket). The core makes no network calls.
- **Workflow:** work is verified locally with `./scripts/verify.sh`, merged into `develop`, and pushed as a backup. GitHub Actions cannot run on this account.

## Capabilities and Constraints

**Works today:**
- Passive capture and replay, per-ID CAN monitoring (rate, period, jitter, changed bytes), bus load and traffic statistics.
- A profile-based list of expected controllers.
- Stage 1 diagnostics against simulated ECUs: identification reads, fault codes, the extended session, and every hazard scenario.
- A Stage 2 dry-run analysis over recordings.

**Not yet:**
- **Decoded signals.** Battery voltage, temperatures, fault codes from the real car and the DSG's clutch data all need a vehicle signal pack. Until then they are shown as unavailable, with the reason.
- **A real assistant.** Ask Maya gives an honest placeholder reply; connecting Claude and Gemini needs the owner's API keys.
- **Recording from the app**, the 3D twin, backup and sync, maintenance, the library, trips and insights.

**Controllers expected from the profile, not yet confirmed on the bus:** 01 Engine, 02 Automatic transmission, 03 ABS/brakes, 08 HVAC, 09 Central electronics, 16 Steering wheel, 17 Instruments, 19 CAN Gateway, 5F Information electronics. The live gateway installation list is authoritative once it can be read.

**Open decisions:**
- Stage 3 limits (proposed: 10 clean sessions, 10 requests a second, a 15-minute arming window).
- Where catalogue definitions come from, and how each is verified.
- Whether to raise the minimum to macOS 15 for the 3D twin.

## Brand Commitments

- **Name:** Maya, the car's own name. The app and brand stay Maya, and the assistant answers as the vehicle's nickname.
- **Mark:** the golden lotus (`#D4AF37`).
- **Voice:** calm, precise and honest. The car speaks in the first person only in conversation (the greeting, its status line, Ask Maya). Everything else is neutral and third person. A calm, time-aware greeting with the owner's name is allowed. No exclamation marks, no celebration, no marketing slogans, no "AI-powered".

## Evidence on Hand

- **Synthetic traces:** `fixtures/simulated/mqb-idle.jsonl`, `generic-obd-idle.jsonl`, `mqb-traffic.jsonl` and `mqb-with-tester.jsonl` (the last two from `scripts/make_traffic_fixtures.py`). They are MQB-shaped, not captures from Maya, and are not evidence about any ECU.
- **Vehicle profile and module map** in the core's seed data.
- **Decision records** in `docs/adrs/`, notably ADR-006 (AI has no raw bus), ADR-008 (permanently blocked categories) and ADR-015 (staged diagnostics).
- **Specifications:** `docs/PRD-maya-experience.md` and `docs/Maya_App_Master_Build_Spec.md`.
- **Absent:** no real capture from the car yet, no decoded signals, no confirmed controller identities or part numbers, and no real fault codes. None of these may be fabricated.

## Product Principles

1. **Safety is enforced by code.** No path to the bus exists beyond the stage the owner has signed. The AI only ever proposes, and deterministic code decides and acts.
2. **Honest data.** Every value carries its provenance. Something unknown is a dash with a reason, never a guess, a placeholder number or a simulated bar.
3. **Earned confidence.** Act only when the evidence clears the bar, check the result against the prediction, and stop on a surprise.
4. **The car speaks; the data doesn't perform.** Maya's own voice is reserved for Maya. Readings stay neutral, precise and traceable.
5. **One car, done properly, before many.** Build for this Octavia first; generalise through vehicle packs, not shortcuts.
