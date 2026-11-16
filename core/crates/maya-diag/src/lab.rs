//! Diagnostics lab: scripted Stage 1 sessions, for showing in the app.
//!
//! Each scenario runs the real guarded client against the simulator and returns
//! everything that happened: the operations, their predictions, each step's result,
//! and the evidence chain. Nothing here can reach hardware: `SimBus` is the only
//! transport that exists.

use crate::catalogue::{find, seed, Operation, ENGINE, GATEWAY};
/// The build's open stage, re-exported so the daemon can report it only through `lab`.
pub use crate::catalogue::{Stage, CURRENT_STAGE};
use crate::client::{DiagClient, DiagError, Guard};
/// The Stage 2 dry run, re-exported so the daemon reaches it only through `lab`.
pub use crate::dryrun::{
    dry_run_catalogue, Bitrate, Check, DryRunReport, ObservedFrame, OperationPlan, MIN_FRAMES,
};
use crate::evidence::Entry;
use crate::predict;
use crate::sim::{Fault, SimBus, SimEcu};
use crate::uds::{nrc, Response};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Scenario {
    /// Every default-session catalogue read, all well behaved.
    Normal,
    /// Enter the extended session, then let it lapse.
    ExtendedSession,
    /// A late reply to another question arrives first.
    StaleReply,
    /// The ECU says "response pending" forever.
    EndlessPending,
    /// Another node and the adapter's echo talk over the reply.
    Noise,
    /// The ECU refuses, so the session halts.
    Negative,
    /// A precondition fails at the last moment.
    PreconditionFails,
    /// The owner presses the kill switch mid-session.
    KillSwitch,
}

impl Scenario {
    pub const ALL: [Scenario; 8] = [
        Scenario::Normal,
        Scenario::ExtendedSession,
        Scenario::StaleReply,
        Scenario::EndlessPending,
        Scenario::Noise,
        Scenario::Negative,
        Scenario::PreconditionFails,
        Scenario::KillSwitch,
    ];

