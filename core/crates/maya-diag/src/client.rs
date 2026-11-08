//! The guarded diagnostic client: the only code that sends a request.
//!
//! `execute` applies ADR-015's controls in a fixed order. Every check that can refuse
//! runs before the first frame leaves; everything after the first frame is logged.

use std::collections::HashMap;

use thiserror::Error;

use crate::catalogue::{Operation, Stage, CURRENT_STAGE};
use crate::evidence::{EvidenceLog, Kind};
use crate::isotp::{self, Feed, IsoTpError, Reassembler};
use crate::predict::{self, OutcomeHistory, Prediction};
use crate::transport::{DiagTransport, TransportError};
use crate::uds::{self, Request, Response, Session, UdsError};

/// Guard limits (ADR-015 C4, C5).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Guard {
    /// How long an ECU has to start answering (UDS P2).
    pub p2_ms: u64,
    /// How long after each "response pending" (UDS P2*).
    pub p2_star_ms: u64,
    /// How long between frames of a multi-frame reply (ISO-TP N_Cr).
    pub n_cr_ms: u64,
    /// Most "response pending" replies accepted for one request.
    pub max_pending: u32,
    /// Minimum gap between requests: 100 ms is at most 10 requests per second.
    pub min_interval_ms: u64,
    /// How long an owner's arming lasts.
    pub arming_ms: u64,
    /// The client assumes an ECU fell back to the default session after this.
    pub s3_client_ms: u64,
}

impl Default for Guard {
    fn default() -> Self {
        Self {
            p2_ms: 50,
            p2_star_ms: 5_000,
            n_cr_ms: 1_000,
            max_pending: 5,
            min_interval_ms: 100,
            arming_ms: 15 * 60 * 1_000,
            s3_client_ms: 4_000,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Error)]
pub enum DiagError {
    #[error("the kill switch was pressed")]
    Killed,
    #[error("diagnostics are not armed by the owner")]
    NotArmed,
    #[error("the owner's arming expired")]
    ArmingExpired,
    #[error("a real transport needs stage {needed:?}; this build is at {current:?}")]
    StageNotOpen { needed: Stage, current: Stage },
    #[error("halted after an unexpected result: {0}. The owner must review before continuing")]
    Halted(String),
    #[error("precondition failed just before sending: {0}")]
    Precondition(String),
    #[error("{operation} needs the {needed:?} session")]
    SessionRequired {
        operation: &'static str,
        needed: Session,
    },
    #[error("confidence {confidence:.2} is below the {threshold:.2} needed")]
    LowConfidence { confidence: f64, threshold: f64 },
    #[error("encoded request did not re-parse to itself: {0:?}")]
    Reparse(Result<Request, UdsError>),
    #[error("no answer within the time limit")]
    Timeout,
    #[error("the ECU said 'response pending' more than {0} times")]
    PendingLimit(u32),
    #[error("ISO-TP violation: {0}")]
    IsoTp(IsoTpError),
    #[error("transport: {0}")]
    Transport(TransportError),
}

/// What happened, with the prediction it is judged against.
#[derive(Debug, Clone, PartialEq)]
pub struct Outcome {
    pub operation: &'static str,
    pub prediction: Prediction,
    /// None when the request asked for no reply and none came.
    pub response: Option<Response>,
    /// Payload after the echoed parameters, for a positive response.
    pub data: Vec<u8>,
    pub matched_prediction: bool,
}

pub struct DiagClient<T: DiagTransport> {
    transport: T,
    guard: Guard,
    armed_until: Option<u64>,
    killed: bool,
    halted: Option<String>,
    last_send_ms: Option<u64>,
    log: EvidenceLog,
    /// Outcomes seen by *this* client. A simulator client's history must never be
    /// merged into a real-car client's: rehearsals are not evidence about the car.
    history: HashMap<&'static str, OutcomeHistory>,
    /// Session per ECU request ID, and when that ECU last heard from us.
    sessions: HashMap<u16, (Session, u64)>,
}

impl<T: DiagTransport> DiagClient<T> {
    pub fn new(transport: T, guard: Guard) -> Self {
        Self {
            transport,
            guard,
            armed_until: None,
            killed: false,
            halted: None,
            last_send_ms: None,
            log: EvidenceLog::new(),
            history: HashMap::new(),
            sessions: HashMap::new(),
        }
    }

    pub fn transport(&self) -> &T {
        &self.transport
    }

    pub fn transport_mut(&mut self) -> &mut T {
        &mut self.transport
    }

    pub fn log(&self) -> &EvidenceLog {
        &self.log
    }

    pub fn history(&self, operation: &str) -> OutcomeHistory {
        self.history.get(operation).copied().unwrap_or_default()
    }

    /// Owner arms diagnostics for `guard.arming_ms` (C5).
    pub fn arm(&mut self) {
        let now = self.transport.now_ms();
        self.armed_until = Some(now + self.guard.arming_ms);
        self.log
            .append(now, Kind::Decision, None, &[], "owner armed diagnostics");
    }

