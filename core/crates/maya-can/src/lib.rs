//! Classic CAN 2.0 + SLCAN text + append-only raw logs.
//!
//! This crate never talks to a serial port. Encoding a frame as SLCAN text is for
//! fixtures and logs only. Live adapters must not write `t`/`T`/`r`/`R` to the bus.

mod log;

pub use log::{
    read_log, sha256_hex, verify_hash, write_log, LogError, LoggedFrame, RawLog, LOG_SCHEMA_VERSION,
};

use serde::{Deserialize, Serialize};
use thiserror::Error;

/// One classic CAN 2.0 frame. CAN-FD is out of scope until adapter firmware is confirmed.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CanFrame {
    pub arbitration_id: u32,
    pub extended: bool,
    pub remote: bool,
    pub dlc: u8,
    pub data: Vec<u8>,
}

impl CanFrame {
    pub fn data_hex(&self) -> String {
        self.data.iter().map(|b| format!("{b:02X}")).collect()
    }
}

#[derive(Debug, Error, PartialEq, Eq)]
pub enum SlcanError {
    #[error("empty SLCAN line")]
    Empty,
    #[error("unsupported SLCAN command '{0}'")]
    Unsupported(char),
    #[error("malformed SLCAN frame")]
    Malformed,
}

/// Parse a single SLCAN text line from CANable stock firmware.
/// Incoming data frames: `tIIILDD…` (11-bit) or `TIIIIIIIILDD…` (29-bit).
pub fn parse_slcan_line(line: &str) -> Result<SlcanMessage, SlcanError> {
    let line = line.trim_end_matches(['\r', '\n']);
    if line.is_empty() {
        return Err(SlcanError::Empty);
    }
    let cmd = line.chars().next().ok_or(SlcanError::Empty)?;
    match cmd {
        't' => Ok(SlcanMessage::Frame(parse_data_frame(line, false, false)?)),
        'T' => Ok(SlcanMessage::Frame(parse_data_frame(line, true, false)?)),
        'r' => Ok(SlcanMessage::Frame(parse_data_frame(line, false, true)?)),
        'R' => Ok(SlcanMessage::Frame(parse_data_frame(line, true, true)?)),
        'z' | 'Z' => Ok(SlcanMessage::Ack),
        '\u{7}' => Ok(SlcanMessage::Bell),
        other => Err(SlcanError::Unsupported(other)),
    }
}

