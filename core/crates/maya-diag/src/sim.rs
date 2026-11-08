//! A simulated bus with scripted ECUs. It is the only `DiagTransport` in Stage 1.
//!
//! Time is simulated (milliseconds), so timeout and session-expiry behaviour is
//! deterministic in tests.

use std::collections::{HashMap, VecDeque};

use crate::isotp::{self, Feed, Frame, Reassembler};
use crate::transport::{DiagTransport, RxFrame, TransportError};
use crate::uds::{self, nrc, Request, Session};

/// ECUs drop back to the default session after this long without a request (ISO 14229 S3).
pub const S3_SERVER_MS: u64 = 5_000;
/// Gap between an ECU's frames, and its normal reply delay.
pub const ECU_REPLY_MS: u64 = 5;
/// Gap between repeated "response pending" replies.
pub const PENDING_GAP_MS: u64 = 40;

/// One scripted misbehaviour, consumed by the next request the ECU receives.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Fault {
    /// Never answer.
    Silent,
    /// Answer "response pending" this many times, then answer normally.
    Pending(u32),
    /// Answer about a different DID first (a stale reply), then answer correctly.
    StaleReplyFirst(u16),
    /// Answer correctly, but this many milliseconds late.
    Late(u64),
    /// Positive response cut short after the service byte and one DID byte.
    Truncated,
    /// A negative response with this code.
    Negative(u8),
    /// Another node's frame and the adapter's own echo arrive before the answer.
    NoiseFirst,
}

#[derive(Debug, Clone)]
pub struct SimEcu {
    pub request_id: u16,
    pub response_id: u16,
    pub dids: HashMap<u16, Vec<u8>>,
    /// DIDs that answer only in the extended session.
    pub extended_only: Vec<u16>,
    pub dtcs: Vec<[u8; 4]>,
    pub script: VecDeque<Fault>,
    session: Session,
    last_request_ms: u64,
    /// Requests the ECU actually received, for assertions.
    pub received: Vec<Vec<u8>>,
}

impl SimEcu {
    pub fn new(request_id: u16, response_id: u16) -> Self {
        Self {
            request_id,
            response_id,
            dids: HashMap::new(),
            extended_only: Vec::new(),
            dtcs: Vec::new(),
            script: VecDeque::new(),
            session: Session::Default,
            last_request_ms: 0,
            received: Vec::new(),
        }
    }

    pub fn with_did(mut self, did: u16, value: &[u8]) -> Self {
        self.dids.insert(did, value.to_vec());
        self
    }

    pub fn session_at(&self, now_ms: u64) -> Session {
        if now_ms.saturating_sub(self.last_request_ms) > S3_SERVER_MS {
            Session::Default
        } else {
            self.session
        }
    }

    /// The correct answer to `payload`, or None when no reply is due (suppressed).
    fn answer(&mut self, payload: &[u8], now_ms: u64) -> Option<Vec<u8>> {
        self.session = self.session_at(now_ms);
        self.last_request_ms = now_ms;
        let request = match uds::decode_request(payload) {
            Ok(r) => r,
            Err(_) => {
                let sid = payload.first().copied().unwrap_or(0);
                return Some(vec![uds::NEGATIVE, sid, nrc::SERVICE_NOT_SUPPORTED]);
            }
        };
        let sid = request.service_id();
        Some(match request {
            Request::SessionControl(s) => {
                self.session = s;
                vec![sid + 0x40, s.sub_function(), 0x00, 0x32, 0x01, 0xF4]
            }
            Request::TesterPresent { suppress: true } => return None,
            Request::TesterPresent { suppress: false } => vec![sid + 0x40, 0x00],
            Request::ReadDataById(did) => match self.dids.get(&did) {
                Some(_)
                    if self.extended_only.contains(&did) && self.session != Session::Extended =>
                {
                    vec![uds::NEGATIVE, sid, nrc::NOT_SUPPORTED_IN_ACTIVE_SESSION]
                }
                Some(value) => {
                    let mut out = vec![sid + 0x40, (did >> 8) as u8, did as u8];
                    out.extend_from_slice(value);
                    out
                }
                None => vec![uds::NEGATIVE, sid, nrc::REQUEST_OUT_OF_RANGE],
            },
            Request::ReadDtcByStatusMask(mask) => {
                let mut out = vec![sid + 0x40, uds::DTC_BY_STATUS_MASK, 0xFF];
                for dtc in self.dtcs.iter().filter(|d| d[3] & mask != 0) {
                    out.extend_from_slice(dtc);
                }
                out
            }
        })
    }
}

#[derive(Debug, Clone, Copy)]
struct Scheduled {
    at_ms: u64,
    frame: RxFrame,
}

/// The simulated bus. Holds ECUs by request ID, a clock, and frames in flight.
#[derive(Debug, Default)]
pub struct SimBus {
    pub ecus: HashMap<u16, SimEcu>,
    now_ms: u64,
    inbox: Vec<Scheduled>,
    /// Consecutive frames an ECU is holding until the tester sends flow control.
    held: HashMap<u16, (u16, Vec<Frame>, u64)>,
    /// Every frame the tester sent, in order: (time, CAN ID, bytes).
    pub sent: Vec<(u64, u16, Frame)>,
    requests: HashMap<u16, Reassembler>,
}

