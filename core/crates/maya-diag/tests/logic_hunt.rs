//! ADR-015 §5 "logic hunt": each scenario a reviewer named, run end to end through
//! the guarded client and the scripted simulator. Write-only hazards (partial write,
//! cached readback, stale backup, approval drift) belong to Stage 5 and have no
//! code path to test yet.

use maya_diag::catalogue::{
    find, seed, EvidenceTier, ExpectedResponse, Operation, Stage, ENGINE, GATEWAY,
};
use maya_diag::client::{DiagClient, DiagError, Guard};
use maya_diag::evidence::Kind;
use maya_diag::sim::{Fault, SimBus, SimEcu};
use maya_diag::transport::DiagTransport;
use maya_diag::uds::{nrc, Request, Response, Session};

const VIN: &[u8] = b"TMBJJ7NE8J0000001";

fn bus() -> SimBus {
    let mut bus = SimBus::new();
    bus.add(
        SimEcu::new(GATEWAY.request_id, GATEWAY.response_id)
            .with_did(0xF187, b"5Q0907530")
            .with_did(0xF189, b"0410")
            .with_did(0xF190, VIN)
            .with_did(0xF19E, b"EV_GatewNF"),
    );
    let mut engine =
        SimEcu::new(ENGINE.request_id, ENGINE.response_id).with_did(0x1234, &[0x00, 0x5A]);
    engine.extended_only.push(0x1234);
    engine.dtcs = vec![[0x01, 0x23, 0x45, 0x08], [0x05, 0x00, 0x00, 0x01]];
    bus.add(engine);
    bus
}

fn armed() -> DiagClient<SimBus> {
    let mut c = DiagClient::new(bus(), Guard::default());
    c.arm();
    c
}

fn ok() -> Result<(), String> {
    Ok(())
}

fn op(id: &str) -> Operation {
    find(&seed(), id).unwrap().clone()
}

fn script(c: &mut DiagClient<SimBus>, request_id: u16, fault: Fault) {
    c.transport_mut()
        .ecus
        .get_mut(&request_id)
        .unwrap()
        .script
        .push_back(fault);
}

fn tx_count(c: &DiagClient<SimBus>) -> usize {
    c.transport().sent.len()
}

#[test]
fn happy_path_reads_and_matches_the_prediction() {
    let mut c = armed();
    let out = c.execute(&op("gateway.part_number"), &ok).unwrap();
    assert_eq!(out.data, b"5Q0907530");
    assert!(out.matched_prediction);
    assert_eq!(c.history("gateway.part_number").matched, 1);
    assert_eq!(c.log().verify(), Ok(()));
}

#[test]
fn multi_frame_reply_uses_flow_control() {
    let mut c = armed();
    let out = c.execute(&op("gateway.vin"), &ok).unwrap();
    assert_eq!(out.data, VIN);
    assert!(out.matched_prediction);
    let fc_sent = c
        .transport()
        .sent
        .iter()
        .any(|(_, id, f)| *id == GATEWAY.request_id && f[0] == 0x30);
    assert!(fc_sent, "a 20-byte reply must be pulled with flow control");
}

#[test]
fn late_answer_to_another_question_is_not_used() {
    let mut c = armed();
    script(&mut c, GATEWAY.request_id, Fault::StaleReplyFirst(0xF189));
    let out = c.execute(&op("gateway.part_number"), &ok).unwrap();
    assert_eq!(
        out.data, b"5Q0907530",
        "the stale 0xF189 reply must not be taken as the answer"
    );
    assert!(c
        .log()
        .entries()
        .iter()
        .any(|e| e.note.starts_with("unexplained, not used")));
}

#[test]
fn bounded_response_pending_is_accepted() {
    let mut c = armed();
    script(&mut c, GATEWAY.request_id, Fault::Pending(3));
    assert!(
        c.execute(&op("gateway.part_number"), &ok)
            .unwrap()
            .matched_prediction
    );
}

#[test]
fn endless_response_pending_stops_and_halts() {
    let mut c = armed();
    script(&mut c, GATEWAY.request_id, Fault::Pending(50));
    assert_eq!(
        c.execute(&op("gateway.part_number"), &ok),
        Err(DiagError::PendingLimit(5))
    );
    assert!(c.halted().is_some());
    assert!(matches!(
        c.execute(&op("gateway.software_version"), &ok),
        Err(DiagError::Halted(_))
    ));
}

