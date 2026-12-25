//! Known ways this car fails, the early sign of each, and drills that score how early the sign
//! is noticed (ADR-021).
//!
//! The drills are made up: shapes, noise, limits and lifetimes are assumptions, not facts about
//! any car. They compare rules with each other and show where a rule is weak. They do not say
//! how well Maya will do on the real car.

use crate::synth::Rng;
use crate::{analyse, median, percentile, Anomaly, Config, Direction, Level, Regime, Trace, Trip};

pub const WEATHER: &str = "outside_temperature";

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Failure {
    /// The gearbox loses hydraulic pressure, so its pump starts more and more often.
    GearboxPressure,
    /// The dry clutch wears, so it has to travel further before it grips.
    ClutchWear,
    /// The timing chain grows longer, so the camshaft falls behind the crankshaft.
    TimingChain,
}

/// The made-up car behind the demo and the drills.
struct Shape {
    healthy: f64,
    broken: f64,
    /// Spread from one trip to the next.
    noise: f64,
    /// Change per degree outside.
    weather: f64,
}

impl Failure {
    pub const ALL: [Failure; 3] = [
        Failure::GearboxPressure,
        Failure::ClutchWear,
        Failure::TimingChain,
    ];

    /// One number per trip, taken in the same driving condition every time.
    pub fn signal(self) -> &'static str {
        match self {
            Failure::GearboxPressure => "gearbox_pump_interval_s",
            Failure::ClutchWear => "clutch_travel",
            Failure::TimingChain => "cam_crank_offset",
        }
    }

    /// The direction wear moves the signal. A drift the other way is not this failure.
    pub fn direction(self) -> Direction {
        match self {
            Failure::GearboxPressure => Direction::Down,
            Failure::ClutchWear | Failure::TimingChain => Direction::Up,
        }
    }

    fn shape(self) -> Shape {
        let (healthy, broken, noise, weather) = match self {
            Failure::GearboxPressure => (40.0, 10.0, 2.5, 0.25),
            Failure::ClutchWear => (12.0, 16.0, 0.3, -0.02),
            Failure::TimingChain => (0.5, 6.0, 0.35, 0.02),
        };
        Shape {
            healthy,
            broken,
            noise,
            weather,
        }
    }

    /// Where the made-up car breaks down. No limit is known for the real one.
    pub fn synthetic_limit(self) -> f64 {
        self.shape().broken
    }
}

/// One failure from its first trace to the breakdown.
#[derive(Debug, Clone, Copy)]
pub struct Course {
    pub failure: Failure,
    pub onset: u32,
    /// Trips from onset to breakdown.
    pub life: u32,
    /// 1 is steady wear. Higher starts slower and ends faster.
    pub power: f64,
}

/// Stricter than the general watch: a whole-trip number is one reading, and being wrong about a
/// gearbox is costly. Chosen on one set of made-up cars; the scores come from another (ADR-021).
pub fn config() -> Config {
    Config {
        weather: Some(WEATHER.into()),
        baseline_trips: 40,
        cusum_k: 1.25,
        cusum_h: 10.0,
        confirm_trips: 8,
        ..Config::default()
    }
}

/// `trips` drives of the made-up car, about 240 a year, with seasons. `rough` scales the spread.
pub fn drive(seed: u64, trips: u32, rough: f64, courses: &[Course]) -> Vec<Trip> {
    let mut rng = Rng::new(seed);
    let season = rng.unit();
    (1..=trips)
        .map(|id| {
            let year = (f64::from(id) / 240.0 + season) * std::f64::consts::TAU;
            let outside = 24.0 + 8.0 * year.sin() + rng.normal(2.5);
            let mut trip = Trip {
                id,
                ..Trip::default()
            };
            trip.metrics.insert(WEATHER.into(), outside);
            for f in Failure::ALL {
                let s = f.shape();
                let worn = courses
                    .iter()
                    .find(|c| c.failure == f && id >= c.onset)
                    .map_or(0.0, |c| {
                        (f64::from(id - c.onset) / f64::from(c.life)).powf(c.power)
                    });
                let v = s.healthy
                    + (s.broken - s.healthy) * worn
                    + s.weather * (outside - 24.0)
                    + rng.normal(s.noise * rough);
                trip.metrics.insert(f.signal().into(), v);
            }
            trip
        })
        .collect()
}

/// What Maya makes of one failure.
#[derive(Debug, Clone)]
pub struct Watch {
    pub failure: Failure,
    pub trace: Trace,
    pub drift: Option<Anomaly>,
}

