//! Findings engine (PRD section 7): regime segmentation, personal bands, drift detection
//! (CUSUM with an EWMA check) and grouping of related anomalies into one finding.
//!
//! It works on abstract named time series, so it does not depend on how signals are decoded.
//! It is deterministic: the same trips and config give the same report, with no randomness
//! and no model. Findings only ever add a "watch" or "confirmed" note. There is deliberately
//! no input for manufacturer fault state and nothing here can suppress one.

pub mod failure;
pub mod synth;

use std::collections::BTreeMap;

/// One timestamped sample (seconds from the start of its trip).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Point {
    pub t: f64,
    pub v: f64,
}

/// One drive. `signals` are time series; `metrics` are one number per trip (for example the
/// time taken to warm up) and are analysed under `Regime::Trip`.
#[derive(Debug, Clone, Default)]
pub struct Trip {
    pub id: u32,
    pub signals: BTreeMap<String, Vec<Point>>,
    pub metrics: BTreeMap<String, f64>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub enum Regime {
    ColdStart,
    WarmUp,
    WarmIdle,
    Cruise,
    HighLoad,
    /// Whole-trip metrics.
    Trip,
}

impl Regime {
    pub fn label(self) -> &'static str {
        match self {
            Regime::ColdStart => "cold start",
            Regime::WarmUp => "warm-up",
            Regime::WarmIdle => "warm idle",
            Regime::Cruise => "cruise",
            Regime::HighLoad => "high load",
            Regime::Trip => "whole trip",
        }
    }
}

/// Which series drive regime tagging, and the thresholds. Pack-tunable.
#[derive(Debug, Clone)]
pub struct RegimeRules {
    pub coolant: String,
    pub rpm: String,
    pub speed: String,
    pub cold_max_c: f64,
    pub warm_min_c: f64,
    pub idle_speed_max: f64,
    pub idle_rpm_max: f64,
    pub cruise_speed_min: f64,
    pub high_load_rpm_min: f64,
}

impl Default for RegimeRules {
    fn default() -> Self {
        Self {
            coolant: "coolant_temperature".into(),
            rpm: "engine_rpm".into(),
            speed: "vehicle_speed".into(),
            cold_max_c: 40.0,
            warm_min_c: 80.0,
            idle_speed_max: 2.0,
            idle_rpm_max: 1100.0,
            cruise_speed_min: 30.0,
            high_load_rpm_min: 3000.0,
        }
    }
}

#[derive(Debug, Clone)]
pub struct Config {
    pub rules: RegimeRules,
    /// A trip contributes to a (signal, regime) only with this many samples in it.
    pub min_samples_per_trip: usize,
    /// A band is `Learned` with at least this many trips and samples.
    pub min_band_trips: usize,
    pub min_band_samples: usize,
    /// The first trips of a series define its baseline. A drift that starts inside them is
    /// absorbed into the baseline and cannot be seen.
    pub baseline_trips: usize,
    /// CUSUM reference value and decision limit, in baseline sigmas.
    pub cusum_k: f64,
    pub cusum_h: f64,
    /// One trip counts for at most this many sigmas, so one spike can never raise a finding.
    pub clamp_sigma: f64,
    pub ewma_lambda: f64,
    pub ewma_limit: f64,
    /// Anomalies of the same regime whose alarms are within this many trips are one finding.
    /// Trips after an alarm at which the drift must still hold to become `Confirmed`.
    pub confirm_trips: usize,
    pub group_window_trips: usize,
    /// Signals declared related (one finding even across regimes and onset times).
    pub related: Vec<Vec<String>>,
    /// Which other sensors would also move if the car itself had changed.
    pub partners: Vec<Partner>,
    /// Trips in the trailing median that shows the long-term trend, and in the cross-check.
    pub trend_trips: usize,
    /// In baseline sigmas of that median: at or past `moved_sigma` a sensor has moved, within
    /// `still_sigma` it has not, and between them the cross-check makes no claim.
    pub moved_sigma: f64,
    pub still_sigma: f64,
    /// The metric that holds each trip's outside temperature. With it, whole-trip metrics are
    /// corrected for the weather before they are watched. `None` leaves them as measured.
    pub weather: Option<String>,
}

/// `other`, in `other_regime`, sees the same part of the car as `signal` in `regime` by a
/// separate sensor. A real change should show in both, in either direction.
#[derive(Debug, Clone, PartialEq)]
pub struct Partner {
    pub signal: String,
    pub regime: Regime,
    pub other: String,
    pub other_regime: Regime,
}