#[test]
fn silence_times_out_without_retrying() {
    let mut c = armed();
    script(&mut c, GATEWAY.request_id, Fault::Silent);
    let before = tx_count(&c);
    assert_eq!(
        c.execute(&op("gateway.part_number"), &ok),
        Err(DiagError::Timeout)
    );
    assert_eq!(
        tx_count(&c) - before,
        1,
        "no automatic retries: retry storms are impossible"
    );
}

#[test]
fn an_answer_after_p2_is_a_timeout() {
    let mut c = armed();
    script(&mut c, GATEWAY.request_id, Fault::Late(200));
    assert_eq!(
        c.execute(&op("gateway.part_number"), &ok),
        Err(DiagError::Timeout)
    );
}

#[test]
fn truncated_reply_is_never_a_reading() {
    let mut c = armed();
    script(&mut c, GATEWAY.request_id, Fault::Truncated);
    assert_eq!(
        c.execute(&op("gateway.part_number"), &ok),
        Err(DiagError::Timeout)
    );
    assert!(c
        .log()
        .entries()
        .iter()
        .any(|e| e.note.contains("unexplained")));
}

#[test]
fn adapter_echo_and_other_nodes_are_ignored() {
    let mut c = armed();
    script(&mut c, GATEWAY.request_id, Fault::NoiseFirst);
    let out = c.execute(&op("gateway.part_number"), &ok).unwrap();
    assert_eq!(out.data, b"5Q0907530");
    let ignored = c
        .log()
        .entries()
        .iter()
        .filter(|e| e.note.starts_with("ignored"))
        .count();
    assert_eq!(
        ignored, 2,
        "the foreign frame and the echo are logged and ignored"
    );
}

#[test]
fn a_negative_answer_halts_until_the_owner_reviews_it() {
    let mut c = armed();
    script(
        &mut c,
        GATEWAY.request_id,
        Fault::Negative(nrc::CONDITIONS_NOT_CORRECT),
    );
    let out = c.execute(&op("gateway.part_number"), &ok).unwrap();
    assert!(!out.matched_prediction);
    assert_eq!(
        out.response,
        Some(Response::Negative {
            request_sid: 0x22,
            nrc: nrc::CONDITIONS_NOT_CORRECT
        })
    );
    assert!(matches!(
        c.execute(&op("gateway.vin"), &ok),
        Err(DiagError::Halted(_))
    ));
    c.acknowledge_halt();
    assert!(
        c.execute(&op("gateway.vin"), &ok)
            .unwrap()
            .matched_prediction
    );
}

#[test]
fn preconditions_are_rechecked_at_the_last_moment() {
    let mut c = armed();
    let before = tx_count(&c);
    let identity_changed = || Err("ignition cycled since identification".to_string());
    assert_eq!(
        c.execute(&op("gateway.part_number"), &identity_changed),
        Err(DiagError::Precondition(
            "ignition cycled since identification".into()
        ))
    );
    assert_eq!(
        tx_count(&c),
        before,
        "nothing is sent when a precondition fails"
    );
}

#[test]
fn kill_switch_stops_everything_after_it() {
    let mut c = armed();
    c.execute(&op("gateway.part_number"), &ok).unwrap();
    c.kill();
    let before = tx_count(&c);
    assert_eq!(c.execute(&op("gateway.vin"), &ok), Err(DiagError::Killed));
    c.arm();
    assert_eq!(
        c.execute(&op("gateway.vin"), &ok),
        Err(DiagError::Killed),
        "re-arming does not undo a kill"
    );
    assert_eq!(tx_count(&c), before);
}

#[test]
fn nothing_runs_unarmed_or_after_the_arming_expires() {
    let mut c = DiagClient::new(bus(), Guard::default());
    assert_eq!(
        c.execute(&op("gateway.part_number"), &ok),
        Err(DiagError::NotArmed)
    );
    c.arm();
    let later = c.transport().now_ms() + Guard::default().arming_ms + 1;
    c.transport_mut().receive_until(later);
    assert_eq!(
        c.execute(&op("gateway.part_number"), &ok),
        Err(DiagError::ArmingExpired)
    );
    assert_eq!(tx_count(&c), 0);
}