impl SimBus {
    pub fn new() -> Self {
        Self::default()
    }

    pub fn add(&mut self, ecu: SimEcu) {
        self.ecus.insert(ecu.request_id, ecu);
    }

    pub fn ecu(&self, request_id: u16) -> &SimEcu {
        &self.ecus[&request_id]
    }

    fn schedule(&mut self, at_ms: u64, can_id: u16, data: Frame) {
        self.inbox.push(Scheduled {
            at_ms,
            frame: RxFrame {
                can_id,
                data,
                at_ms,
            },
        });
    }

    /// Queue a reply payload: a single frame now, or a first frame with the rest held for flow control.
    fn queue_reply(&mut self, request_id: u16, response_id: u16, payload: &[u8], at_ms: u64) {
        let frames = isotp::segment(payload).expect("simulated replies are valid ISO-TP");
        self.schedule(at_ms, response_id, frames[0]);
        if frames.len() > 1 {
            self.held
                .insert(request_id, (response_id, frames[1..].to_vec(), at_ms));
        }
    }

    fn handle_request(&mut self, request_id: u16, payload: Vec<u8>) {
        let now = self.now_ms;
        let Some(ecu) = self.ecus.get_mut(&request_id) else {
            return;
        };
        ecu.received.push(payload.clone());
        let response_id = ecu.response_id;
        let fault = ecu.script.pop_front();
        let answer = ecu.answer(&payload, now);
        let sid = payload.first().copied().unwrap_or(0);
        let mut t = now + ECU_REPLY_MS;
        match fault {
            Some(Fault::Silent) => {}
            Some(Fault::Pending(n)) => {
                for _ in 0..n {
                    self.queue_reply(
                        request_id,
                        response_id,
                        &[uds::NEGATIVE, sid, nrc::RESPONSE_PENDING],
                        t,
                    );
                    t += PENDING_GAP_MS;
                }
                if let Some(a) = answer {
                    self.queue_reply(request_id, response_id, &a, t);
                }
            }
            Some(Fault::StaleReplyFirst(did)) => {
                self.queue_reply(
                    request_id,
                    response_id,
                    &[0x62, (did >> 8) as u8, did as u8, 0x00],
                    t,
                );
                if let Some(a) = answer {
                    self.queue_reply(request_id, response_id, &a, t + ECU_REPLY_MS);
                }
            }
            Some(Fault::Late(ms)) => {
                if let Some(a) = answer {
                    self.queue_reply(request_id, response_id, &a, now + ms);
                }
            }
            Some(Fault::Truncated) => {
                self.queue_reply(request_id, response_id, &[sid + 0x40, 0xF1], t);
            }
            Some(Fault::Negative(code)) => {
                self.queue_reply(request_id, response_id, &[uds::NEGATIVE, sid, code], t);
            }
            Some(Fault::NoiseFirst) => {
                let mut foreign = [isotp::PAD; 8];
                foreign[..4].copy_from_slice(&[0x03, 0x62, 0xF1, 0x87]);
                self.schedule(t, response_id + 1, foreign);
                let mut echo = [isotp::PAD; 8];
                echo[..4].copy_from_slice(&[0x03, 0x62, 0xF1, 0x87]);
                self.schedule(t, request_id, echo);
                if let Some(a) = answer {
                    self.queue_reply(request_id, response_id, &a, t + ECU_REPLY_MS);
                }
            }
            None => {
                if let Some(a) = answer {
                    self.queue_reply(request_id, response_id, &a, t);
                }
            }
        }
    }
}

impl DiagTransport for SimBus {
    fn is_simulated(&self) -> bool {
        true
    }

    fn now_ms(&self) -> u64 {
        self.now_ms
    }

    fn send(&mut self, can_id: u16, frame: Frame) -> Result<(), TransportError> {
        self.now_ms += 1;
        self.sent.push((self.now_ms, can_id, frame));
        if isotp::is_flow_control(&frame) {
            if let Some((response_id, rest, _)) = self.held.remove(&can_id) {
                let mut t = self.now_ms + 1;
                for f in rest {
                    self.schedule(t, response_id, f);
                    t += 1;
                }
            }
            return Ok(());
        }
        if !self.ecus.contains_key(&can_id) {
            // Nobody listens on this ID; the frame goes unanswered, as on a real bus.
            return Ok(());
        }
        let feed = self.requests.entry(can_id).or_default().feed(&frame);
        if let Ok(Feed::Complete(payload)) = feed {
            self.handle_request(can_id, payload);
        }
        Ok(())
    }

    fn receive_until(&mut self, deadline_ms: u64) -> Option<RxFrame> {
        let next = self
            .inbox
            .iter()
            .enumerate()
            .filter(|(_, s)| s.at_ms <= deadline_ms)
            .min_by_key(|(_, s)| s.at_ms)
            .map(|(i, _)| i);
        match next {
            Some(i) => {
                let s = self.inbox.remove(i);
                self.now_ms = self.now_ms.max(s.at_ms);
                Some(s.frame)
            }
            None => {
                self.now_ms = self.now_ms.max(deadline_ms);
                None
            }
        }
    }
}