    pub fn key(self) -> &'static str {
        match self {
            Scenario::Normal => "normal",
            Scenario::ExtendedSession => "extended_session",
            Scenario::StaleReply => "stale_reply",
            Scenario::EndlessPending => "endless_pending",
            Scenario::Noise => "noise",
            Scenario::Negative => "negative",
            Scenario::PreconditionFails => "precondition_fails",
            Scenario::KillSwitch => "kill_switch",
        }
    }

    pub fn title(self) -> &'static str {
        match self {
            Scenario::Normal => "Identification reads",
            Scenario::ExtendedSession => "Extended session",
            Scenario::StaleReply => "Stale reply",
            Scenario::EndlessPending => "Endless 'response pending'",
            Scenario::Noise => "Echo and foreign frames",
            Scenario::Negative => "ECU refuses",
            Scenario::PreconditionFails => "Precondition fails at send time",
            Scenario::KillSwitch => "Kill switch",
        }
    }

    pub fn from_key(key: &str) -> Option<Scenario> {
        Scenario::ALL.into_iter().find(|s| s.key() == key)
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct OperationSummary {
    pub id: &'static str,
    pub description: &'static str,
    pub ecu_logical: u8,
    pub request_id: u16,
    pub response_id: u16,
    pub request: Vec<u8>,
    pub tier: &'static str,
    pub evidence: &'static str,
    /// Confidence before this session, from the evidence tier alone.
    pub confidence: f64,
    /// What a real car would require at Stage 3 (the simulator runs everything).
    pub stage3_threshold: f64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum StepStatus {
    /// The answer matched the prediction.
    Matched,
    /// An answer arrived but differed from the prediction; the session halted.
    Mismatched,
    /// A guard refused before anything was sent.
    Refused,
    /// Sent, but the exchange failed (timeout, pending limit, ISO-TP).
    Failed,
}

#[derive(Debug, Clone, PartialEq)]
pub struct Step {
    pub operation: &'static str,
    pub status: StepStatus,
    pub detail: String,
    pub data: Vec<u8>,
    pub confidence: f64,
}

#[derive(Debug, Clone, PartialEq)]
pub struct LabReport {
    pub scenario: Scenario,
    pub operations: Vec<OperationSummary>,
    pub steps: Vec<Step>,
    pub log: Vec<Entry>,
    pub chain_valid: bool,
    pub frames_sent: usize,
    pub halted: Option<String>,
}

fn tier_name(op: &Operation) -> &'static str {
    match op.tier {
        crate::catalogue::EvidenceTier::Standard => "Standard",
        crate::catalogue::EvidenceTier::VendorDocumented => "Vendor documented",
        crate::catalogue::EvidenceTier::Community => "Community",
        crate::catalogue::EvidenceTier::Unverified => "Unverified",
    }
}

/// A simulated MQB gateway and engine ECU with plausible, clearly fake identities.
pub fn simulated_car() -> SimBus {
    let mut bus = SimBus::new();
    bus.add(
        SimEcu::new(GATEWAY.request_id, GATEWAY.response_id)
            .with_did(0xF187, b"5Q0907530SIM")
            .with_did(0xF189, b"0410")
            .with_did(0xF190, b"SIMULATED0VIN0001")
            .with_did(0xF19E, b"EV_GatewSIM"),
    );
    let mut engine = SimEcu::new(ENGINE.request_id, ENGINE.response_id);
    engine.dtcs = vec![[0x01, 0x23, 0x45, 0x08]];
    bus.add(engine);
    bus
}

pub fn run(scenario: Scenario) -> LabReport {
    let catalogue = seed();
    let op = |id: &str| find(&catalogue, id).expect("seed operation").clone();
    let mut client = DiagClient::new(simulated_car(), Guard::default());
    client.arm();
    let mut plan: Vec<(Operation, Option<Fault>)> = Vec::new();
    let mut fail_precondition_at: Option<usize> = None;
    let mut kill_after: Option<usize> = None;

    match scenario {
        Scenario::Normal => {
            for id in [
                "gateway.part_number",
                "gateway.software_version",
                "gateway.vin",
                "gateway.asam_dataset",
                "engine.dtcs_confirmed",
            ] {
                plan.push((op(id), None));
            }
        }
        Scenario::ExtendedSession => {
            plan.push((op("engine.extended_session"), None));
            plan.push((op("engine.dtcs_confirmed"), None));
        }
        Scenario::StaleReply => plan.push((
            op("gateway.part_number"),
            Some(Fault::StaleReplyFirst(0xF189)),
        )),
        Scenario::EndlessPending => {
            plan.push((op("gateway.part_number"), Some(Fault::Pending(50))));
            plan.push((op("gateway.vin"), None));
        }
        Scenario::Noise => plan.push((op("gateway.part_number"), Some(Fault::NoiseFirst))),
        Scenario::Negative => {
            plan.push((
                op("gateway.part_number"),
                Some(Fault::Negative(nrc::CONDITIONS_NOT_CORRECT)),
            ));
            plan.push((op("gateway.vin"), None));
        }
        Scenario::PreconditionFails => {
            plan.push((op("gateway.part_number"), None));
            plan.push((op("gateway.vin"), None));
            fail_precondition_at = Some(1);
        }
        Scenario::KillSwitch => {
            plan.push((op("gateway.part_number"), None));
            plan.push((op("gateway.vin"), None));
            kill_after = Some(0);
        }
    }

    let operations = plan
        .iter()
        .map(|(o, _)| {
            let p = client.predict(o);
            OperationSummary {
                id: o.id,
                description: o.description,
                ecu_logical: o.ecu.logical,
                request_id: o.ecu.request_id,
                response_id: o.ecu.response_id,
                request: o.request.encode(),
                tier: tier_name(o),
                evidence: o.evidence,
                confidence: p.confidence,
                stage3_threshold: predict::threshold(o, Stage::ReadOnly),
            }
        })
        .collect();

    let mut steps = Vec::new();
    for (index, (o, fault)) in plan.iter().enumerate() {
        if let Some(f) = fault.clone() {
            if let Some(ecu) = client.transport_mut().ecus.get_mut(&o.ecu.request_id) {
                ecu.script.push_back(f);
            }
        }
        let confidence = client.predict(o).confidence;
        let fail_here = fail_precondition_at == Some(index);
        let precondition = move || {
            if fail_here {
                Err("ignition was cycled after the ECU was identified".to_string())
            } else {
                Ok(())
            }
        };
        let step = match client.execute(o, &precondition) {
            Ok(out) => Step {
                operation: o.id,
                status: if out.matched_prediction {
                    StepStatus::Matched
                } else {
                    StepStatus::Mismatched
                },
                detail: match &out.response {
                    Some(Response::Positive { .. }) if out.matched_prediction => {
                        "Answer matched the prediction".into()
                    }
                    Some(Response::Negative { nrc, .. }) => {
                        format!("ECU refused (NRC 0x{nrc:02X}); session halted")
                    }
                    Some(_) => "Answer differed from the prediction; session halted".into(),
                    None => "No reply expected, none received".into(),
                },
                data: out.data,
                confidence,
            },
            Err(e) => {
                let refused = matches!(
                    e,
                    DiagError::Killed
                        | DiagError::NotArmed
                        | DiagError::ArmingExpired
                        | DiagError::StageNotOpen { .. }
                        | DiagError::Halted(_)
                        | DiagError::Precondition(_)
                        | DiagError::SessionRequired { .. }
                        | DiagError::LowConfidence { .. }
                        | DiagError::Reparse(_)
                );
                Step {
                    operation: o.id,
                    status: if refused {
                        StepStatus::Refused
                    } else {
                        StepStatus::Failed
                    },
                    detail: e.to_string(),
                    data: Vec::new(),
                    confidence,
                }
            }
        };
        steps.push(step);
        if kill_after == Some(index) {
            client.kill();
        }
    }

    LabReport {
        scenario,
        operations,
        steps,
        log: client.log().entries().to_vec(),
        chain_valid: client.log().verify().is_ok(),
        frames_sent: client.transport().sent.len(),
        halted: client.halted().map(str::to_string),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_scenario_runs_and_keeps_a_valid_chain() {
        for s in Scenario::ALL {
            let r = run(s);
            assert!(r.chain_valid, "{s:?}");
            assert_eq!(Scenario::from_key(s.key()), Some(s));
            assert_eq!(r.steps.len(), r.operations.len());
        }
    }

    #[test]
    fn scenarios_show_what_they_claim() {
        let normal = run(Scenario::Normal);
        assert!(normal.steps.iter().all(|s| s.status == StepStatus::Matched));
        let asam = normal
            .operations
            .iter()
            .find(|o| o.id == "gateway.asam_dataset")
            .unwrap();
        assert!(
            asam.confidence < asam.stage3_threshold,
            "community evidence would not run on a real car yet"
        );

        assert_eq!(
            run(Scenario::StaleReply).steps[0].status,
            StepStatus::Matched
        );
        let pending = run(Scenario::EndlessPending);
        assert_eq!(pending.steps[0].status, StepStatus::Failed);
        assert_eq!(pending.steps[1].status, StepStatus::Refused);
        let negative = run(Scenario::Negative);
        assert_eq!(negative.steps[0].status, StepStatus::Mismatched);
        assert_eq!(negative.steps[1].status, StepStatus::Refused);
        let pre = run(Scenario::PreconditionFails);
        assert_eq!(pre.steps[1].status, StepStatus::Refused);
        let kill = run(Scenario::KillSwitch);
        assert_eq!(kill.steps[1].status, StepStatus::Refused);
        assert!(kill.steps[1].detail.contains("kill switch"));
    }
}
