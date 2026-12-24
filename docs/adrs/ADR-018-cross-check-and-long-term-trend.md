# ADR-018 Long-term trend, and telling an ageing sensor from a changing car

Status: accepted (owner asked for long-term trend analysis because sensors drift, 2026-12-24)
Builds on: ADR-016.

## Context

Sensors age. A drift in one reading can mean the car changed, or only that the sensor did. The detector in ADR-016 sees the drift and cannot tell the two apart.

## Decision

- **Trend.** Every trip carries a trailing median of itself and the ten trips before it. It never looks ahead, so scrolling back shows what was known on the day. The rate of an open drift is the Theil-Sen slope since its onset, per 100 trips.
- **Partners.** A table names pairs of sensors that see the same part of the car separately, with the reason. Two pairs exist: engine coolant with radiator outlet temperature, and idle fuel trim with intake manifold pressure.
- **Reading.** For an open drift: `together` when a partner's trend is 2 or more baseline sigmas from its normal, `alone` when this sensor's trend is and every partner is within 1, otherwise `unclear`. With no partner, nothing is claimed.
- The app says a reading *points to* the sensor or the car. It never names a cause. A partner can miss a real change, and fuel trim can move alone for reasons other than its sensor.

Detector limits are unchanged from ADR-016.

## Measured (synthetic, 100 seeds, 240 trips, slow drift from trip 110)

| Injected | Final reading right | Unclear | Wrong | Wrong at any trip |
|---|---|---|---|---|
| Coolant sensor ageing, 0.03 degrees per trip | 97 | 2 | 1 | 2 |
| Air leak, 0.03 % of trim per trip | 100 | 0 | 0 | 3 |

**A longer history raises more false alarms.** ADR-016 measured 60 trips. Over 240 trips, 5 of 100 unmodified seeds end with a false confirmed finding and 16 raise a watch that is dropped. The cause is a 25-trip baseline that happened to sit 0.5 to 1 sigma off. Asking confirmed drifts to sit at least 1.5 sigma out did not lower it. This must be settled on real recordings, probably with a longer baseline.

## Limits

- Seasons are not corrected for. A cold month lengthens a warm-up without anything being wrong.
- These rates describe the generator, not the car.
