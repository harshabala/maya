# ADR-017 Digital twin and rehearsed requests (simulator only)

Status: accepted by the coordinator on the owner's instruction, 2026-11-16. No stage gate changes.
Builds on: ADR-007, ADR-008, ADR-010, ADR-012, ADR-015.

## Decision

- A **twin snapshot** (`contracts/twin/twin.schema.json`, version 1) holds a car's controller list, part and software numbers, coding, adaptation values and fault memory. Any field not read from the car is the string `unknown`.
- `maya-simulator` loads a snapshot into a `TwinState`. Reads and rehearsed writes run against it. A write changes the twin, is journalled, and `rollback_last` restores it exactly (and refuses if the channel moved on).
- The daemon keeps that state across restarts in `<data_dir>/twin/rehearsal.json` (mode 0600). It loads the file only when rolling the journal back restores the shipped snapshot exactly. A missing, corrupt, or dishonest file is ignored. The shipped snapshot is never written. This is still not a write to the car, and not evidence about the car.
- The only shipped snapshot is `fixtures/twin/placeholder-maya.twin.json`, built from the seed profile and nothing else. It says "Placeholder, not read from the car". Validation rejects a placeholder that states a value for a real controller.
- A **closed convenience catalogue** (`knowledge/catalogue/convenience.v1.json`) maps plain-language requests to operations by keyword groups. Matching is deterministic: no model, no provider call. No match means no plan.
- The catalogue entry for the comfort turn-signal blink count is `unverified`: its controller, channel and encoding are empty, with a `needs_source` note, because no source in the repository states them. The rehearsal uses a **synthetic stand-in** channel that exists only in the placeholder twin, labelled synthetic everywhere. Payload bytes are shown without a CAN ID because no real addressing exists.
- The flow refuses to produce frames for a real car from an unverified entry. There is no transport, and `maya-simulator` is pinned by a source-scan test to depend on nothing that reaches hardware.

## Not decided here

- The real controller, channel and encoding, and the real value range. These need a cited source and a Stage 3 read of the car.
- The first real twin snapshot (workstream 7).
