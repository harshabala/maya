# ADR-016 Finding levels: watch, then confirmed

Status: accepted (owner decision, 2026-11-16)
Builds on: PRD section 7 (personal baselines), North Star workstream 3.

## Context

The car's sensors are mostly indirect and drift slowly, and the manufacturer's alert thresholds are too wide to notice it. Early notice therefore matters more than silence. Raising the CUSUM limit to cut false alarms would delay every real detection.

## Decision

Keep the detector's sensitivity (CUSUM k = 0.75, h = 12 on per-trip medians, EWMA beyond 3 sigma, 25-trip baseline) and add two levels instead:

- **watch**: raised on the first alarm. Shown, with its evidence.
- **confirmed**: the same drift is still beyond both limits `confirm_trips` (4) further trips later.
- An alarm that does not persist is **dropped** and the scan restarts. With fewer than 4 trips after the alarm, it stays an open watch.

Personal bands only add watch or confirmed notes. They never suppress a manufacturer fault.

## Measured (synthetic, 200 unmodified seeds, 60 trips each)

| Level | Seeds affected |
|---|---|
| watch raised at any time | 1 of 200 (0.5%) |
| still an open watch at the end of the data | 1 of 200 |
| dropped after raising | 0 |
| confirmed | 0 of 200 (required: zero) |

Detection of injected drifts: a watch within 12 trips of onset, confirmed 4 trips later (`maya-insight` tests, 20 seeds per drift). These rates describe the synthetic generator only. They are not a measurement of the car, and real traffic will have heavier tails, so the rates must be re-measured on real recordings.

## Consequences

- Confirmed findings are the ones the app may state plainly. Watch findings must say they are unconfirmed.
- Raising `confirm_trips` lowers false confirmations further at the cost of later confirmation.
