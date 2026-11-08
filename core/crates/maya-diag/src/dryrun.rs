//! Stage 2 dry run (ADR-015): given traffic Maya only *listened* to, show exactly which
//! frames each catalogue operation would send, and check each against the observed bus.
//! Nothing is sent. This is analysis over recorded or passively captured frames.

use crate::catalogue::{Operation, Stage};
use crate::isotp::{self, Frame};
use crate::predict::{self, OutcomeHistory};

/// One frame Maya observed. Only timing and addressing matter here.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct ObservedFrame {
    pub timestamp_ns: u64,
    pub id: u32,
    pub extended: bool,
    pub dlc: u8,
}

/// Whether the bus rate is known, or only assumed.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Bitrate {
    /// A configured default, as for a replayed recording. Not evidence.
    Assumed(u32),
    /// Valid traffic was received live, in listen-only mode, at this rate.
    Confirmed(u32),
}

impl Bitrate {
    pub fn bps(self) -> u32 {
        match self {
            Bitrate::Assumed(b) | Bitrate::Confirmed(b) => b,
        }
    }
}

/// Upper bound on total bus load once Maya's requests are added (C4).
pub const LOAD_CEILING: f64 = 0.40;
/// Diagnostic CAN IDs on VAG/OBD buses live in this range.
pub const DIAG_ID_RANGE: std::ops::RangeInclusive<u32> = 0x700..=0x7FF;
/// Enough passive traffic to trust the analysis: at least this many frames over this span.
pub const MIN_FRAMES: usize = 100;
pub const MIN_SPAN_MS: f64 = 1_000.0;

#[derive(Debug, Clone, PartialEq)]
pub struct Check {
    pub name: &'static str,
    pub passed: bool,
    pub detail: String,
}

#[derive(Debug, Clone, PartialEq)]
pub struct OperationPlan {
    pub id: &'static str,
    pub description: &'static str,
    pub request_id: u16,
    pub response_id: u16,
    /// The exact frames that would go on the bus.
    pub frames: Vec<Frame>,
    pub confidence: f64,
    pub threshold: f64,
    pub checks: Vec<Check>,
}