    /// The kill switch. Nothing is sent after this, on this client, ever.
    pub fn kill(&mut self) {
        self.killed = true;
        self.armed_until = None;
        let now = self.transport.now_ms();
        self.log
            .append(now, Kind::Decision, None, &[], "kill switch");
    }

    pub fn halted(&self) -> Option<&str> {
        self.halted.as_deref()
    }

    /// The owner has reviewed a halt and allows the session to continue.
    pub fn acknowledge_halt(&mut self) {
        if let Some(reason) = self.halted.take() {
            let now = self.transport.now_ms();
            self.log.append(
                now,
                Kind::Decision,
                None,
                &[],
                format!("owner acknowledged halt: {reason}"),
            );
        }
    }

    /// The session the client believes this ECU is in (C6: conservative after S3).
    pub fn session_of(&self, request_id: u16) -> Session {
        match self.sessions.get(&request_id) {
            Some((s, last))
                if self.transport.now_ms().saturating_sub(*last) <= self.guard.s3_client_ms =>
            {
                *s
            }
            _ => Session::Default,
        }
    }

    pub fn predict(&self, op: &Operation) -> Prediction {
        predict::predict(op, self.history(op.id), CURRENT_STAGE)
    }

    /// Run one catalogue operation. `precondition` is re-evaluated immediately before
    /// the first frame is sent (C6), not when the plan was made.
    pub fn execute(
        &mut self,
        op: &Operation,
        precondition: &dyn Fn() -> Result<(), String>,
    ) -> Result<Outcome, DiagError> {
        let refuse = |client: &mut Self, err: DiagError| {
            let now = client.transport.now_ms();
            client.log.append(
                now,
                Kind::Decision,
                Some(op.ecu.request_id),
                &[],
                format!("refused {}: {err}", op.id),
            );
            Err(err)
        };

        // Gates that need no bus: kill, arming, stage, halt, session.
        if self.killed {
            return refuse(self, DiagError::Killed);
        }
        let now = self.transport.now_ms();
        match self.armed_until {
            None => return refuse(self, DiagError::NotArmed),
            Some(until) if now > until => {
                self.armed_until = None;
                return refuse(self, DiagError::ArmingExpired);
            }
            _ => {}
        }
        if !self.transport.is_simulated() && op.min_stage > CURRENT_STAGE {
            return refuse(
                self,
                DiagError::StageNotOpen {
                    needed: op.min_stage,
                    current: CURRENT_STAGE,
                },
            );
        }
        if let Some(reason) = self.halted.clone() {
            return refuse(self, DiagError::Halted(reason));
        }
        if op.session == Session::Extended
            && self.session_of(op.ecu.request_id) != Session::Extended
        {
            return refuse(
                self,
                DiagError::SessionRequired {
                    operation: op.id,
                    needed: Session::Extended,
                },
            );
        }

        // Build, then re-parse independently (C3).
        let bytes = op.request.encode();
        let reparsed = uds::decode_request(&bytes);
        if reparsed != Ok(op.request) {
            return refuse(self, DiagError::Reparse(reparsed));
        }

        // Predict before act (C11).
        let prediction = self.predict(op);
        self.log.append(
            now,
            Kind::Decision,
            Some(op.ecu.request_id),
            &bytes,
            format!(
                "predict {}: SID 0x{:02X}, {}..={} bytes, confidence {:.2} (needs {:.2}); {}",
                op.id,
                prediction.expected_sid,
                prediction.min_data_len,
                prediction.max_data_len,
                prediction.confidence,
                prediction.threshold,
                prediction.basis.join(" | ")
            ),
        );
        if !prediction.permits_execution() {
            return refuse(
                self,
                DiagError::LowConfidence {
                    confidence: prediction.confidence,
                    threshold: prediction.threshold,
                },
            );
        }

        // Rate limit (C4): wait out the gap, logging anything that arrives meanwhile.
        if let Some(last) = self.last_send_ms {
            let ready = last + self.guard.min_interval_ms;
            while let Some(rx) = self.transport.receive_until(ready) {
                self.log.append(
                    rx.at_ms,
                    Kind::Rx,
                    Some(rx.can_id),
                    &rx.data,
                    "unsolicited while waiting",
                );
            }
        }

        // Preconditions, checked at the last moment (C6).
        if let Err(reason) = precondition() {
            return refuse(self, DiagError::Precondition(reason));
        }

        // Send. Requests in the catalogue always fit one frame; segment() handles the rest.
        let frames = isotp::segment(&bytes).map_err(DiagError::IsoTp)?;
        for frame in frames {
            self.transport
                .send(op.ecu.request_id, frame)
                .map_err(DiagError::Transport)?;
            self.log.append(
                self.transport.now_ms(),
                Kind::Tx,
                Some(op.ecu.request_id),
                &frame,
                op.id,
            );
        }
        self.last_send_ms = Some(self.transport.now_ms());

        let result = self.await_reply(op);
        self.finish(op, prediction, result)
    }

