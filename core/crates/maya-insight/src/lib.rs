//! Findings engine (PRD section 7): regime segmentation, personal bands, drift detection
//! (CUSUM with an EWMA check) and grouping of related anomalies into one finding.
//!
//! It works on abstract named time series, so it does not depend on how signals are decoded.
//! It is deterministic: the same trips and config give the same report, with no randomness
//! and no model. Findings only ever add a "watch" or "drifting" note. There is deliberately
//! no input for manufacturer fault state and nothing here can suppress one.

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
    pub group_window_trips: usize,
    /// Signals declared related (one finding even across regimes and onset times).
    pub related: Vec<Vec<String>>,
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
            group_window_trips: 3,
            related: Vec::new(),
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
    pub onset_trip: u32,
    pub alarm_trip: u32,
    pub recent_median: f64,
    /// Whether the EWMA is well past its limit (1.5 times) at the alarm trip. Every finding
    /// already needed the EWMA beyond its limit.
    pub ewma_corroborates: bool,
    pub evidence: Vec<EvidenceRef>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
pub enum Severity {
    Watch,
    Drifting,
}

#[derive(Debug, Clone, PartialEq)]
pub struct Finding {
    pub id: String,
    pub title: String,
    pub severity: Severity,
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

#[derive(Debug, Clone, Default)]
pub struct Report {
    pub bands: Vec<Band>,
    pub findings: Vec<Finding>,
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

// ---------------------------------------------------------------- analysis

pub fn analyse(trips: &[Trip], cfg: &Config) -> Report {
    let stats = trip_stats(trips, cfg);
    let mut bands = Vec::new();
    let mut anomalies = Vec::new();
    for ((signal, regime), rows) in &stats {
        let medians: Vec<f64> = rows.iter().map(|r| r.median).collect();
        let samples: usize = rows.iter().map(|r| r.samples).sum();
        if let (Some(m), Some(d), Some(p5), Some(p95)) = (
            median(&medians),
            mad(&medians),
            percentile(&medians, 5.0),
            percentile(&medians, 95.0),
        ) {
            let learned = rows.len() >= cfg.min_band_trips && samples >= cfg.min_band_samples;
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
        if let Some(a) = detect_drift(signal, *regime, rows, cfg) {
            anomalies.push(a);
        }
    }
    Report {
        bands,
        findings: group(anomalies, cfg),
    }
}

fn detect_drift(signal: &str, regime: Regime, rows: &[TripStat], cfg: &Config) -> Option<Anomaly> {
    if rows.len() <= cfg.baseline_trips {
        return None;
    }
    let base: Vec<f64> = rows[..cfg.baseline_trips]
        .iter()
        .map(|r| r.median)
        .collect();
    let mu = median(&base)?;
    // With a dozen baseline trips the MAD alone is a noisy, often too small, scale and makes
    // CUSUM cry wolf. Taking the larger of it and the sample deviation costs little power.
    let mean = base.iter().sum::<f64>() / base.len() as f64;
    let sd =
        (base.iter().map(|x| (x - mean).powi(2)).sum::<f64>() / (base.len() - 1) as f64).sqrt();
    let sigma = (1.4826 * mad(&base)?).max(sd).max(1e-6);
    let (mut s_hi, mut s_lo, mut ewma) = (0.0f64, 0.0f64, 0.0f64);
    let (mut onset_hi, mut onset_lo) = (cfg.baseline_trips, cfg.baseline_trips);
    let ewma_sd = (cfg.ewma_lambda / (2.0 - cfg.ewma_lambda)).sqrt();
    for (i, row) in rows.iter().enumerate().skip(cfg.baseline_trips) {
        let z = ((row.median - mu) / sigma).clamp(-cfg.clamp_sigma, cfg.clamp_sigma);
        if s_hi == 0.0 {
            onset_hi = i;
        }
        if s_lo == 0.0 {
            onset_lo = i;
        }
        s_hi = (s_hi + z - cfg.cusum_k).max(0.0);
        s_lo = (s_lo - z - cfg.cusum_k).max(0.0);
        ewma = cfg.ewma_lambda * z + (1.0 - cfg.ewma_lambda) * ewma;
        let up = s_hi > cfg.cusum_h;
        let level = ewma.abs() / ewma_sd;
        // Two detectors must agree: a CUSUM alarm that the EWMA does not back is usually a
        // baseline that was learned a little off, not a change in the car.
        if (up || s_lo > cfg.cusum_h) && level > cfg.ewma_limit {
            let onset = if up { onset_hi } else { onset_lo };
            let evidence = rows[onset..=i]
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
            return Some(Anomaly {
                signal: signal.into(),
                regime,
                direction: if up { Direction::Up } else { Direction::Down },
                baseline_median: mu,
                baseline_sigma: sigma,
                onset_trip: rows[onset].trip,
                alarm_trip: row.trip,
                recent_median: row.median,
                ewma_corroborates: level > cfg.ewma_limit * 1.5,
                evidence,
            });
        }
    }
    None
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
            let drifting = an.iter().any(|a| a.ewma_corroborates);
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
                         (sigma {:.3}, first {} trips) crossed at trip {}; onset trip {}; latest median {:.3}",
                        a.signal, a.regime.label(), cfg.cusum_k, cfg.cusum_h, cfg.ewma_limit, a.baseline_median,
                        a.baseline_sigma, cfg.baseline_trips, a.alarm_trip, a.onset_trip, a.recent_median
                    )
                })
                .collect::<Vec<_>>()
                .join("; ");
            Finding {
                id: String::new(),
                title,
                severity: if drifting { Severity::Drifting } else { Severity::Watch },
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