impl OperationPlan {
    pub fn ready(&self) -> bool {
        self.checks.iter().all(|c| c.passed)
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct DryRunReport {
    pub bitrate: Bitrate,
    pub observed_frames: usize,
    pub observed_ids: usize,
    pub span_ms: f64,
    /// Current bus load from the observed traffic, 0…1.
    pub bus_load: Option<f64>,
    /// Diagnostic-range IDs already in use by something else.
    pub diagnostic_ids_seen: Vec<u32>,
    pub operations: Vec<OperationPlan>,
}

impl DryRunReport {
    pub fn ready_count(&self) -> usize {
        self.operations.iter().filter(|o| o.ready()).count()
    }
}

/// ISO 11898 nominal bits for a classic frame, without stuffing (same formula as the app).
pub fn nominal_bits(extended: bool, dlc: u8) -> u32 {
    let base = if extended { 67 } else { 47 };
    base + 8 * u32::from(dlc.min(8))
}

/// Dry run over the seed catalogue.
pub fn dry_run_catalogue(observed: &[ObservedFrame], bitrate: Bitrate) -> DryRunReport {
    dry_run(observed, bitrate, &crate::catalogue::seed())
}

pub fn dry_run(
    observed: &[ObservedFrame],
    bitrate: Bitrate,
    catalogue: &[Operation],
) -> DryRunReport {
    let first = observed.iter().map(|f| f.timestamp_ns).min().unwrap_or(0);
    let last = observed.iter().map(|f| f.timestamp_ns).max().unwrap_or(0);
    let span_ms = (last - first) as f64 / 1_000_000.0;
    let mut ids: Vec<u32> = observed.iter().map(|f| f.id).collect();
    ids.sort_unstable();
    ids.dedup();
    let diagnostic_ids_seen: Vec<u32> = ids
        .iter()
        .copied()
        .filter(|id| DIAG_ID_RANGE.contains(id))
        .collect();

    // Load over the span, counting every frame but the last (N frames, N − 1 intervals).
    let bus_load = (span_ms > 0.0 && observed.len() >= 2).then(|| {
        let mut sorted: Vec<&ObservedFrame> = observed.iter().collect();
        sorted.sort_by_key(|f| f.timestamp_ns);
        let bits: u64 = sorted[..sorted.len() - 1]
            .iter()
            .map(|f| u64::from(nominal_bits(f.extended, f.dlc)))
            .sum();
        bits as f64 / (span_ms / 1_000.0) / f64::from(bitrate.bps())
    });

    let enough_traffic = observed.len() >= MIN_FRAMES && span_ms >= MIN_SPAN_MS;

    let operations = catalogue
        .iter()
        .map(|op| {
            let frames = isotp::segment(&op.request.encode()).unwrap_or_default();
            let prediction = predict::predict(op, OutcomeHistory::default(), Stage::ReadOnly);
            // Our worst case: one request and one single-frame reply, at the 10 per second cap.
            let added = f64::from(2 * nominal_bits(false, 8)) * 10.0 / f64::from(bitrate.bps());
            let request_seen = ids.contains(&u32::from(op.ecu.request_id));
            let response_seen = ids.contains(&u32::from(op.ecu.response_id));
            let others: Vec<String> = diagnostic_ids_seen.iter().map(|id| format!("0x{id:03X}")).collect();
            let checks = vec![
                Check {
                    name: "Bitrate confirmed",
                    passed: matches!(bitrate, Bitrate::Confirmed(_)),
                    detail: match bitrate {
                        Bitrate::Confirmed(b) => format!("{} kbit/s confirmed from live listen-only traffic", b / 1000),
                        Bitrate::Assumed(b) => format!(
                            "{} kbit/s is assumed from the recording's session, not measured. Confirm with a live listen-only capture on the car",
                            b / 1000
                        ),
                    },
                },
                Check {
                    name: "Bus is awake",
                    passed: enough_traffic,
                    detail: format!(
                        "{} frames over {:.0} ms (needs {} over {:.0} ms)",
                        observed.len(),
                        span_ms,
                        MIN_FRAMES,
                        MIN_SPAN_MS
                    ),
                },
                Check {
                    name: "No other diagnostic tester",
                    passed: diagnostic_ids_seen.is_empty(),
                    detail: if others.is_empty() {
                        "No traffic in the diagnostic range 0x700–0x7FF".into()
                    } else {
                        format!("Diagnostic IDs already active: {}. Another tool may be connected", others.join(", "))
                    },
                },
                Check {
                    name: "Request ID free",
                    passed: !request_seen,
                    detail: if request_seen {
                        format!("0x{:03X} is already in use on this bus", op.ecu.request_id)
                    } else {
                        format!("Nothing else sends on 0x{:03X}", op.ecu.request_id)
                    },
                },
                Check {
                    name: "Reply ID quiet",
                    passed: !response_seen,
                    detail: if response_seen {
                        format!("0x{:03X} is already talking: replies could not be told apart", op.ecu.response_id)
                    } else {
                        format!("0x{:03X} is silent until asked", op.ecu.response_id)
                    },
                },
                Check {
                    name: "Bus load headroom",
                    passed: bus_load.is_some_and(|l| l + added <= LOAD_CEILING),
                    detail: match bus_load {
                        Some(l) => format!(
                            "{:.1}% now, {:.2}% added at most, ceiling {:.0}%",
                            l * 100.0,
                            added * 100.0,
                            LOAD_CEILING * 100.0
                        ),
                        None => "Load unknown: too little traffic to measure".into(),
                    },
                },
                Check {
                    name: "Confidence clears the bar",
                    passed: prediction.permits_execution(),
                    detail: format!(
                        "{:.0}% from {:?} evidence, needs {:.0}%",
                        prediction.confidence * 100.0,
                        op.tier,
                        prediction.threshold * 100.0
                    ),
                },
            ];
            OperationPlan {
                id: op.id,
                description: op.description,
                request_id: op.ecu.request_id,
                response_id: op.ecu.response_id,
                frames,
                confidence: prediction.confidence,
                threshold: prediction.threshold,
                checks,
            }
        })
        .collect();

    DryRunReport {
        bitrate,
        observed_frames: observed.len(),
        observed_ids: ids.len(),
        span_ms,
        bus_load,
        diagnostic_ids_seen,
        operations,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::catalogue::{find, seed};

    fn periodic(id: u32, period_ms: u64, count: u64) -> Vec<ObservedFrame> {
        (0..count)
            .map(|i| ObservedFrame {
                timestamp_ns: i * period_ms * 1_000_000,
                id,
                extended: false,
                dlc: 8,
            })
            .collect()
    }

    fn quiet_bus() -> Vec<ObservedFrame> {
        let mut f = periodic(0x086, 10, 200);
        f.extend(periodic(0x3C0, 100, 20));
        f
    }

    fn check<'a>(report: &'a DryRunReport, op: &str, name: &str) -> &'a Check {
        report
            .operations
            .iter()
            .find(|o| o.id == op)
            .unwrap()
            .checks
            .iter()
            .find(|c| c.name == name)
            .unwrap()
    }

    #[test]
    fn a_quiet_confirmed_bus_is_ready_for_standard_reads() {
        let r = dry_run(&quiet_bus(), Bitrate::Confirmed(500_000), &seed());
        let part = r
            .operations
            .iter()
            .find(|o| o.id == "gateway.part_number")
            .unwrap();
        assert!(part.ready(), "{:?}", part.checks);
        assert_eq!(
            part.frames,
            vec![[0x03, 0x22, 0xF1, 0x87, 0xAA, 0xAA, 0xAA, 0xAA]]
        );
        assert!(!check(&r, "gateway.asam_dataset", "Confidence clears the bar").passed);
        assert!(r.bus_load.unwrap() > 0.0 && r.bus_load.unwrap() < 0.1);
    }

    #[test]
    fn a_replay_never_confirms_the_bitrate() {
        let r = dry_run(&quiet_bus(), Bitrate::Assumed(500_000), &seed());
        assert_eq!(r.ready_count(), 0);
        assert!(check(&r, "gateway.part_number", "Bitrate confirmed")
            .detail
            .contains("assumed"));
    }

    #[test]
    fn another_tester_blocks_every_operation() {
        let mut frames = quiet_bus();
        frames.extend(periodic(0x710, 200, 10));
        frames.extend(periodic(0x77A, 200, 10));
        let r = dry_run(&frames, Bitrate::Confirmed(500_000), &seed());
        assert_eq!(r.ready_count(), 0);
        assert_eq!(r.diagnostic_ids_seen, vec![0x710, 0x77A]);
        assert!(!check(&r, "gateway.part_number", "Request ID free").passed);
        assert!(!check(&r, "gateway.part_number", "Reply ID quiet").passed);
        assert!(!check(&r, "engine.dtcs_confirmed", "No other diagnostic tester").passed);
    }

    #[test]
    fn too_little_traffic_or_too_much_load_blocks() {
        let r = dry_run(
            &periodic(0x086, 10, 20),
            Bitrate::Confirmed(500_000),
            &seed(),
        );
        assert!(!check(&r, "gateway.vin", "Bus is awake").passed);
        let empty = dry_run(&[], Bitrate::Confirmed(500_000), &seed());
        assert!(empty.bus_load.is_none());
        assert!(!check(&empty, "gateway.vin", "Bus load headroom").passed);
        // A frame every 0.25 ms at 500 kbit/s is about 88 % load.
        let busy = dry_run(
            &periodic(0x086, 1, 1500)
                .into_iter()
                .flat_map(|f| {
                    (0..4).map(move |k| ObservedFrame {
                        timestamp_ns: f.timestamp_ns + k * 250_000,
                        ..f
                    })
                })
                .collect::<Vec<_>>(),
            Bitrate::Confirmed(500_000),
            &seed(),
        );
        assert!(!check(&busy, "gateway.vin", "Bus load headroom").passed);
    }

    #[test]
    fn planned_frames_reparse_to_catalogue_reads() {
        let cat = seed();
        let r = dry_run(&quiet_bus(), Bitrate::Confirmed(500_000), &cat);
        for plan in &r.operations {
            let op = find(&cat, plan.id).unwrap();
            let len = plan.frames[0][0] as usize;
            assert_eq!(
                crate::uds::decode_request(&plan.frames[0][1..=len]),
                Ok(op.request)
            );
        }
    }
}