/// Matches what has drifted to the failures it is a sign of. Empty for a signal with no data.
pub fn watch(trips: &[Trip]) -> Vec<Watch> {
    let mut report = analyse(trips, &config());
    Failure::ALL
        .into_iter()
        .filter_map(|failure| {
            let at = report
                .traces
                .iter()
                .position(|t| t.signal == failure.signal() && t.regime == Regime::Trip)?;
            let drift = report
                .findings
                .iter()
                .flat_map(|f| &f.anomalies)
                .find(|a| a.signal == failure.signal() && a.direction == failure.direction())
                .cloned();
            Some(Watch {
                failure,
                trace: report.traces.swap_remove(at),
                drift,
            })
        })
        .collect()
}

/// Trips until the trend reaches `limit`, as a range. `high` is `None` when it may never.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct TimeLeft {
    pub low: u32,
    pub high: Option<u32>,
}

/// Wear seldom keeps one pace, so the range runs from "it speeds up sharply from here" to "it
/// carries on as it has". Only for a confirmed drift: before that the pace is mostly noise.
pub fn time_left(w: &Watch, limit: f64) -> Option<TimeLeft> {
    const SPEEDS_UP: f64 = 3.0;
    let drift = w.drift.as_ref().filter(|d| d.level == Level::Confirmed)?;
    let last = w.trace.points.last()?;
    let since = f64::from(last.trip.saturating_sub(drift.onset_trip)) + 1.0;
    let way = (last.trend - w.trace.baseline_median) / (limit - w.trace.baseline_median);
    // How far off the trailing median itself may be.
    let blur = 2.0 * 1.253 * w.trace.baseline_sigma
        / (config().trend_trips as f64).sqrt()
        / (limit - w.trace.baseline_median).abs();
    let left = |way: f64, power: f64| since * (way.powf(-1.0 / power) - 1.0);
    if way + blur >= 1.0 {
        return Some(TimeLeft {
            low: 0,
            high: (way > 0.0).then(|| left(way.min(1.0), 1.0).ceil() as u32),
        });
    }
    Some(TimeLeft {
        low: left(way + blur, SPEEDS_UP).floor() as u32,
        high: (way - blur > 0.02).then(|| left(way - blur, 1.0).ceil() as u32),
    })
}

// ---------------------------------------------------------------- the coolant tank

/// A look at the coolant tank with the engine cold: 0 is the MIN mark, 100 the MAX mark.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct TankCheck {
    pub day: u32,
    pub level: f64,
    /// Filled up just before this reading, so it starts a new comparison.
    pub topped_up: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Tank {
    /// Nothing to compare with yet.
    Learning,
    Steady,
    /// Lower than before. One reading can be off, so look again within a week.
    LookAgain,
    /// Two readings in a row are lower: coolant is going somewhere.
    Losing,
}

/// A fall this large, in points between the marks, is more than a misread.
const FALL: f64 = 15.0;

pub fn tank(checks: &[TankCheck]) -> Tank {
    let from = checks.iter().rposition(|c| c.topped_up).unwrap_or(0);
    let levels: Vec<f64> = checks[from..].iter().map(|c| c.level).collect();
    // The first three readings of this fill, less any being judged now.
    let fell = |judged: usize| {
        let before = &levels[..levels.len() - judged];
        median(&before[..before.len().min(3)]).is_some_and(|usual| {
            levels[levels.len() - judged..]
                .iter()
                .all(|l| usual - l >= FALL)
        })
    };
    if levels.len() < 2 {
        Tank::Learning
    } else if levels.len() > 2 && fell(2) {
        Tank::Losing
    } else if fell(1) {
        Tank::LookAgain
    } else {
        Tank::Steady
    }
}

// ---------------------------------------------------------------- drills

/// How one failure went over many made-up cars.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct Score {
    pub runs: usize,
    /// Confirmed before the breakdown, and after the failure began.
    pub caught: usize,
    /// Trips (days for the tank) between the confirmation and the breakdown: a typical run, and
    /// the run that nine in ten do better than.
    pub notice: f64,
    pub notice_poor: f64,
    /// Estimates of the time left that held the true answer, and breakdowns that came sooner.
    pub estimates: usize,
    pub held: usize,
    pub sooner: usize,
}

#[derive(Debug, Clone, Default, PartialEq)]
pub struct Healthy {
    /// Made-up cars with nothing wrong, each watched for a year after learning.
    pub cars: usize,
    /// Cars on which something was confirmed all the same.
    pub alarmed: usize,
}

