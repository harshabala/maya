//! UDS (ISO 14229) requests Maya may build, and the responses it accepts.
//!
//! `Request` is a closed set of read services. Write-class services
//! (0x2E, 0x2F, 0x31, 0x34…, 0x3D, 0x27, 0x14, 0x11, 0x28, 0x85, …) have no variant,
//! so they cannot be constructed. `decode_request` is the independent re-parse
//! used by control C3: it rejects every service ID outside that set.

use thiserror::Error;

/// Diagnostic sessions Maya may enter. Programming (0x02) has no variant.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum Session {
    Default,
    Extended,
}

impl Session {
    pub fn sub_function(self) -> u8 {
        match self {
            Session::Default => 0x01,
            Session::Extended => 0x03,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum Request {
    /// 0x10: change session.
    SessionControl(Session),
    /// 0x3E: keep the current session alive. `suppress` asks for no positive reply.
    TesterPresent { suppress: bool },
    /// 0x22: read one data identifier.
    ReadDataById(u16),
    /// 0x19 0x02: report DTCs matching a status mask.
    ReadDtcByStatusMask(u8),
}

pub const SID_SESSION: u8 = 0x10;
pub const SID_TESTER_PRESENT: u8 = 0x3E;
pub const SID_READ_DID: u8 = 0x22;
pub const SID_READ_DTC: u8 = 0x19;
pub const DTC_BY_STATUS_MASK: u8 = 0x02;
pub const NEGATIVE: u8 = 0x7F;

/// Negative response codes Maya treats specially.
pub mod nrc {
    pub const SERVICE_NOT_SUPPORTED: u8 = 0x11;
    pub const SUB_FUNCTION_NOT_SUPPORTED: u8 = 0x12;
    pub const CONDITIONS_NOT_CORRECT: u8 = 0x22;
    pub const REQUEST_OUT_OF_RANGE: u8 = 0x31;
    pub const RESPONSE_PENDING: u8 = 0x78;
    pub const NOT_SUPPORTED_IN_ACTIVE_SESSION: u8 = 0x7F;
}

impl Request {
    pub fn service_id(&self) -> u8 {
        match self {
            Request::SessionControl(_) => SID_SESSION,
            Request::TesterPresent { .. } => SID_TESTER_PRESENT,
            Request::ReadDataById(_) => SID_READ_DID,
            Request::ReadDtcByStatusMask(_) => SID_READ_DTC,
        }
    }

    pub fn encode(&self) -> Vec<u8> {
        match *self {
            Request::SessionControl(s) => vec![SID_SESSION, s.sub_function()],
            Request::TesterPresent { suppress } => {
                vec![SID_TESTER_PRESENT, if suppress { 0x80 } else { 0x00 }]
            }
            Request::ReadDataById(did) => vec![SID_READ_DID, (did >> 8) as u8, did as u8],
            Request::ReadDtcByStatusMask(mask) => vec![SID_READ_DTC, DTC_BY_STATUS_MASK, mask],
        }
    }

    /// Whether a positive reply is expected at all.
    pub fn expects_reply(&self) -> bool {
        !matches!(self, Request::TesterPresent { suppress: true })
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Error)]
pub enum UdsError {
    #[error("empty message")]
    Empty,
    #[error("service 0x{0:02X} is not permitted: only reads exist in this build")]
    ServiceNotPermitted(u8),
    #[error("malformed request for service 0x{0:02X}")]
    MalformedRequest(u8),
    #[error("malformed response")]
    MalformedResponse,
}

/// Independent re-parse of encoded bytes (C3). It shares no code with `encode`,
/// so a bug in one is caught by the other.
pub fn decode_request(bytes: &[u8]) -> Result<Request, UdsError> {
    let (&sid, rest) = bytes.split_first().ok_or(UdsError::Empty)?;
    match (sid, rest) {
        (SID_SESSION, [0x01]) => Ok(Request::SessionControl(Session::Default)),
        (SID_SESSION, [0x03]) => Ok(Request::SessionControl(Session::Extended)),
        (SID_SESSION, _) => Err(UdsError::ServiceNotPermitted(sid)),
        (SID_TESTER_PRESENT, [0x00]) => Ok(Request::TesterPresent { suppress: false }),
        (SID_TESTER_PRESENT, [0x80]) => Ok(Request::TesterPresent { suppress: true }),
        (SID_READ_DID, [hi, lo]) => Ok(Request::ReadDataById(u16::from_be_bytes([*hi, *lo]))),
        (SID_READ_DTC, [DTC_BY_STATUS_MASK, mask]) => Ok(Request::ReadDtcByStatusMask(*mask)),
        (SID_TESTER_PRESENT | SID_READ_DID | SID_READ_DTC, _) => {
            Err(UdsError::MalformedRequest(sid))
        }
        _ => Err(UdsError::ServiceNotPermitted(sid)),
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Response {
    /// Positive response: `sid` is the response SID (request + 0x40); `data` follows it.
    Positive { sid: u8, data: Vec<u8> },
    /// 0x7F <request sid> <nrc>.
    Negative { request_sid: u8, nrc: u8 },
}

impl Response {
    pub fn parse(bytes: &[u8]) -> Result<Response, UdsError> {
        match bytes {
            [] => Err(UdsError::Empty),
            [NEGATIVE, request_sid, nrc] => Ok(Response::Negative {
                request_sid: *request_sid,
                nrc: *nrc,
            }),
            [NEGATIVE, ..] => Err(UdsError::MalformedResponse),
            [sid, data @ ..] => Ok(Response::Positive {
                sid: *sid,
                data: data.to_vec(),
            }),
        }
    }

    pub fn is_pending(&self) -> bool {
        matches!(
            self,
            Response::Negative {
                nrc: nrc::RESPONSE_PENDING,
                ..
            }
        )
    }
}

/// Why a response cannot be attributed to the request in flight (C7).
#[derive(Debug, Clone, PartialEq, Eq, Error)]
pub enum Mismatch {
    #[error("positive response SID 0x{got:02X}, expected 0x{expected:02X}")]
    WrongService { expected: u8, got: u8 },
    #[error("negative response is for service 0x{got:02X}, not 0x{expected:02X}")]
    NegativeForOtherService { expected: u8, got: u8 },
    #[error("response does not echo the request parameters")]
    EchoMismatch,
    #[error("response is too short")]
    Truncated,
}

/// Checks that `response` answers `request`. On success it returns the payload
/// after the echoed parameters (for a DID read: the DID's data bytes).
pub fn attribute(request: &Request, response: &Response) -> Result<Vec<u8>, Mismatch> {
    let expected = request.service_id();
    match response {
        Response::Negative { request_sid, .. } if *request_sid != expected => {
            Err(Mismatch::NegativeForOtherService {
                expected,
                got: *request_sid,
            })
        }
        Response::Negative { .. } => Ok(Vec::new()),
        Response::Positive { sid, .. } if *sid != expected + 0x40 => Err(Mismatch::WrongService {
            expected: expected + 0x40,
            got: *sid,
        }),
        Response::Positive { data, .. } => match *request {
            Request::SessionControl(s) => match data.first() {
                Some(&sub) if sub == s.sub_function() => Ok(data[1..].to_vec()),
                Some(_) => Err(Mismatch::EchoMismatch),
                None => Err(Mismatch::Truncated),
            },
            Request::TesterPresent { .. } => match data.first() {
                Some(&0x00) => Ok(Vec::new()),
                Some(_) => Err(Mismatch::EchoMismatch),
                None => Err(Mismatch::Truncated),
            },
            Request::ReadDataById(did) => {
                if data.len() < 2 {
                    Err(Mismatch::Truncated)
                } else if u16::from_be_bytes([data[0], data[1]]) != did {
                    Err(Mismatch::EchoMismatch)
                } else {
                    Ok(data[2..].to_vec())
                }
            }
            Request::ReadDtcByStatusMask(_) => match data.first() {
                Some(&DTC_BY_STATUS_MASK) => Ok(data[1..].to_vec()),
                Some(_) => Err(Mismatch::EchoMismatch),
                None => Err(Mismatch::Truncated),
            },
        },
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_request_survives_encode_then_decode() {
        let all = [
            Request::SessionControl(Session::Default),
            Request::SessionControl(Session::Extended),
            Request::TesterPresent { suppress: false },
            Request::TesterPresent { suppress: true },
            Request::ReadDataById(0xF187),
            Request::ReadDataById(0x0000),
            Request::ReadDtcByStatusMask(0xFF),
        ];
        for r in all {
            assert_eq!(decode_request(&r.encode()), Ok(r));
        }
    }

    #[test]
    fn every_service_outside_the_read_set_is_rejected() {
        for sid in 0u8..=0xFF {
            let allowed = [SID_SESSION, SID_TESTER_PRESENT, SID_READ_DID, SID_READ_DTC];
            if allowed.contains(&sid) {
                continue;
            }
            for tail in [vec![], vec![0x01], vec![0xF1, 0x87], vec![0x01, 0x02, 0x03]] {
                let mut bytes = vec![sid];
                bytes.extend(tail);
                assert_eq!(
                    decode_request(&bytes),
                    Err(UdsError::ServiceNotPermitted(sid)),
                    "sid 0x{sid:02X}"
                );
            }
        }
    }

    #[test]
    fn programming_and_unknown_sessions_are_rejected() {
        for sub in [0x00, 0x02, 0x04, 0x40, 0x60, 0xFF] {
            assert_eq!(
                decode_request(&[SID_SESSION, sub]),
                Err(UdsError::ServiceNotPermitted(SID_SESSION))
            );
        }
    }

    #[test]
    fn other_dtc_subfunctions_are_malformed() {
        // 0x19 0x01 (count), 0x19 0x04 (snapshot) etc. are not in the catalogue yet.
        assert_eq!(
            decode_request(&[SID_READ_DTC, 0x01, 0xFF]),
            Err(UdsError::MalformedRequest(SID_READ_DTC))
        );
    }

    #[test]
    fn attribution_requires_the_echo() {
        let req = Request::ReadDataById(0xF187);
        let good = Response::parse(&[0x62, 0xF1, 0x87, b'5', b'Q']).unwrap();
        assert_eq!(attribute(&req, &good), Ok(vec![b'5', b'Q']));
        let other_did = Response::parse(&[0x62, 0xF1, 0x89, b'0']).unwrap();
        assert_eq!(attribute(&req, &other_did), Err(Mismatch::EchoMismatch));
        let other_service = Response::parse(&[0x59, 0x02, 0xFF]).unwrap();
        assert!(matches!(
            attribute(&req, &other_service),
            Err(Mismatch::WrongService { .. })
        ));
        let negative_elsewhere = Response::parse(&[0x7F, 0x19, 0x31]).unwrap();
        assert!(matches!(
            attribute(&req, &negative_elsewhere),
            Err(Mismatch::NegativeForOtherService { .. })
        ));
        assert_eq!(
            attribute(&req, &Response::parse(&[0x62, 0xF1]).unwrap()),
            Err(Mismatch::Truncated)
        );
    }

    #[test]
    fn malformed_negative_response_is_rejected() {
        assert_eq!(
            Response::parse(&[0x7F, 0x22]),
            Err(UdsError::MalformedResponse)
        );
        assert!(Response::parse(&[0x7F, 0x22, 0x78]).unwrap().is_pending());
    }
}
