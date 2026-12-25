//! Synthetic-drift fixture generator. Entirely made up: it exists so the engine can be proven
//! before any real recording exists. Values are plausible shapes, not facts about any car.

use crate::{Point, Trip};

/// SplitMix64 with a Box-Muller normal. Deterministic across platforms.
pub(crate) struct Rng(u64);

impl Rng {
    pub(crate) fn new(seed: u64) -> Self {
        Rng(seed.wrapping_mul(0xD134_2543_DE82_EF95).wrapping_add(1))
    }
    fn next_u64(&mut self) -> u64 {
        self.0 = self.0.wrapping_add(0x9E37_79B9_7F4A_7C15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        z ^ (z >> 31)
    }
    pub(crate) fn unit(&mut self) -> f64 {
        ((self.next_u64() >> 11) as f64 + 0.5) / (1u64 << 53) as f64
    }
    pub(crate) fn normal(&mut self, sd: f64) -> f64 {
        sd * (-2.0 * self.unit().ln()).sqrt() * (std::f64::consts::TAU * self.unit()).cos()
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum DriftKind {
    /// Warm-idle long-term fuel trim rising slowly.
    FuelTrimRise,
    /// The clutch engagement point creeping up.
    ClutchCreep,
    /// A longer warm-up.
    LongerWarmup,
    /// The coolant sensor reading lower and lower while the engine stays as warm as ever.
    CoolantSensorAgeing,
    /// Air leaking in after the throttle: fuel trim and manifold pressure rise together.
    InletAirLeak,
}

impl DriftKind {
    /// The drifts of a single signal.
    pub const ALL: [DriftKind; 3] = [
        DriftKind::FuelTrimRise,
        DriftKind::ClutchCreep,
        DriftKind::LongerWarmup,
    ];

    /// The abstract series name the drift lands on.
    pub fn signal(self) -> &'static str {
        match self {
            DriftKind::FuelTrimRise => "long_term_fuel_trim",
            DriftKind::ClutchCreep => "clutch_engagement_point",
            DriftKind::LongerWarmup => "warmup_duration_s",
            DriftKind::CoolantSensorAgeing => "coolant_temperature",
            DriftKind::InletAirLeak => "long_term_fuel_trim",
        }
    }
}

/// A linear ramp that starts at trip `onset`: `per_trip` added per trip after it.
#[derive(Debug, Clone, Copy)]
pub struct Drift {
    pub kind: DriftKind,
    pub onset: u32,
    pub per_trip: f64,
    /// The first trip at which it is gone again. `None` means it lasts.
    pub until: Option<u32>,
}

impl Drift {
    /// Magnitudes the detection bound in the tests is stated for: fuel trim +0.25 %/trip,
    /// clutch point +6 rpm/trip, warm-up +12 s/trip. The two slow ones take months: coolant
    /// sensor -0.03 degrees/trip, air leak +0.03 %/trip of fuel trim.
    pub fn standard(kind: DriftKind, onset: u32) -> Self {
        let per_trip = match kind {
            DriftKind::FuelTrimRise => 0.25,
            DriftKind::ClutchCreep => 6.0,
            DriftKind::LongerWarmup => 12.0,
            DriftKind::CoolantSensorAgeing => -0.03,
            DriftKind::InletAirLeak => 0.03,
        };
        Drift {
            kind,
            onset,
            per_trip,
            until: None,
        }
    }

    fn added(&self, trip: u32) -> f64 {
        if trip < self.onset || self.until.is_some_and(|end| trip >= end) {
            0.0
        } else {
            self.per_trip * f64::from(trip - self.onset + 1)
        }
    }
}

const TRIP_SECONDS: u32 = 1300;

/// `trips` consecutive drives (ids 0..trips) at 1 Hz. Each trip: a cold start, a drive with
/// one stop, and a warm idle at the end. With no drifts the series are stationary.
///
/// `coolant_temperature` is what the sensor says. `radiator_outlet_temperature` follows the
/// real coolant, so an ageing sensor leaves it alone.
pub fn generate(seed: u64, trips: u32, drifts: &[Drift]) -> Vec<Trip> {
    let mut rng = Rng::new(seed);
    (0..trips)
        .map(|id| {
            let add = |kind: DriftKind| {
                drifts
                    .iter()
                    .filter(|d| d.kind == kind)
                    .map(|d| d.added(id))
                    .sum::<f64>()
            };
            let warm_up_s = 420.0 + rng.normal(10.0) + add(DriftKind::LongerWarmup);
            let trim_offset = rng.normal(0.3);
            let clutch_offset = rng.normal(8.0);
            // A separate stream, so these signals do not change the numbers drawn for the rest.
            let mut extra =
                Rng(seed.rotate_left(32) ^ u64::from(id).wrapping_mul(0xA076_1D64_78BD_642F));
            let coolant_offset = extra.normal(0.5);
            let sensor_error = add(DriftKind::CoolantSensorAgeing);
            let leak = add(DriftKind::InletAirLeak);
            let radiator_offset = extra.normal(0.9);
            let manifold_offset = extra.normal(0.4);
            let mut trip = Trip {
                id,
                ..Trip::default()
            };
            let (mut coolant, mut rpm, mut speed) = (vec![], vec![], vec![]);
            let (mut trim, mut clutch) = (vec![], vec![]);
            let (mut radiator, mut manifold) = (vec![], vec![]);
            for s in 0..TRIP_SECONDS {
                let t = f64::from(s);
                let driving = (60..1000).contains(&s) && !(600..660).contains(&s);
                let c = (20.0 + 68.0 * t / warm_up_s).min(88.0) + rng.normal(0.3);
                let v = if driving { 50.0 + rng.normal(4.0) } else { 0.0 };
                let r = if driving {
                    2000.0 + rng.normal(120.0)
                } else if c < 40.0 {
                    1200.0 + rng.normal(20.0)
                } else {
                    850.0 + rng.normal(20.0)
                };
                coolant.push(Point {
                    t,
                    v: c + coolant_offset + sensor_error,
                });
                speed.push(Point { t, v });
                rpm.push(Point { t, v: r });
                trim.push(Point {
                    t,
                    v: 1.5 + trim_offset + rng.normal(0.4) + add(DriftKind::FuelTrimRise) + leak,
                });
                if s % 10 == 0 {
                    // The thermostat holds the radiator cool until the engine is nearly warm.
                    let open = ((c - 80.0) / 8.0).clamp(0.0, 1.0);
                    radiator.push(Point {
                        t,
                        v: 24.0 + 36.0 * open + radiator_offset + extra.normal(0.8),
                    });
                    let pressure = if driving { 60.0 } else { 34.0 };
                    manifold.push(Point {
                        t,
                        v: pressure + manifold_offset + leak * 1.5 + extra.normal(0.6),
                    });
                    clutch.push(Point {
                        t,
                        v: 1050.0 + clutch_offset + rng.normal(15.0) + add(DriftKind::ClutchCreep),
                    });
                }
            }
            trip.signals.insert("coolant_temperature".into(), coolant);
            trip.signals.insert("engine_rpm".into(), rpm);
            trip.signals.insert("vehicle_speed".into(), speed);
            trip.signals.insert("long_term_fuel_trim".into(), trim);
            trip.signals
                .insert("clutch_engagement_point".into(), clutch);
            trip.signals
                .insert("radiator_outlet_temperature".into(), radiator);
            trip.signals
                .insert("intake_manifold_pressure".into(), manifold);
            trip.metrics.insert("warmup_duration_s".into(), warm_up_s);
            trip
        })
        .collect()
}
