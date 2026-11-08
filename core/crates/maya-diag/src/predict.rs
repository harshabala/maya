//! Predict before act (ADR-015 C11).
//!
//! Before a request is sent, Maya states what it expects back and how sure it is,
//! with the reasons. Afterwards the actual answer is compared with the prediction.
//!
//! Confidence is a Beta-Bernoulli estimate: the catalogue's evidence tier sets a
//! prior worth `PRIOR_WEIGHT` pseudo-observations, and every real outcome on this
//! car (matched or not) updates it. It is an evidence score that becomes a calibrated
//! probability as outcomes accumulate, and it is reported with its basis, never alone.

use crate::catalogue::{Operation, Stage};

/// How many observations the evidence-tier prior is worth.
pub const PRIOR_WEIGHT: f64 = 4.0;

/// Confidence needed before an operation may run, by what it does and the stage.
pub fn threshold(op: &Operation, stage: Stage) -> f64 {
    use crate::uds::{Request, Session};
    if stage == Stage::Simulated {
        // Stage 1 rehearses every catalogue entry so the predictions can be checked.
        return 0.0;
    }
    match op.request {
        Request::SessionControl(Session::Extended) => 0.75,
        _ => 0.6,
    }
}

/// What has actually happened when this operation ran on this vehicle.
#[derive(Debug, Clone, Copy, Default, PartialEq)]
pub struct OutcomeHistory {
    pub matched: u32,
    pub mismatched: u32,
}

#[derive(Debug, Clone, PartialEq)]
pub struct Prediction {
    pub operation: &'static str,
    /// Positive response SID the ECU should send.
    pub expected_sid: u8,
    pub min_data_len: usize,
    pub max_data_len: usize,
    /// 0…1. See the module docs for what it is and is not.
    pub confidence: f64,
    pub threshold: f64,
    /// Human-readable reasons, in order: evidence, history, rehearsal.
    pub basis: Vec<String>,
}

impl Prediction {
    pub fn permits_execution(&self) -> bool {
        self.confidence >= self.threshold
    }
}

pub fn predict(op: &Operation, history: OutcomeHistory, stage: Stage) -> Prediction {
    let prior = op.tier.prior();
    let n = (history.matched + history.mismatched) as f64;
    let confidence = (prior * PRIOR_WEIGHT + history.matched as f64) / (PRIOR_WEIGHT + n);
    Prediction {
        operation: op.id,
        expected_sid: op.request.service_id() + 0x40,
        min_data_len: op.expected.min_data_len,
        max_data_len: op.expected.max_data_len,
        confidence,
        threshold: threshold(op, stage),
        basis: vec![
            format!(
                "{:?} evidence (prior {:.0}%): {}",
                op.tier,
                prior * 100.0,
                op.evidence
            ),
            format!(
                "Observed on this vehicle: {} matched, {} did not",
                history.matched, history.mismatched
            ),
        ],
    }
}

/// Whether an attributed positive payload is what the prediction said.
pub fn matches(prediction: &Prediction, data_len: usize) -> bool {
    (prediction.min_data_len..=prediction.max_data_len).contains(&data_len)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::catalogue::{find, seed};

    #[test]
    fn evidence_alone_sets_the_prior() {
        let cat = seed();
        let std = predict(
            find(&cat, "gateway.part_number").unwrap(),
            OutcomeHistory::default(),
            Stage::ReadOnly,
        );
        assert!((std.confidence - 0.75).abs() < 1e-9);
        assert!(std.permits_execution());
        let community = predict(
            find(&cat, "gateway.asam_dataset").unwrap(),
            OutcomeHistory::default(),
            Stage::ReadOnly,
        );
        assert!((community.confidence - 0.4).abs() < 1e-9);
        assert!(
            !community.permits_execution(),
            "community evidence must be earned on this car first"
        );
    }

    #[test]
    fn observed_outcomes_move_confidence_both_ways() {
        let cat = seed();
        let op = find(&cat, "gateway.asam_dataset").unwrap();
        let earned = predict(
            op,
            OutcomeHistory {
                matched: 4,
                mismatched: 0,
            },
            Stage::ReadOnly,
        );
        assert!((earned.confidence - 0.7).abs() < 1e-9);
        assert!(earned.permits_execution());
        let std = find(&cat, "gateway.part_number").unwrap();
        let burned = predict(
            std,
            OutcomeHistory {
                matched: 0,
                mismatched: 4,
            },
            Stage::ReadOnly,
        );
        assert!(burned.confidence < 0.6 && !burned.permits_execution());
    }

    #[test]
    fn extended_session_needs_more_confidence() {
        let cat = seed();
        let op = find(&cat, "engine.extended_session").unwrap();
        let p = predict(op, OutcomeHistory::default(), Stage::ReadOnly);
        assert_eq!(p.threshold, 0.75);
        assert!(p.permits_execution());
        let doubted = predict(
            op,
            OutcomeHistory {
                matched: 0,
                mismatched: 1,
            },
            Stage::ReadOnly,
        );
        assert!(!doubted.permits_execution());
    }

    #[test]
    fn confidence_stays_inside_zero_and_one() {
        let cat = seed();
        for op in &cat {
            for (m, x) in [(0, 0), (1000, 0), (0, 1000), (3, 7)] {
                let c = predict(
                    op,
                    OutcomeHistory {
                        matched: m,
                        mismatched: x,
                    },
                    Stage::ReadOnly,
                )
                .confidence;
                assert!((0.0..=1.0).contains(&c));
            }
        }
    }
}