/// Parse a capture dump of SLCAN lines (one frame per line). Skips blanks and acks.
pub fn parse_slcan_dump(text: &str) -> Result<Vec<CanFrame>, SlcanError> {
    let mut frames = Vec::new();
    for line in text.lines() {
        match parse_slcan_line(line) {
            Ok(SlcanMessage::Frame(f)) => frames.push(f),
            Ok(SlcanMessage::Ack | SlcanMessage::Bell) => {}
            Err(SlcanError::Empty) => {}
            Err(err) => return Err(err),
        }
    }
    Ok(frames)
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum SlcanMessage {
    Frame(CanFrame),
    Ack,
    Bell,
}

fn parse_data_frame(line: &str, extended: bool, remote: bool) -> Result<CanFrame, SlcanError> {
    let id_len = if extended { 8 } else { 3 };
    let body = line.get(1..).ok_or(SlcanError::Malformed)?;
    if body.len() < id_len + 1 {
        return Err(SlcanError::Malformed);
    }
    let id = u32::from_str_radix(&body[..id_len], 16).map_err(|_| SlcanError::Malformed)?;
    let dlc =
        u8::from_str_radix(&body[id_len..id_len + 1], 16).map_err(|_| SlcanError::Malformed)?;
    if dlc > 8 {
        return Err(SlcanError::Malformed);
    }
    let data_hex = &body[id_len + 1..];
    if remote {
        return Ok(CanFrame {
            arbitration_id: id,
            extended,
            remote: true,
            dlc,
            data: vec![],
        });
    }
    if data_hex.len() < (dlc as usize) * 2 {
        return Err(SlcanError::Malformed);
    }
    let mut data = Vec::with_capacity(dlc as usize);
    let bytes = &data_hex[..(dlc as usize) * 2];
    for chunk in bytes.as_bytes().chunks(2) {
        let s = std::str::from_utf8(chunk).map_err(|_| SlcanError::Malformed)?;
        data.push(u8::from_str_radix(s, 16).map_err(|_| SlcanError::Malformed)?);
    }
    Ok(CanFrame {
        arbitration_id: id,
        extended,
        remote: false,
        dlc,
        data,
    })
}

/// Format a frame as an SLCAN *receive* dump line. Not a bus transmit API.
pub fn format_slcan_rx_line(frame: &CanFrame) -> String {
    let cmd = match (frame.extended, frame.remote) {
        (false, false) => 't',
        (true, false) => 'T',
        (false, true) => 'r',
        (true, true) => 'R',
    };
    let mut out = String::new();
    out.push(cmd);
    if frame.extended {
        out.push_str(&format!("{:08X}", frame.arbitration_id));
    } else {
        out.push_str(&format!("{:03X}", frame.arbitration_id));
    }
    out.push_str(&format!("{:X}", frame.dlc));
    if !frame.remote {
        for b in &frame.data {
            out.push_str(&format!("{b:02X}"));
        }
    }
    out.push('\r');
    out
}

pub fn slcan_close() -> &'static str {
    "C\r"
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_standard_data_frame() {
        let msg = parse_slcan_line("t12381122334455667788\r").unwrap();
        match msg {
            SlcanMessage::Frame(f) => {
                assert_eq!(f.arbitration_id, 0x123);
                assert!(!f.extended);
                assert_eq!(f.dlc, 8);
                assert_eq!(f.data, vec![0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88]);
            }
            _ => panic!("expected frame"),
        }
    }

    #[test]
    fn rejects_empty() {
        assert_eq!(parse_slcan_line("\r"), Err(SlcanError::Empty));
    }

    #[test]
    fn round_trip_standard() {
        let original = parse_slcan_line("t7DF81122334455667788").unwrap();
        if let SlcanMessage::Frame(f) = original {
            let encoded = format_slcan_rx_line(&f);
            let again = parse_slcan_line(&encoded).unwrap();
            assert_eq!(again, SlcanMessage::Frame(f));
        }
    }

    #[test]
    fn malformed_short_id_is_error() {
        assert!(parse_slcan_line("t12").is_err());
    }

    #[test]
    fn parse_dump_skips_blank() {
        let frames = parse_slcan_dump("\n\nt100100\n\n").unwrap();
        assert_eq!(frames.len(), 1);
        assert_eq!(frames[0].arbitration_id, 0x100);
    }

    #[test]
    fn parses_extended_data_frame() {
        let msg = parse_slcan_line("T0000012381122334455667788\r").unwrap();
        match msg {
            SlcanMessage::Frame(f) => {
                assert!(f.extended);
                assert!(!f.remote);
                assert_eq!(f.arbitration_id, 0x123);
                assert_eq!(f.dlc, 8);
                assert_eq!(f.data, vec![0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88]);
            }
            _ => panic!("expected frame"),
        }
    }

    #[test]
    fn parses_standard_remote_frame() {
        let msg = parse_slcan_line("r7DF8\r").unwrap();
        match msg {
            SlcanMessage::Frame(f) => {
                assert!(!f.extended);
                assert!(f.remote);
                assert_eq!(f.arbitration_id, 0x7DF);
                assert_eq!(f.dlc, 8);
                assert!(f.data.is_empty());
            }
            _ => panic!("expected frame"),
        }
    }

    #[test]
    fn parses_extended_remote_frame() {
        let msg = parse_slcan_line("R000001238\r").unwrap();
        match msg {
            SlcanMessage::Frame(f) => {
                assert!(f.extended);
                assert!(f.remote);
                assert_eq!(f.arbitration_id, 0x123);
                assert_eq!(f.dlc, 8);
            }
            _ => panic!("expected frame"),
        }
    }

    #[test]
    fn rejects_malformed_hex() {
        assert_eq!(
            parse_slcan_line("t12G81122334455667788"),
            Err(SlcanError::Malformed)
        );
        assert_eq!(parse_slcan_line("t1232GG"), Err(SlcanError::Malformed));
    }

    #[test]
    fn rejects_invalid_dlc() {
        assert_eq!(
            parse_slcan_line("t1239112233445566778899"),
            Err(SlcanError::Malformed)
        );
    }

    #[test]
    fn rejects_truncated_payload() {
        assert_eq!(parse_slcan_line("t1238112233"), Err(SlcanError::Malformed));
    }

    #[test]
    fn malformed_adapter_fixture_is_rejected() {
        let dump = include_str!("../../../../fixtures/replay/malformed-adapter.slcan");
        assert!(parse_slcan_dump(dump).is_err());
    }

    #[test]
    fn round_trip_extended_and_remote() {
        for line in ["T00000ABC21122\r", "r1230\r", "R1A2B3C4D4\r"] {
            let SlcanMessage::Frame(f) = parse_slcan_line(line).unwrap() else {
                panic!("{line}");
            };
            let encoded = format_slcan_rx_line(&f);
            let SlcanMessage::Frame(again) = parse_slcan_line(&encoded).unwrap() else {
                panic!("reparse {encoded}");
            };
            assert_eq!(f, again, "{line}");
        }
    }
}