    /// Wait for the reply to `op`, attributing every frame (C7). Never retries.
    fn await_reply(&mut self, op: &Operation) -> Result<Option<(Response, Vec<u8>)>, DiagError> {
        let mut deadline = self.transport.now_ms() + self.guard.p2_ms;
        let mut pending = 0u32;
        let mut reassembler = Reassembler::new();
        loop {
            let Some(rx) = self.transport.receive_until(deadline) else {
                if !op.request.expects_reply() {
                    return Ok(None);
                }
                return Err(DiagError::Timeout);
            };
            if rx.can_id != op.ecu.response_id {
                self.log.append(
                    rx.at_ms,
                    Kind::Rx,
                    Some(rx.can_id),
                    &rx.data,
                    "ignored: not this ECU's response ID",
                );
                continue;
            }
            self.log
                .append(rx.at_ms, Kind::Rx, Some(rx.can_id), &rx.data, op.id);
            let payload = match reassembler.feed(&rx.data) {
                Ok(Feed::Complete(p)) => p,
                Ok(Feed::NeedFlowControl) => {
                    let fc = isotp::flow_control_clear_to_send();
                    self.transport
                        .send(op.ecu.request_id, fc)
                        .map_err(DiagError::Transport)?;
                    self.log.append(
                        self.transport.now_ms(),
                        Kind::Tx,
                        Some(op.ecu.request_id),
                        &fc,
                        "flow control",
                    );
                    deadline = self.transport.now_ms() + self.guard.n_cr_ms;
                    continue;
                }
                Ok(Feed::Pending) => {
                    deadline = self.transport.now_ms() + self.guard.n_cr_ms;
                    continue;
                }
                Err(e) => return Err(DiagError::IsoTp(e)),
            };
            let response = match Response::parse(&payload) {
                Ok(r) => r,
                Err(e) => {
                    self.log.append(
                        rx.at_ms,
                        Kind::Decision,
                        None,
                        &payload,
                        format!("unexplained: {e}"),
                    );
                    continue;
                }
            };
            if response.is_pending()
                && matches!(response, Response::Negative { request_sid, .. } if request_sid == op.request.service_id())
            {
                pending += 1;
                if pending > self.guard.max_pending {
                    return Err(DiagError::PendingLimit(self.guard.max_pending));
                }
                deadline = self.transport.now_ms() + self.guard.p2_star_ms;
                continue;
            }
            match uds::attribute(&op.request, &response) {
                Ok(data) => return Ok(Some((response, data))),
                Err(mismatch) => {
                    self.log.append(
                        rx.at_ms,
                        Kind::Decision,
                        None,
                        &payload,
                        format!("unexplained, not used: {mismatch}"),
                    );
                    continue;
                }
            }
        }
    }

    /// Judge the result against the prediction, record it, and halt on any surprise.
    fn finish(
        &mut self,
        op: &Operation,
        prediction: Prediction,
        result: Result<Option<(Response, Vec<u8>)>, DiagError>,
    ) -> Result<Outcome, DiagError> {
        let now = self.transport.now_ms();
        let (response, data, matched) = match result {
            Err(e) => {
                self.record(op.id, false);
                let reason = format!("{}: {e}", op.id);
                self.log
                    .append(now, Kind::Decision, None, &[], format!("halt: {reason}"));
                self.halted = Some(reason);
                return Err(e);
            }
            Ok(None) => (None, Vec::new(), true),
            Ok(Some((response, data))) => {
                let matched = matches!(response, Response::Positive { sid, .. } if sid == prediction.expected_sid)
                    && predict::matches(&prediction, data.len());
                (Some(response), data, matched)
            }
        };
        self.record(op.id, matched);
        self.sessions
            .insert(op.ecu.request_id, (self.session_after(op, &response), now));
        if matched {
            self.log.append(
                now,
                Kind::Decision,
                None,
                &data,
                format!("{} matched prediction", op.id),
            );
        } else {
            let reason = format!("{} did not match its prediction: {:?}", op.id, response);
            self.log
                .append(now, Kind::Decision, None, &data, format!("halt: {reason}"));
            self.halted = Some(reason);
        }
        Ok(Outcome {
            operation: op.id,
            prediction,
            response,
            data,
            matched_prediction: matched,
        })
    }

    fn session_after(&self, op: &Operation, response: &Option<Response>) -> Session {
        match (op.request, response) {
            (Request::SessionControl(s), Some(Response::Positive { .. })) => s,
            _ => self.session_of(op.ecu.request_id),
        }
    }

    fn record(&mut self, id: &'static str, matched: bool) {
        let h = self.history.entry(id).or_default();
        if matched {
            h.matched += 1;
        } else {
            h.mismatched += 1;
        }
    }
}