#[test]
fn requests_are_spaced_at_least_the_rate_limit_apart() {
    let mut c = armed();
    c.execute(&op("gateway.part_number"), &ok).unwrap();
    c.execute(&op("gateway.software_version"), &ok).unwrap();
    let sends: Vec<u64> = c
        .transport()
        .sent
        .iter()
        .filter(|(_, _, f)| f[0] >> 4 == 0)
        .map(|(t, _, _)| *t)
        .collect();
    assert!(sends[1] - sends[0] >= Guard::default().min_interval_ms);
}

fn extended_read() -> Operation {
    Operation {
        id: "engine.extended_value",
        description: "test: a DID only the extended session serves",
        ecu: ENGINE,
        request: Request::ReadDataById(0x1234),
        session: Session::Extended,
        expected: ExpectedResponse {
            min_data_len: 2,
            max_data_len: 2,
        },
        tier: EvidenceTier::VendorDocumented,
        evidence: "test fixture",
        min_stage: Stage::ReadOnly,
    }
}

#[test]
fn extended_reads_need_the_session_and_lose_it_after_s3() {
    let mut c = armed();
    assert!(matches!(
        c.execute(&extended_read(), &ok),
        Err(DiagError::SessionRequired { .. })
    ));
    c.execute(&op("engine.extended_session"), &ok).unwrap();
    assert_eq!(
        c.execute(&extended_read(), &ok).unwrap().data,
        vec![0x00, 0x5A]
    );
    // No tester present for longer than S3: both sides fall back to the default session.
    let later = c.transport().now_ms() + 6_000;
    c.transport_mut().receive_until(later);
    assert_eq!(c.session_of(ENGINE.request_id), Session::Default);
    assert!(matches!(
        c.execute(&extended_read(), &ok),
        Err(DiagError::SessionRequired { .. })
    ));
}

#[test]
fn dtc_read_returns_only_matching_records() {
    let mut c = armed();
    let out = c.execute(&op("engine.dtcs_confirmed"), &ok).unwrap();
    assert_eq!(
        out.data,
        vec![0xFF, 0x01, 0x23, 0x45, 0x08],
        "availability mask then the one confirmed DTC"
    );
}

#[test]
fn suppressed_tester_present_expects_silence() {
    let mut c = armed();
    let keep_alive = Operation {
        id: "gateway.tester_present",
        description: "test: keep-alive",
        ecu: GATEWAY,
        request: Request::TesterPresent { suppress: true },
        session: Session::Default,
        expected: ExpectedResponse {
            min_data_len: 0,
            max_data_len: 0,
        },
        tier: EvidenceTier::Standard,
        evidence: "ISO 14229-1 §9.6",
        min_stage: Stage::ReadOnly,
    };
    let out = c.execute(&keep_alive, &ok).unwrap();
    assert_eq!(out.response, None);
    assert!(out.matched_prediction);
}

#[test]
fn only_physical_addresses_are_ever_used() {
    let mut c = armed();
    for op in seed() {
        if op.session == Session::Default {
            let _ = c.execute(&op, &ok);
            c.acknowledge_halt();
        }
    }
    let allowed = [GATEWAY.request_id, ENGINE.request_id];
    assert!(c
        .transport()
        .sent
        .iter()
        .all(|(_, id, _)| allowed.contains(id)));
    assert!(
        seed().iter().all(|op| op.ecu.request_id != 0x7DF),
        "no functional broadcast in the catalogue"
    );
}

#[test]
fn every_decision_and_frame_is_in_a_valid_chain() {
    let mut c = armed();
    c.execute(&op("gateway.vin"), &ok).unwrap();
    let _ = c.execute(&extended_read(), &ok);
    let log = c.log();
    assert_eq!(log.verify(), Ok(()));
    assert!(log.entries().iter().any(|e| e.kind == Kind::Tx));
    assert!(log.entries().iter().any(|e| e.kind == Kind::Rx));
    assert!(log
        .entries()
        .iter()
        .any(|e| e.note.starts_with("predict gateway.vin")));
    assert!(log
        .entries()
        .iter()
        .any(|e| e.note.starts_with("refused engine.extended_value")));
}