fn tally(runs: usize, mut notice: Vec<f64>) -> Score {
    notice.sort_by(f64::total_cmp);
    Score {
        runs,
        caught: notice.len(),
        notice: median(&notice).unwrap_or(0.0),
        notice_poor: percentile(&notice, 10.0).unwrap_or(0.0),
        ..Score::default()
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Start {
    /// The wear begins after Maya has learned what is normal.
    Later,
    /// It is under way on the first trip, so Maya learns a worn part as normal.
    Already,
}

/// Seeds the settings were never tuned on.
const HELD_OUT: u64 = 1 << 20;

/// Breaks `runs` made-up cars in one way, each at its own pace, and scores the watch.
pub fn drill(failure: Failure, runs: usize, rough: f64, start: Start) -> Score {
    let mut notice = Vec::new();
    let (mut estimates, mut held, mut sooner) = (0, 0, 0);
    for seed in (0..runs as u64).map(|s| s + HELD_OUT) {
        let mut rng = Rng::new(seed ^ 0x5EED_0000);
        let course = Course {
            failure,
            onset: match start {
                Start::Later => 41 + (rng.unit() * 120.0) as u32,
                Start::Already => 1,
            },
            life: 40 + (rng.unit() * 200.0) as u32,
            power: 1.0 + rng.unit() * 1.5,
        };
        let breakdown = course.onset + course.life;
        let trips = drive(seed, breakdown, rough, &[course]);
        let confirm = config().confirm_trips as u32;
        let Some(alarm) = watch(&trips)
            .into_iter()
            .find(|w| w.failure == failure)
            .and_then(|w| w.drift)
            .filter(|d| d.level == Level::Confirmed && d.alarm_trip >= course.onset)
        else {
            continue;
        };
        let known = alarm.alarm_trip + confirm;
        notice.push(f64::from(breakdown - known));
        // Asked on the day it is confirmed, and again halfway to the breakdown.
        for day in [known, (known + breakdown) / 2] {
            let then = watch(&trips[..day as usize]);
            let Some(left) = then
                .iter()
                .find(|w| w.failure == failure)
                .and_then(|w| time_left(w, failure.synthetic_limit()))
            else {
                continue;
            };
            let truth = breakdown - day;
            estimates += 1;
            if truth < left.low {
                sooner += 1;
            } else if left.high.is_none_or(|h| truth <= h) {
                held += 1;
            }
        }
    }
    Score {
        estimates,
        held,
        sooner,
        ..tally(runs, notice)
    }
}

/// Cars with nothing wrong. Every confirmation here is a false alarm.
pub fn healthy(cars: usize, rough: f64) -> Healthy {
    let trips = config().baseline_trips as u32 + 240;
    let alarmed = (0..cars as u64)
        .map(|s| s + HELD_OUT)
        .filter(|seed| {
            watch(&drive(seed ^ 0x00C0_FFEE, trips, rough, &[]))
                .iter()
                .any(|w| {
                    w.drift
                        .as_ref()
                        .is_some_and(|d| d.level == Level::Confirmed)
                })
        })
        .count();
    Healthy { cars, alarmed }
}

/// The spread of an honest look at the tank, in points.
const TANK_NOISE: f64 = 5.0;

/// One look every `every` days, and a second look within a week of a low one. `level` is the
/// true level on a day. Returns the day Maya says coolant is being lost.
fn look(rng: &mut Rng, every: u32, until: u32, level: impl Fn(u32) -> f64) -> Option<u32> {
    let (mut checks, mut day) = (Vec::new(), 0);
    while day < until {
        checks.push(TankCheck {
            day,
            level: level(day) + rng.normal(TANK_NOISE),
            topped_up: false,
        });
        match tank(&checks) {
            Tank::Losing => return Some(day),
            Tank::LookAgain => day += every.min(7),
            _ => day += every,
        }
    }
    None
}

/// A slow leak, scored against the day the level passes MIN, where the car's own light comes on.
pub fn tank_drill(runs: usize, every: u32) -> Score {
    let mut notice = Vec::new();
    for seed in 0..runs as u64 {
        let mut rng = Rng::new(seed ^ 0x7A2C);
        let onset = 90 + (rng.unit() * 90.0) as u32;
        let life = 30 + (rng.unit() * 210.0) as u32;
        let full = 70.0;
        let level =
            move |day: u32| full - full * f64::from(day.saturating_sub(onset)) / f64::from(life);
        if let Some(day) = look(&mut rng, every, onset + life, level).filter(|d| *d >= onset) {
            notice.push(f64::from(onset + life - day));
        }
    }
    tally(runs, notice)
}

pub fn tank_healthy(cars: usize, every: u32) -> Healthy {
    let alarmed = (0..cars as u64)
        .filter(|seed| look(&mut Rng::new(seed ^ 0x0C01D), every, 365, |_| 70.0).is_some())
        .count();
    Healthy { cars, alarmed }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn worn(failure: Failure, trips: u32) -> Vec<Watch> {
        let course = Course {
            failure,
            onset: 60,
            life: 160,
            power: 1.5,
        };
        watch(&drive(3, trips, 1.0, &[course]))
    }

    #[test]
    fn each_failure_is_named_and_the_others_stay_quiet() {
        for failure in Failure::ALL {
            for w in worn(failure, 200) {
                assert_eq!(w.drift.is_some(), w.failure == failure, "{failure:?}");
            }
        }
    }

    #[test]
    fn a_drift_the_wrong_way_is_not_the_failure() {
        let mut trips = drive(3, 200, 1.0, &[]);
        for t in &mut trips[100..] {
            *t.metrics.get_mut("gearbox_pump_interval_s").unwrap() += 20.0;
        }
        assert!(watch(&trips).iter().all(|w| w.drift.is_none()));
    }

    #[test]
    fn a_change_of_season_is_not_wear() {
        // Settled weather while learning, then twelve degrees colder and nothing else.
        let trips: Vec<Trip> = drive(5, 200, 1.0, &[])
            .into_iter()
            .map(|mut t| {
                let was = t.metrics[WEATHER];
                let swing = 0.3 * f64::from(t.id % 7);
                let now = if t.id > 60 { 12.0 } else { 24.0 } + swing;
                *t.metrics.get_mut("gearbox_pump_interval_s").unwrap() += 0.25 * (now - was);
                t.metrics.insert(WEATHER.into(), now);
                t
            })
            .collect();
        let quiet = |cfg: &Config| {
            !analyse(&trips, cfg).findings.iter().any(|f| {
                f.anomalies
                    .iter()
                    .any(|a| a.signal == "gearbox_pump_interval_s")
            })
        };
        assert!(quiet(&config()));
        assert!(!quiet(&Config {
            weather: None,
            ..config()
        }));
    }

    #[test]
    fn time_left_is_a_range_that_shrinks_and_waits_for_a_confirmed_drift() {
        let limit = Failure::GearboxPressure.synthetic_limit();
        let left = |trips| time_left(&worn(Failure::GearboxPressure, trips)[0], limit);
        assert_eq!(left(80), None);
        let (early, late) = (left(150).unwrap(), left(200).unwrap());
        assert!(early.low <= 70 && early.high.unwrap() >= 70, "{early:?}");
        assert!(late.low <= 20 && late.high.unwrap() >= 20, "{late:?}");
        assert!(late.high < early.high);
    }

    #[test]
    fn the_tank_needs_two_low_readings_and_a_top_up_starts_again() {
        let look = |levels: &[f64]| -> Vec<TankCheck> {
            (0u32..)
                .zip(levels)
                .map(|(i, l)| TankCheck {
                    day: i * 30,
                    level: *l,
                    topped_up: false,
                })
                .collect()
        };
        assert_eq!(tank(&[]), Tank::Learning);
        assert_eq!(tank(&look(&[70.0])), Tank::Learning);
        assert_eq!(tank(&look(&[70.0, 68.0, 72.0])), Tank::Steady);
        assert_eq!(tank(&look(&[70.0, 68.0, 50.0])), Tank::LookAgain);
        assert_eq!(tank(&look(&[70.0, 68.0, 50.0, 69.0])), Tank::Steady);
        let mut low = look(&[70.0, 68.0, 50.0, 48.0]);
        assert_eq!(tank(&low), Tank::Losing);
        low.push(TankCheck {
            day: 200,
            level: 70.0,
            topped_up: true,
        });
        assert_eq!(tank(&low), Tank::Learning);
    }

    /// The table in ADR-021: `cargo test --release -p maya-insight table -- --ignored --nocapture`.
    #[test]
    #[ignore = "prints the table; the floors are checked against drills.json"]
    fn table() {
        for rough in [1.0, 2.0] {
            for f in Failure::ALL {
                for start in [Start::Later, Start::Already] {
                    println!("{rough} {f:?} {start:?} {:?}", drill(f, 400, rough, start));
                }
            }
            println!("{rough} {:?}", healthy(1000, rough));
        }
        for every in [30, 14, 7] {
            let (leak, calm) = (tank_drill(400, every), tank_healthy(1000, every));
            println!("every {every} days {leak:?} {calm:?}");
        }
    }
}
