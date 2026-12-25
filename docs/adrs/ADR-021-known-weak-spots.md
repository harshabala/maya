# ADR-021 Known weak spots, and drills that score the watch

Status: accepted (owner asked for issues to be caught as early as possible, and approved this plan, 2026-12-25)
Builds on: ADR-016, ADR-018.

## Context

The detector says that a signal drifted. It does not say which failure that is the first sign of, how early it would notice one, or how often it is wrong. This engine and gearbox have known slow failures, so Maya can look for those by name.

## Decision

- **Four weak spots**, each with one early sign: gearbox pressure loss (shorter time between pump starts), clutch wear (longer travel to grip), timing chain stretch (camshaft further behind the crankshaft), and a coolant leak (falling cold level in the tank).
- **Direction counts.** A drift the other way is not that failure.
- **Weather is taken out.** Whole-trip numbers are corrected by outside temperature. The size of the effect is read from the change between one trip and the next, where slow wear does not show, using only what was known by then. This settles the season limit in ADR-018 for these signals only.
- **Stricter than Insights.** Baseline 40 trips, CUSUM k 1.25 and h 10, 8 further trips to confirm. Chosen on one set of made-up cars and scored on another.
- **Time left is a range, on the made-up car only.** It runs from "speeds up sharply from here" to "carries on as it has". Nobody has given Maya the point at which the real part fails, so a real trip never gets one.
- **The tank is read by eye.** No sensor shows a slow leak. The owner sets the level between MIN and MAX. One low reading asks for a second look within a week, and two in a row say coolant is being lost. Readings stay in the app's own settings on this Mac.
- **Drills are a test.** `drills.json` holds the scores the app shows. A test runs the drills again and fails if they move by more than 2.

## Measured (synthetic, on cars the settings were not tuned on)

400 failures of each kind, lasting 40 to 240 trips, and 1,000 healthy cars over about a year. The app shows a smaller run of the same drills, so its numbers differ a little.

| Failure | Caught | Typical notice, trips | 9 in 10 get at least | Caught if already wearing at the start |
|---|---|---|---|---|
| Gearbox pressure | 396 | 72 | 22 | 361 |
| Clutch wear | 399 | 74 | 23 | 361 |
| Timing chain | 399 | 80 | 24 | 360 |

Healthy cars with a false alarm: 22 of 1,000. With trip-to-trip spread doubled, 394, 392 and 396 are caught with 48 to 62 trips' notice.

Coolant, one look a month: 392 of 400 slow leaks found, typically 83 days before MIN. 4 of 1,000 healthy cars get a false alarm.

Notice counts only the failures that were caught. The time-left range held the true answer in 96 to 97 % of estimates, partly because it is wide: with 40 trips truly left, it is typically 11 to 71.

## Limits

- Every shape, spread and limit in the drills is made up. The scores compare rules. They do not predict the real car.
- The first three signs must be requested from the car. Maya sends nothing, so they wait for the adapter and the owner's sign-off under ADR-015. Which measured values the car offers is not confirmed.
- That a leaking gearbox makes its pump start more often is a workshop source's account, not a Škoda one.
- Sudden failures give no early sign.