impl Default for Config {
    fn default() -> Self {
        Self {
            rules: RegimeRules::default(),
            min_samples_per_trip: 20,
            min_band_trips: 5,
            min_band_samples: 300,
            baseline_trips: 25,
            cusum_k: 0.75,
            cusum_h: 12.0,
            clamp_sigma: 2.5,
            ewma_lambda: 0.3,
            ewma_limit: 3.0,
            confirm_trips: 4,
            group_window_trips: 3,
            related: Vec::new(),
            partners: Vec::new(),
            trend_trips: 11,
            moved_sigma: 2.0,
            still_sigma: 1.0,
            weather: None,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum BandStatus {
    Learning,
    Learned,
}

/// What is normal for this car for one signal in one regime, from per-trip medians.
#[derive(Debug, Clone, PartialEq)]
pub struct Band {
    pub signal: String,
    pub regime: Regime,
    pub median: f64,
    /// Median absolute deviation of the per-trip medians.
    pub mad: f64,
    pub p5: f64,
    pub p95: f64,
    pub trips: usize,
    pub samples: usize,
    pub status: BandStatus,
}

/// A window of a trip that shows an anomaly. Recomputing the median of the named
/// signal over samples in the window and regime gives `median`.
#[derive(Debug, Clone, PartialEq)]
pub struct EvidenceRef {
    pub trip: u32,
    pub signal: String,
    pub regime: Regime,
    pub t_start: f64,
    pub t_end: f64,
    pub samples: usize,
    pub median: f64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Direction {
    Up,
    Down,
}

#[derive(Debug, Clone, PartialEq)]
pub struct Anomaly {
    pub signal: String,
    pub regime: Regime,
    pub direction: Direction,
    pub baseline_median: f64,
    pub baseline_sigma: f64,
    /// The personal band the signal left: 5th and 95th percentile of the baseline trips.
    pub baseline_p5: f64,
    pub baseline_p95: f64,
    pub onset_trip: u32,
    pub alarm_trip: u32,
    /// The trip median when the alarm was raised. Not the current value: a drift goes on.
    pub recent_median: f64,
    /// The newest trip in the series and its median: where the signal is now.
    pub latest_trip: u32,
    pub latest_median: f64,
    /// Whether the EWMA is well past its limit (1.5 times) at the alarm trip. Every finding
    /// already needed the EWMA beyond its limit.
    pub ewma_corroborates: bool,
    pub level: Level,
    pub evidence: Vec<EvidenceRef>,
}

/// `Watch` when first raised; `Confirmed` once the drift has persisted for
/// `Config::confirm_trips` further trips. An alarm that does not persist is dropped.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
pub enum Level {
    Watch,
    Confirmed,
}

#[derive(Debug, Clone, PartialEq)]
pub struct Finding {
    pub id: String,
    pub title: String,
    pub level: Level,
    pub first_trip: u32,
    pub alarm_trip: u32,
    pub anomalies: Vec<Anomaly>,
    /// The exact rule and numbers that fired, in words.
    pub rule: String,
}

impl Finding {
    pub fn evidence(&self) -> impl Iterator<Item = &EvidenceRef> {
        self.anomalies.iter().flat_map(|a| a.evidence.iter())
    }
}

/// What the detector knew after one trip.
#[derive(Debug, Clone, PartialEq)]
pub struct TracePoint {
    pub trip: u32,
    pub median: f64,
    pub samples: usize,
    /// How far both detectors have moved toward an alarm, as a share of their limits: the
    /// lower of the two, so it passes 1 exactly when the alarm rule is met. 0 in the baseline.
    pub evidence: f64,
    /// The long-term trend: the median of this trip and the `trend_trips - 1` before it (fewer
    /// at the start). It never looks ahead, so it is what was known on the day.
    pub trend: f64,
}

/// What the sensors that see the same thing say about a drift.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Reading {
    /// Too early to say: the drift or its partner is between moved and still.
    Unclear,
    /// This sensor moved and every partner stayed where it was, so suspect the sensor.
    Alone,
    /// A partner moved too, so the car itself is likely to have changed.
    Together,
}

/// The cross-check of one drift, dated by the trip at which each reading was first true.
#[derive(Debug, Clone, PartialEq)]
pub struct CrossCheck {
    /// The partner series that had data, as (signal, regime).
    pub partners: Vec<(String, Regime)>,
    pub readings: Vec<(u32, Reading)>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum EventKind {
    /// The baseline is complete and watching begins.
    Learned,
    /// Where a drift that was later raised is judged to have begun.
    Onset,
    Watch,
    Confirmed,
    /// A watch that did not persist.
    Dropped,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Event {
    pub trip: u32,
    pub kind: EventKind,
}

/// The detector's own working for one signal in one regime, trip by trip, so a finding (or
/// the absence of one) can be shown rather than asserted. Recorded by the scan itself.
///
/// After a watch is dropped the scan restarts from the trip after its alarm, so the points
/// there show the restarted evidence, while the `Dropped` event is dated at the trip when
/// the drift was seen not to have persisted.
#[derive(Debug, Clone, PartialEq)]
pub struct Trace {
    pub signal: String,
    pub regime: Regime,
    /// Trips in the baseline, counted from the first point. All of them while learning.
    pub baseline_trips: usize,
    pub baseline_median: f64,
    pub baseline_p5: f64,
    pub baseline_p95: f64,
    /// The spread of the baseline trips that the detector and the cross-check measure in.
    pub baseline_sigma: f64,
    pub points: Vec<TracePoint>,
    pub events: Vec<Event>,
    /// Change per 100 trips since the drift began (Theil-Sen). `None` with no open drift.
    pub per_100_trips: Option<f64>,
    /// `None` with no open drift, or when no partner is declared or measured.
    pub cross: Option<CrossCheck>,
}

#[derive(Debug, Clone, Default)]
pub struct Report {
    pub bands: Vec<Band>,
    /// One per watched (signal, regime), whether or not anything was found.
    pub traces: Vec<Trace>,
    pub findings: Vec<Finding>,
    /// Alarms that were raised as a watch and dropped because the drift did not persist.
    pub dropped_watches: usize,
}

// ---------------------------------------------------------------- statistics

pub fn median(values: &[f64]) -> Option<f64> {
    percentile(values, 50.0)
}

/// Linear-interpolated percentile (0..=100). `None` for an empty slice.
pub fn percentile(values: &[f64], p: f64) -> Option<f64> {
    if values.is_empty() {
        return None;
    }
    let mut v: Vec<f64> = values.iter().copied().filter(|x| x.is_finite()).collect();
    if v.is_empty() {
        return None;
    }
    v.sort_by(|a, b| a.total_cmp(b));
    let rank = (p.clamp(0.0, 100.0) / 100.0) * (v.len() - 1) as f64;
    let (lo, hi) = (rank.floor() as usize, rank.ceil() as usize);
    Some(v[lo] + (v[hi] - v[lo]) * (rank - lo as f64))
}

/// Median absolute deviation.
pub fn mad(values: &[f64]) -> Option<f64> {
    let m = median(values)?;
    let dev: Vec<f64> = values.iter().map(|x| (x - m).abs()).collect();
    median(&dev)
}

/// Theil-Sen: the median of the slopes between every pair of points. One odd trip cannot
/// bend it. `None` with fewer than `MIN_SLOPE_TRIPS` points.
pub fn slope(points: &[(f64, f64)]) -> Option<f64> {
    const MIN_SLOPE_TRIPS: usize = 8;
    if points.len() < MIN_SLOPE_TRIPS {
        return None;
    }
    let mut slopes = Vec::with_capacity(points.len() * (points.len() - 1) / 2);
    for (i, a) in points.iter().enumerate() {
        for b in &points[i + 1..] {
            if a.0 != b.0 {
                slopes.push((b.1 - a.1) / (b.0 - a.0));
            }
        }
    }
    median(&slopes)
}

// ---------------------------------------------------------------- regimes

fn value_at(series: &[Point], t: f64) -> Option<f64> {
    let idx = series.partition_point(|p| p.t <= t);
    idx.checked_sub(1).map(|i| series[i].v)
}

/// The regime at time `t` of a trip, or `None` when the tagging signals have no value yet.
pub fn regime_at(trip: &Trip, rules: &RegimeRules, t: f64) -> Option<Regime> {
    let coolant = value_at(trip.signals.get(&rules.coolant)?, t)?;
    let rpm = value_at(trip.signals.get(&rules.rpm)?, t)?;
    let speed = value_at(trip.signals.get(&rules.speed)?, t)?;
    Some(if coolant < rules.cold_max_c {
        Regime::ColdStart
    } else if coolant < rules.warm_min_c {
        Regime::WarmUp
    } else if rpm >= rules.high_load_rpm_min {
        Regime::HighLoad
    } else if speed <= rules.idle_speed_max && rpm <= rules.idle_rpm_max {
        Regime::WarmIdle
    } else if speed >= rules.cruise_speed_min {
        Regime::Cruise
    } else {
        return None;
    })
}

/// Samples of one signal in one trip, grouped by regime.
fn by_regime(trip: &Trip, name: &str, rules: &RegimeRules) -> BTreeMap<Regime, Vec<Point>> {
    let mut out: BTreeMap<Regime, Vec<Point>> = BTreeMap::new();
    if let Some(series) = trip.signals.get(name) {
        for p in series {
            if let Some(r) = regime_at(trip, rules, p.t) {
                out.entry(r).or_default().push(*p);
            }
        }
    }
    out
}

/// One trip's contribution to a (signal, regime): its median and the window it came from.
struct TripStat {
    trip: u32,
    median: f64,
    samples: usize,
    t_start: f64,
    t_end: f64,
}

fn trip_stats(trips: &[Trip], cfg: &Config) -> BTreeMap<(String, Regime), Vec<TripStat>> {
    let mut out: BTreeMap<(String, Regime), Vec<TripStat>> = BTreeMap::new();
    for trip in trips {
        let mut names: Vec<&String> = trip.signals.keys().collect();
        names.sort();
        for name in names {
            for (regime, pts) in by_regime(trip, name, &cfg.rules) {
                if pts.len() < cfg.min_samples_per_trip {
                    continue;
                }
                let vals: Vec<f64> = pts.iter().map(|p| p.v).collect();
                let Some(m) = median(&vals) else { continue };
                out.entry((name.clone(), regime))
                    .or_default()
                    .push(TripStat {
                        trip: trip.id,
                        median: m,
                        samples: pts.len(),
                        t_start: pts[0].t,
                        t_end: pts[pts.len() - 1].t,
                    });
            }
        }
        for (name, v) in &trip.metrics {
            if v.is_finite() {
                out.entry((name.clone(), Regime::Trip))
                    .or_default()
                    .push(TripStat {
                        trip: trip.id,
                        median: *v,
                        samples: 1,
                        t_start: 0.0,
                        t_end: 0.0,
                    });
            }
        }
    }
    out
}

/// Takes the weather out of every whole-trip metric.
///
/// How much a metric follows the outside temperature is read from the change between one trip
/// and the next. Wear moves too slowly to show there, so a season cannot pass for wear or hide
/// it. Each trip is corrected only with what was known by then.
fn correct_for_weather(
    stats: &mut BTreeMap<(String, Regime), Vec<TripStat>>,
    weather: &str,
    cfg: &Config,
) {
    let Some(outside) = stats.remove(&(weather.to_string(), Regime::Trip)) else {
        return;
    };
    let outside: BTreeMap<u32, f64> = outside.iter().map(|r| (r.trip, r.median)).collect();
    for ((_, regime), rows) in stats.iter_mut() {
        if *regime != Regime::Trip {
            continue;
        }
        rows.retain(|r| outside.contains_key(&r.trip));
        let temps: Vec<f64> = rows.iter().map(|r| outside[&r.trip]).collect();
        let learned = cfg.baseline_trips.min(rows.len());
        let Some(usual) = median(&temps[..learned]) else {
            continue;
        };
        let (mut both, mut square) = (0.0, 0.0);
        let mut follows = vec![0.0; rows.len()];
        for i in 1..rows.len() {
            let step = temps[i] - temps[i - 1];
            both += step * (rows[i].median - rows[i - 1].median);
            square += step * step;
            follows[i] = if square > 0.0 { both / square } else { 0.0 };
        }
        for i in 0..rows.len() {
            rows[i].median -= follows[i.max(learned - 1)] * (temps[i] - usual);
        }
    }
}

// ---------------------------------------------------------------- analysis

pub fn analyse(trips: &[Trip], cfg: &Config) -> Report {
    let mut stats = trip_stats(trips, cfg);
    if let Some(weather) = &cfg.weather {
        correct_for_weather(&mut stats, weather, cfg);
    }
    let mut bands = Vec::new();
    let mut anomalies = Vec::new();
    let mut traces = Vec::new();
    let mut dropped_watches = 0;
    for ((signal, regime), rows) in &stats {
        let medians: Vec<f64> = rows.iter().map(|r| r.median).collect();
        let samples: usize = rows.iter().map(|r| r.samples).sum();
        if let (Some(m), Some(d), Some(p5), Some(p95)) = (
            median(&medians),
            mad(&medians),
            percentile(&medians, 5.0),
            percentile(&medians, 95.0),
        ) {
            // A whole-trip metric is one number per trip, so only its trips can be counted.
            let learned = rows.len() >= cfg.min_band_trips
                && (*regime == Regime::Trip || samples >= cfg.min_band_samples);
            bands.push(Band {
                signal: signal.clone(),
                regime: *regime,
                median: m,
                mad: d,
                p5,
                p95,
                trips: rows.len(),
                samples,
                status: if learned {
                    BandStatus::Learned
                } else {
                    BandStatus::Learning
                },
            });
        }
        // The tagging signals define the cold and warm-up regimes, so a drift there would be
        // circular. They are still banded, and still watched in the warm regimes.
        let r = &cfg.rules;
        let circular = [&r.coolant, &r.rpm, &r.speed].contains(&signal)
            && matches!(regime, Regime::ColdStart | Regime::WarmUp);
        if circular {
            continue;
        }
        let (found, trace) = detect_drift(signal, *regime, rows, cfg);
        dropped_watches += trace
            .events
            .iter()
            .filter(|e| e.kind == EventKind::Dropped)
            .count();
        traces.push(trace);
        anomalies.extend(found);
    }
    cross_check(&mut traces, &anomalies, cfg);
    Report {
        bands,
        traces,
        findings: group(anomalies, cfg),
        dropped_watches,
    }
}

/// Adds the trend's slope and the partners' reading to every trace with an open drift.
fn cross_check(traces: &mut [Trace], anomalies: &[Anomaly], cfg: &Config) {
    for a in anomalies {
        let Some(at) = traces
            .iter()
            .position(|t| t.signal == a.signal && t.regime == a.regime)
        else {
            continue;
        };
        let own = &traces[at];
        let since: Vec<(f64, f64)> = own
            .points
            .iter()
            .filter(|p| p.trip >= a.onset_trip)
            .map(|p| (f64::from(p.trip), p.median))
            .collect();
        let others: Vec<&Trace> = cfg
            .partners
            .iter()
            .filter(|p| p.signal == a.signal && p.regime == a.regime)
            .filter_map(|p| {
                traces
                    .iter()
                    .find(|t| t.signal == p.other && t.regime == p.other_regime)
            })
            .collect();
        let mut readings: Vec<(u32, Reading)> = Vec::new();
        for p in own.points.iter().filter(|p| p.trip >= a.alarm_trip) {
            let reading = read_partners(own, &others, p.trip, cfg);
            if readings.last().map(|r| r.1) != Some(reading) {
                readings.push((p.trip, reading));
            }
        }
        let cross = (!others.is_empty()).then(|| CrossCheck {
            partners: others
                .iter()
                .map(|t| (t.signal.clone(), t.regime))
                .collect(),
            readings,
        });
        let own = &mut traces[at];
        own.per_100_trips = slope(&since).map(|s| s * 100.0);
        own.cross = cross;
    }
}

/// How far the trailing median stands from normal once `trip` was over, in baseline sigmas.
/// `None` until the baseline and one full window after it are in.
fn departure(t: &Trace, trip: u32, cfg: &Config) -> Option<f64> {
    let seen = t.points.partition_point(|p| p.trip <= trip);
    if seen < cfg.baseline_trips + cfg.trend_trips {
        return None;
    }
    Some(((t.points[seen - 1].trend - t.baseline_median) / t.baseline_sigma).abs())
}

fn read_partners(own: &Trace, others: &[&Trace], trip: u32, cfg: &Config) -> Reading {
    let z: Vec<Option<f64>> = others.iter().map(|t| departure(t, trip, cfg)).collect();
    if z.iter().flatten().any(|z| *z >= cfg.moved_sigma) {
        return Reading::Together;
    }
    // Only a sensor that has itself clearly moved can be said to have moved alone: early on,
    // a partner that is about to follow looks the same as one that never will.
    let moved = departure(own, trip, cfg).is_some_and(|z| z >= cfg.moved_sigma);
    if moved && z.iter().all(|z| z.is_some_and(|z| z < cfg.still_sigma)) {
        Reading::Alone
    } else {
        Reading::Unclear
    }
}

/// CUSUM and EWMA state while scanning one series.
#[derive(Clone, Copy, Default)]
struct Scan {
    s_hi: f64,
    s_lo: f64,
    ewma: f64,
}

/// Scans one series. A CUSUM alarm backed by the EWMA raises a `Watch`. It is promoted to
/// `Confirmed` if the same drift is still beyond the CUSUM limit and the EWMA limit
/// `confirm_trips` trips later, and is dropped (and the scan restarted) if it is not. With
/// fewer than `confirm_trips` trips after the alarm it stays an open `Watch`.
/// Returns the surviving anomaly, if any, and the trace of the whole scan.
fn detect_drift(
    signal: &str,
    regime: Regime,
    rows: &[TripStat],
    cfg: &Config,
) -> (Option<Anomaly>, Trace) {
    let learning = rows.len() <= cfg.baseline_trips;
    let base: Vec<f64> = rows[..cfg.baseline_trips.min(rows.len())]
        .iter()
        .map(|r| r.median)
        .collect();
    let mut trace = Trace {
        signal: signal.into(),
        regime,
        baseline_trips: base.len(),
        baseline_median: median(&base).unwrap_or(f64::NAN),
        baseline_p5: percentile(&base, 5.0).unwrap_or(f64::NAN),
        baseline_p95: percentile(&base, 95.0).unwrap_or(f64::NAN),
        points: rows
            .iter()
            .enumerate()
            .map(|(i, r)| {
                let from = (i + 1).saturating_sub(cfg.trend_trips);
                let window: Vec<f64> = rows[from..=i].iter().map(|r| r.median).collect();
                TracePoint {
                    trip: r.trip,
                    median: r.median,
                    samples: r.samples,
                    evidence: 0.0,
                    trend: median(&window).unwrap_or(r.median),
                }
            })
            .collect(),
        events: Vec::new(),
        baseline_sigma: f64::NAN,
        per_100_trips: None,
        cross: None,
    };
    let (false, Some(mu), Some(base_mad)) = (learning, median(&base), mad(&base)) else {
        return (None, trace);
    };
    trace.events.push(Event {
        trip: rows[cfg.baseline_trips - 1].trip,
        kind: EventKind::Learned,
    });
    // With a dozen baseline trips the MAD alone is a noisy, often too small, scale and makes
    // CUSUM cry wolf. Taking the larger of it and the sample deviation costs little power.
    let mean = base.iter().sum::<f64>() / base.len() as f64;
    let sd =
        (base.iter().map(|x| (x - mean).powi(2)).sum::<f64>() / (base.len() - 1) as f64).sqrt();
    let sigma = (1.4826 * base_mad).max(sd).max(1e-6);
    trace.baseline_sigma = sigma;
    let ewma_sd = (cfg.ewma_lambda / (2.0 - cfg.ewma_lambda)).sqrt();
    let step = |st: &mut Scan, row: &TripStat| {
        let z = ((row.median - mu) / sigma).clamp(-cfg.clamp_sigma, cfg.clamp_sigma);
        st.s_hi = (st.s_hi + z - cfg.cusum_k).max(0.0);
        st.s_lo = (st.s_lo - z - cfg.cusum_k).max(0.0);
        st.ewma = cfg.ewma_lambda * z + (1.0 - cfg.ewma_lambda) * st.ewma;
    };
    // The direction in which the CUSUM is beyond its limit with the EWMA agreeing, if any.
    // Two detectors must agree: a CUSUM alarm the EWMA does not back is usually a baseline
    // that was learned a little off, not a change in the car.
    let alarm = |st: &Scan| -> Option<Direction> {
        if st.ewma.abs() / ewma_sd <= cfg.ewma_limit {
            return None;
        }
        if st.s_hi > cfg.cusum_h && st.ewma > 0.0 {
            Some(Direction::Up)
        } else if st.s_lo > cfg.cusum_h && st.ewma < 0.0 {
            Some(Direction::Down)
        } else {
            None
        }
    };
    // The lower of the two detectors, each as a share of its limit, in the leaning direction.
    let evidence = |st: &Scan| -> f64 {
        let lean = st.ewma / ewma_sd / cfg.ewma_limit;
        let up = (st.s_hi / cfg.cusum_h).min(lean);
        let down = (st.s_lo / cfg.cusum_h).min(-lean);
        up.max(down).max(0.0)
    };
    let mut st = Scan::default();
    // The onset is the first trip after the relevant sum was last at zero.
    let (mut onset_hi, mut onset_lo) = (cfg.baseline_trips, cfg.baseline_trips);
    let mut i = cfg.baseline_trips;
    while i < rows.len() {
        if st.s_hi == 0.0 {
            onset_hi = i;
        }
        if st.s_lo == 0.0 {
            onset_lo = i;
        }
        step(&mut st, &rows[i]);
        trace.points[i].evidence = evidence(&st);
        let Some(dir) = alarm(&st) else {
            i += 1;
            continue;
        };
        let onset = if dir == Direction::Up {
            onset_hi
        } else {
            onset_lo
        };
        let alarm_idx = i;
        let mut level = Level::Watch;
        trace.events.extend([
            Event {
                trip: rows[onset].trip,
                kind: EventKind::Onset,
            },
            Event {
                trip: rows[alarm_idx].trip,
                kind: EventKind::Watch,
            },
        ]);
        if alarm_idx + cfg.confirm_trips < rows.len() {
            let mut ahead = st;
            for row in &rows[alarm_idx + 1..=alarm_idx + cfg.confirm_trips] {
                step(&mut ahead, row);
            }
            let settled = rows[alarm_idx + cfg.confirm_trips].trip;
            if alarm(&ahead) == Some(dir) {
                level = Level::Confirmed;
                trace.events.push(Event {
                    trip: settled,
                    kind: EventKind::Confirmed,
                });
            } else {
                trace.events.push(Event {
                    trip: settled,
                    kind: EventKind::Dropped,
                });
                st = Scan::default();
                i = alarm_idx + 1;
                continue;
            }
        }
        let level_z = st.ewma.abs() / ewma_sd;
        // The finding is settled; keep recording so the trace runs to the newest trip.
        for (row, point) in rows.iter().zip(&mut trace.points).skip(alarm_idx + 1) {
            step(&mut st, row);
            point.evidence = evidence(&st);
        }
        let evidence = rows[onset..=alarm_idx]
            .iter()
            .map(|r| EvidenceRef {
                trip: r.trip,
                signal: signal.into(),
                regime,
                t_start: r.t_start,
                t_end: r.t_end,
                samples: r.samples,
                median: r.median,
            })
            .collect();
        return (
            Some(Anomaly {
                signal: signal.into(),
                regime,
                direction: dir,
                baseline_median: mu,
                baseline_sigma: sigma,
                baseline_p5: trace.baseline_p5,
                baseline_p95: trace.baseline_p95,
                onset_trip: rows[onset].trip,
                alarm_trip: rows[alarm_idx].trip,
                recent_median: rows[alarm_idx].median,
                latest_trip: rows[rows.len() - 1].trip,
                latest_median: rows[rows.len() - 1].median,
                ewma_corroborates: level_z > cfg.ewma_limit * 1.5,
                level,
                evidence,
            }),
            trace,
        );
    }
    (None, trace)
}

fn group(mut anomalies: Vec<Anomaly>, cfg: &Config) -> Vec<Finding> {
    anomalies.sort_by(|a, b| {
        (a.alarm_trip, &a.signal, a.regime).cmp(&(b.alarm_trip, &b.signal, b.regime))
    });
    let n = anomalies.len();
    let mut parent: Vec<usize> = (0..n).collect();
    fn find(p: &mut [usize], i: usize) -> usize {
        if p[i] != i {
            let r = find(p, p[i]);
            p[i] = r;
        }
        p[i]
    }
    let related = |a: &str, b: &str| {
        a == b
            || cfg
                .related
                .iter()
                .any(|g| g.iter().any(|x| x == a) && g.iter().any(|x| x == b))
    };
    for i in 0..n {
        for j in i + 1..n {
            let (a, b) = (&anomalies[i], &anomalies[j]);
            let near = a.alarm_trip.abs_diff(b.alarm_trip) as usize <= cfg.group_window_trips;
            if related(&a.signal, &b.signal) || (a.regime == b.regime && near) {
                let (ri, rj) = (find(&mut parent, i), find(&mut parent, j));
                parent[ri.max(rj)] = ri.min(rj);
            }
        }
    }
    let mut groups: BTreeMap<usize, Vec<Anomaly>> = BTreeMap::new();
    for (i, a) in anomalies.into_iter().enumerate() {
        let root = find(&mut parent, i);
        groups.entry(root).or_default().push(a);
    }
    let mut findings: Vec<Finding> = groups
        .into_values()
        .map(|an| {
            let first_trip = an.iter().map(|a| a.onset_trip).min().unwrap_or(0);
            let alarm_trip = an.iter().map(|a| a.alarm_trip).min().unwrap_or(0);
            let confirmed = an.iter().any(|a| a.level == Level::Confirmed);
            let lead = &an[0];
            let dir = match lead.direction {
                Direction::Up => "risen",
                Direction::Down => "fallen",
            };
            let title = if an.len() == 1 {
                format!("{} ({}) has {} from its usual range", lead.signal, lead.regime.label(), dir)
            } else {
                format!("{} related signals have left their usual range, led by {}", an.len(), lead.signal)
            };
            let rule = an
                .iter()
                .map(|a| {
                    format!(
                        "{} in {}: CUSUM (k={}, h={}) with EWMA beyond {} sigma, on per-trip medians against a baseline median of {:.3} \
                         (sigma {:.3}, first {} trips) crossed at trip {}; onset trip {}; median {:.3} at the alarm and {:.3} at trip {}, the newest; {}",
                        a.signal, a.regime.label(), cfg.cusum_k, cfg.cusum_h, cfg.ewma_limit, a.baseline_median,
                        a.baseline_sigma, cfg.baseline_trips, a.alarm_trip, a.onset_trip, a.recent_median,
                        a.latest_median, a.latest_trip,
                        match a.level { Level::Confirmed => format!("confirmed: still beyond both limits {} trips after the alarm", cfg.confirm_trips), Level::Watch => format!("watch: not yet {} further trips to confirm", cfg.confirm_trips) }
                    )
                })
                .collect::<Vec<_>>()
                .join("; ");
            Finding {
                id: String::new(),
                title,
                level: if confirmed { Level::Confirmed } else { Level::Watch },
                first_trip,
                alarm_trip,
                anomalies: an,
                rule,
            }
        })
        .collect();
    findings.sort_by(|a, b| (a.alarm_trip, &a.title).cmp(&(b.alarm_trip, &b.title)));
    for (i, f) in findings.iter_mut().enumerate() {
        f.id = format!("F-{:03}", i + 1);
    }
    findings
}

#[cfg(test)]
mod tests {
    use super::synth::*;
    use super::*;

    /// Stated detection bound: every injected drift is a finding within this many trips
    /// of its onset, at the default config and the magnitudes in `Drift::standard`.
    const MAX_TRIPS_TO_DETECT: u32 = 12;
    const ONSET: u32 = 30;
    const TRIPS: u32 = 60;

    #[test]
    fn statistics_are_robust_and_exact() {
        assert_eq!(median(&[3.0, 1.0, 2.0]), Some(2.0));
        assert_eq!(median(&[1.0, 2.0, 3.0, 4.0]), Some(2.5));
        assert_eq!(mad(&[1.0, 2.0, 3.0, 4.0, 100.0]), Some(1.0));
        assert_eq!(percentile(&[0.0, 10.0], 95.0), Some(9.5));
        assert_eq!(median(&[]), None);
    }

    #[test]
    fn regimes_follow_the_rules() {
        let rules = RegimeRules::default();
        let mk = |c, r, s| {
            let mut t = Trip::default();
            for (n, v) in [
                ("coolant_temperature", c),
                ("engine_rpm", r),
                ("vehicle_speed", s),
            ] {
                t.signals.insert(n.into(), vec![Point { t: 0.0, v }]);
            }
            regime_at(&t, &rules, 1.0)
        };
        assert_eq!(mk(20.0, 1200.0, 0.0), Some(Regime::ColdStart));
        assert_eq!(mk(60.0, 1500.0, 20.0), Some(Regime::WarmUp));
        assert_eq!(mk(90.0, 850.0, 0.0), Some(Regime::WarmIdle));
        assert_eq!(mk(90.0, 2000.0, 50.0), Some(Regime::Cruise));
        assert_eq!(mk(90.0, 3500.0, 90.0), Some(Regime::HighLoad));
        assert_eq!(regime_at(&Trip::default(), &rules, 1.0), None);
    }

    #[test]
    fn unmodified_fixtures_produce_no_findings() {
        for seed in 1..=40 {
            let trips = generate(seed, TRIPS, &[]);
            let r = analyse(&trips, &Config::default());
            assert!(
                r.findings.is_empty(),
                "seed {seed}: {:?}",
                r.findings.iter().map(|f| &f.title).collect::<Vec<_>>()
            );
            assert!(!r.bands.is_empty());
        }
    }

    #[test]
    fn each_injected_drift_is_found_within_the_stated_bound() {
        for kind in DriftKind::ALL {
            for seed in 1..=20 {
                let trips = generate(seed, TRIPS, &[Drift::standard(kind, ONSET)]);
                let r = analyse(&trips, &Config::default());
                let hit = r
                    .findings
                    .iter()
                    .flat_map(|f| f.anomalies.iter())
                    .find(|a| a.signal == kind.signal())
                    .unwrap_or_else(|| panic!("{kind:?} seed {seed}: not detected"));
                assert!(
                    hit.alarm_trip >= ONSET,
                    "{kind:?} seed {seed}: alarm before onset"
                );
                assert!(
                    hit.alarm_trip - ONSET < MAX_TRIPS_TO_DETECT,
                    "{kind:?} seed {seed}: alarm at trip {} (onset {ONSET})",
                    hit.alarm_trip
                );
                assert_eq!(hit.direction, Direction::Up);
                // Nothing unrelated is flagged. A longer warm-up legitimately also moves the
                // coolant trace in the warm regimes.
                let knock_on = kind == DriftKind::LongerWarmup;
                assert!(r.findings.iter().flat_map(|f| f.anomalies.iter()).all(|a| {
                    a.signal == kind.signal() || (knock_on && a.signal == "coolant_temperature")
                }));
            }
        }
    }

    /// Measured on 200 unmodified synthetic seeds at the default sensitivity. Watch-level
    /// false findings are accepted (the owner wants early notice); confirmed must be zero.
    #[test]
    fn false_rates_on_200_unmodified_seeds() {
        let (mut raised, mut open_watch, mut confirmed, mut dropped) = (0, 0, 0, 0);
        for seed in 1..=200 {
            let r = analyse(&generate(seed, TRIPS, &[]), &Config::default());
            dropped += r.dropped_watches;
            let w = r
                .findings
                .iter()
                .filter(|f| f.level == Level::Watch)
                .count();
            let c = r
                .findings
                .iter()
                .filter(|f| f.level == Level::Confirmed)
                .count();
            open_watch += usize::from(w > 0);
            confirmed += usize::from(c > 0);
            raised += usize::from(w + c > 0 || r.dropped_watches > 0);
        }
        println!("FALSE RATES over 200 seeds: raised-ever {raised}, still-open watch {open_watch}, confirmed {confirmed}, dropped alarms {dropped}");
        assert_eq!(confirmed, 0, "confirmed findings on unmodified data");
    }

    #[test]
    fn drifts_become_confirmed_and_a_late_alarm_stays_an_open_watch() {
        for kind in DriftKind::ALL {
            for seed in 1..=10 {
                let trips = generate(seed, TRIPS, &[Drift::standard(kind, ONSET)]);
                let r = analyse(&trips, &Config::default());
                let a = r
                    .findings
                    .iter()
                    .flat_map(|f| f.anomalies.iter())
                    .find(|a| a.signal == kind.signal())
                    .unwrap();
                assert_eq!(a.level, Level::Confirmed, "{kind:?} seed {seed}");
            }
        }
        // End the data right after the alarm: not enough later trips to confirm, so it is a watch.
        let cfg = Config::default();
        let full = generate(1, TRIPS, &[Drift::standard(DriftKind::FuelTrimRise, ONSET)]);
        let alarm = analyse(&full, &cfg).findings[0].alarm_trip;
        let cut = analyse(&full[..=alarm as usize], &cfg);
        assert!(cut.findings.iter().all(|f| f.level == Level::Watch));
        assert!(!cut.findings.is_empty());
    }

    #[test]
    fn a_drift_that_stops_is_dropped_not_confirmed() {
        // A level shift for eight trips, then back to normal: raised as a watch, then dropped.
        let mut trips = generate(4, TRIPS, &[]);
        for t in &mut trips[40..48] {
            for p in t.signals.get_mut("long_term_fuel_trim").unwrap() {
                p.v += 3.0;
            }
        }
        let r = analyse(&trips, &Config::default());
        assert!(r.findings.iter().all(|f| f
            .anomalies
            .iter()
            .all(|a| a.signal != "long_term_fuel_trim")));
        assert!(r.dropped_watches >= 1);
    }

    #[test]
    fn every_finding_links_to_evidence_that_recomputes() {
        let drifts: Vec<Drift> = DriftKind::ALL
            .iter()
            .map(|k| Drift::standard(*k, ONSET))
            .collect();
        let trips = generate(7, TRIPS, &drifts);
        let cfg = Config::default();
        let r = analyse(&trips, &cfg);
        assert!(!r.findings.is_empty());
        for f in &r.findings {
            assert!(f.evidence().count() > 0, "{} has no evidence", f.id);
            assert!(f.rule.contains("CUSUM"));
            for e in f.evidence() {
                let trip = trips
                    .iter()
                    .find(|t| t.id == e.trip)
                    .expect("evidence trip exists");
                let got = if e.regime == Regime::Trip {
                    trip.metrics[&e.signal]
                } else {
                    let vals: Vec<f64> = trip.signals[&e.signal]
                        .iter()
                        .filter(|p| p.t >= e.t_start && p.t <= e.t_end)
                        .filter(|p| regime_at(trip, &cfg.rules, p.t) == Some(e.regime))
                        .map(|p| p.v)
                        .collect();
                    assert_eq!(vals.len(), e.samples);
                    median(&vals).unwrap()
                };
                assert_eq!(got, e.median, "{} evidence does not recompute", f.id);
            }
        }
    }

    #[test]
    fn one_signal_in_several_regimes_is_one_finding() {
        let trips = generate(3, TRIPS, &[Drift::standard(DriftKind::ClutchCreep, ONSET)]);
        let r = analyse(&trips, &Config::default());
        let regimes: Vec<_> = r
            .findings
            .iter()
            .flat_map(|f| f.anomalies.iter())
            .map(|a| a.regime)
            .collect();
        assert!(
            regimes.len() >= 2,
            "clutch point is read in more than one regime"
        );
        assert_eq!(r.findings.len(), 1, "same signal, one finding");
        assert_eq!(r.findings[0].id, "F-001");
    }

    #[test]
    fn declared_related_signals_group_and_unrelated_stay_apart() {
        let drifts = [
            Drift::standard(DriftKind::FuelTrimRise, ONSET),
            Drift::standard(DriftKind::LongerWarmup, ONSET),
        ];
        let trips = generate(5, TRIPS, &drifts);
        let apart = analyse(&trips, &Config::default());
        assert!(
            apart.findings.len() >= 2,
            "different regimes and signals are not merged by default"
        );
        let cfg = Config {
            related: vec![vec![
                "long_term_fuel_trim".into(),
                "warmup_duration_s".into(),
                // A longer warm-up also shifts the warm part of the coolant trace.
                "coolant_temperature".into(),
            ]],
            ..Config::default()
        };
        let joined = analyse(&trips, &cfg);
        assert_eq!(
            joined.findings.len(),
            1,
            "{:?}",
            joined
                .findings
                .iter()
                .flat_map(|f| f.anomalies.iter())
                .map(|a| (&a.signal, a.regime, a.alarm_trip))
                .collect::<Vec<_>>()
        );
        assert!(joined.findings[0].anomalies.len() >= 2);
    }

    #[test]
    fn a_single_spike_never_raises_a_finding() {
        let mut trips = generate(9, TRIPS, &[]);
        let t = &mut trips[25];
        for p in t.signals.get_mut("long_term_fuel_trim").unwrap() {
            p.v += 50.0;
        }
        t.metrics.insert("warmup_duration_s".into(), 5000.0);
        assert!(analyse(&trips, &Config::default()).findings.is_empty());
    }

    #[test]
    fn bands_are_learning_until_enough_trips() {
        let few = analyse(&generate(1, 4, &[]), &Config::default());
        assert!(few.bands.iter().all(|b| b.status == BandStatus::Learning));
        let many = analyse(&generate(1, 20, &[]), &Config::default());
        let b = many
            .bands
            .iter()
            .find(|b| b.signal == "long_term_fuel_trim" && b.regime == Regime::WarmIdle)
            .unwrap();
        assert_eq!(b.status, BandStatus::Learned);
        assert!(b.p5 <= b.median && b.median <= b.p95);
        // One number per trip must not leave a metric learning for ever.
        let metric = many
            .bands
            .iter()
            .find(|b| b.regime == Regime::Trip)
            .unwrap();
        assert_eq!(metric.status, BandStatus::Learned);
    }

    fn events(t: &Trace, kind: EventKind) -> Vec<u32> {
        t.events
            .iter()
            .filter(|e| e.kind == kind)
            .map(|e| e.trip)
            .collect()
    }

    #[test]
    fn a_trace_agrees_with_the_finding_it_explains() {
        let trips = generate(
            11,
            TRIPS,
            &[Drift::standard(DriftKind::FuelTrimRise, ONSET)],
        );
        let r = analyse(&trips, &Config::default());
        let a = &r.findings[0].anomalies[0];
        let t = r
            .traces
            .iter()
            .find(|t| t.signal == a.signal && t.regime == a.regime)
            .unwrap();
        assert_eq!(events(t, EventKind::Onset), [a.onset_trip]);
        assert_eq!(events(t, EventKind::Watch), [a.alarm_trip]);
        assert_eq!(events(t, EventKind::Confirmed), [a.alarm_trip + 4]);
        // The evidence passes its limit at the alarm and not before.
        let crossed = t.points.iter().find(|p| p.evidence > 1.0).unwrap();
        assert_eq!(crossed.trip, a.alarm_trip);
        assert_eq!(t.points.len(), TRIPS as usize);
        // "Now" is the newest trip. The drift went on well past the value at the alarm.
        assert_eq!(a.latest_trip, TRIPS - 1);
        assert_eq!(a.latest_median, t.points.last().unwrap().median);
        assert!(a.latest_median > a.recent_median + 2.0);
    }

    #[test]
    fn a_dropped_watch_and_a_steady_signal_are_both_traced() {
        let mut blip = Drift::standard(DriftKind::ClutchCreep, 38);
        blip.until = Some(48);
        let r = analyse(&generate(11, TRIPS, &[blip]), &Config::default());
        assert!(r.findings.is_empty());
        let clutch: Vec<&Trace> = r
            .traces
            .iter()
            .filter(|t| t.signal == "clutch_engagement_point")
            .collect();
        assert!(clutch
            .iter()
            .any(|t| !events(t, EventKind::Dropped).is_empty()));
        assert_eq!(
            r.dropped_watches,
            r.traces
                .iter()
                .map(|t| events(t, EventKind::Dropped).len())
                .sum::<usize>()
        );
        let steady = r
            .traces
            .iter()
            .find(|t| t.signal == "long_term_fuel_trim")
            .unwrap();
        assert_eq!(steady.events.len(), 1, "learned, and nothing since");
        assert!(steady.points.iter().all(|p| p.evidence <= 1.0));
        // Too few trips: a trace that is still learning, with no events.
        let few = analyse(&generate(4, 10, &[]), &Config::default());
        assert!(few.traces.iter().all(|t| t.events.is_empty()));
    }

    /// The partner table the demo uses: another sensor that sees the same part of the car.
    fn with_partners() -> Config {
        let pair = |a: &str, ra, b: &str, rb| Partner {
            signal: a.into(),
            regime: ra,
            other: b.into(),
            other_regime: rb,
        };
        use Regime::*;
        Config {
            partners: vec![
                pair(
                    "coolant_temperature",
                    Cruise,
                    "radiator_outlet_temperature",
                    Cruise,
                ),
                pair(
                    "long_term_fuel_trim",
                    WarmIdle,
                    "intake_manifold_pressure",
                    WarmIdle,
                ),
            ],
            ..Config::default()
        }
    }

    fn final_reading(drifts: &[Drift], seed: u64, signal: &str, regime: Regime) -> Option<Reading> {
        let report = analyse(&generate(seed, 160, drifts), &with_partners());
        let trace = report
            .traces
            .iter()
            .find(|t| t.signal == signal && t.regime == regime)
            .expect("traced");
        trace
            .cross
            .as_ref()
            .and_then(|c| c.readings.last().map(|r| r.1))
    }

    /// ADR-018 has the rates over 100 seeds. The odd one out is why the app says a reading
    /// "points to" the sensor or the car, and never that it is the cause.
    #[test]
    fn a_sensor_that_moves_alone_is_told_from_a_car_that_changed() {
        let right = |kind, signal: &str, regime, expected| {
            (0..20)
                .filter(|&seed| {
                    final_reading(&[Drift::standard(kind, 60)], seed, signal, regime)
                        == Some(expected)
                })
                .count()
        };
        let sensor = right(
            DriftKind::CoolantSensorAgeing,
            "coolant_temperature",
            Regime::Cruise,
            Reading::Alone,
        );
        let car = right(
            DriftKind::InletAirLeak,
            "long_term_fuel_trim",
            Regime::WarmIdle,
            Reading::Together,
        );
        assert!(sensor >= 18, "sensor {sensor} of 20");
        assert!(car >= 18, "car {car} of 20");
    }

    #[test]
    fn a_steady_car_has_no_cross_check_and_no_slope() {
        let report = analyse(&generate(4, 60, &[]), &with_partners());
        assert!(report
            .traces
            .iter()
            .all(|t| t.cross.is_none() && t.per_100_trips.is_none()));
    }

    #[test]
    fn without_a_partner_nothing_is_claimed() {
        let trips = generate(
            3,
            160,
            &[Drift::standard(DriftKind::CoolantSensorAgeing, 60)],
        );
        let report = analyse(&trips, &Config::default());
        assert!(!report.findings.is_empty());
        assert!(report.traces.iter().all(|t| t.cross.is_none()));
    }

    #[test]
    fn the_trend_never_looks_ahead_and_the_slope_recovers_the_drift() {
        let trips = generate(
            5,
            160,
            &[Drift::standard(DriftKind::CoolantSensorAgeing, 60)],
        );
        let cfg = with_partners();
        let pick = |r: &Report| {
            r.traces
                .iter()
                .find(|t| t.signal == "coolant_temperature" && t.regime == Regime::Cruise)
                .unwrap()
                .clone()
        };
        let whole = pick(&analyse(&trips, &cfg));
        let early = pick(&analyse(&trips[..100], &cfg));
        for (a, b) in early.points.iter().zip(&whole.points) {
            assert_eq!(a.trend, b.trend);
        }
        let injected = Drift::standard(DriftKind::CoolantSensorAgeing, 60).per_trip * 100.0;
        let slope = whole.per_100_trips.unwrap();
        assert!(
            (slope - injected).abs() < 0.2 * injected.abs(),
            "{slope} vs {injected}"
        );
        assert_eq!(super::slope(&[(0.0, 1.0); 3]), None);
    }

    #[test]
    fn analysis_is_deterministic() {
        let drifts = [Drift::standard(DriftKind::FuelTrimRise, ONSET)];
        let a = analyse(&generate(2, TRIPS, &drifts), &Config::default());
        let b = analyse(&generate(2, TRIPS, &drifts), &Config::default());
        assert_eq!(a.findings, b.findings);
        assert_eq!(a.bands, b.bands);
    }
}
