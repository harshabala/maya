//! Listen-only SLCAN bring-up. Fail closed unless silent mode is confirmed.

use crate::AdapterError;
use std::time::{Duration, Instant};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SilentOpenMode {
    /// LAWICEL `L\r` opened the channel in listen-only mode. `O\r` must not be sent.
    LawicelListen,
    /// Firmware rejected `L\r`; `M1\r` then `O\r` both succeeded.
    CanableM1ThenO,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CmdResult {
    Ok,
    Rejected,
    Unconfirmed,
}

pub trait SlcanIo {
    fn write_all(&mut self, data: &[u8]) -> Result<(), AdapterError>;
    fn read(&mut self, buf: &mut [u8]) -> Result<usize, AdapterError>;
}

fn is_frame_start(b: u8) -> bool {
    matches!(b, b't' | b'T' | b'r' | b'R')
}

/// LAWICEL / CANable command results: CR or `z`/`Z` = OK, BEL = rejected.
/// Complete CAN lines are skipped (moved to the front after the control token).
pub fn take_control_response(buf: &mut Vec<u8>) -> Option<CmdResult> {
    let mut held_frames = Vec::new();
    let result = loop {
        if buf.is_empty() {
            break None;
        }
        if buf[0] == 0x07 {
            buf.remove(0);
            break Some(CmdResult::Rejected);
        }
        if is_frame_start(buf[0]) {
            match buf.iter().position(|b| *b == b'\r' || *b == b'\n') {
                Some(pos) => held_frames.extend(buf.drain(..=pos)),
                None => break None,
            }
            continue;
        }
        let pos = match buf.iter().position(|b| *b == b'\r' || *b == b'\n') {
            Some(p) => p,
            None => break None,
        };
        let line = buf.drain(..=pos).collect::<Vec<_>>();
        let text = std::str::from_utf8(&line).unwrap_or("").trim();
        if text.is_empty() || text.eq_ignore_ascii_case("z") {
            break Some(CmdResult::Ok);
        }
        // Unexpected echo of the command letter; keep scanning.
    };
    if !held_frames.is_empty() {
        held_frames.append(buf);
        *buf = held_frames;
    }
    result
}

/// Drop leftover CR / BEL / z acknowledgements. Leave CAN frames in place.
pub fn drain_control_tokens(buf: &mut Vec<u8>) {
    loop {
        if buf.is_empty() {
            return;
        }
        if buf[0] == 0x07 {
            buf.remove(0);
            continue;
        }
        if buf[0] == b't' || buf[0] == b'T' || buf[0] == b'r' || buf[0] == b'R' {
            return;
        }
        if matches!(buf[0], b'\r' | b'\n' | b'z' | b'Z') {
            buf.remove(0);
            continue;
        }
        if take_control_response(buf).is_some() {
            continue;
        }
        return;
    }
}

fn await_response(
    io: &mut dyn SlcanIo,
    buf: &mut Vec<u8>,
    timeout: Duration,
) -> Result<CmdResult, AdapterError> {
    let deadline = Instant::now() + timeout;
    loop {
        if let Some(result) = take_control_response(buf) {
            return Ok(result);
        }
        if Instant::now() >= deadline {
            return Ok(CmdResult::Unconfirmed);
        }
        let mut tmp = [0u8; 64];
        match io.read(&mut tmp) {
            Ok(0) => return Ok(CmdResult::Unconfirmed),
            Ok(n) => buf.extend_from_slice(&tmp[..n]),
            Err(AdapterError::Io(err)) if err.kind() == std::io::ErrorKind::TimedOut => continue,
            Err(err) => return Err(err),
        }
    }
}

fn command(
    io: &mut dyn SlcanIo,
    buf: &mut Vec<u8>,
    cmd: &[u8],
    timeout: Duration,
) -> Result<CmdResult, AdapterError> {
    io.write_all(cmd)?;
    await_response(io, buf, timeout)
}

fn close_best_effort(io: &mut dyn SlcanIo) {
    let _ = io.write_all(b"C\r");
}

/// Confirm listen-only before the channel is opened in a transmitting mode.
///
/// Order: `C` (verify) → `S6` (verify) → `L` (verify).
/// `M1` then `O` only if `L` is **explicitly** rejected (BEL).
/// Timeout / missing ACK is not confirmation and does not send `O`.
pub fn confirm_listen_only(
    io: &mut dyn SlcanIo,
    buf: &mut Vec<u8>,
    timeout: Duration,
) -> Result<SilentOpenMode, AdapterError> {
    match command(io, buf, b"C\r", timeout)? {
        CmdResult::Ok => {}
        CmdResult::Rejected | CmdResult::Unconfirmed => {
            close_best_effort(io);
            return Err(AdapterError::SilentUnconfirmed);
        }
    }
    match command(io, buf, b"S6\r", timeout)? {
        CmdResult::Ok => {}
        CmdResult::Rejected | CmdResult::Unconfirmed => {
            close_best_effort(io);
            return Err(AdapterError::SilentUnconfirmed);
        }
    }
    match command(io, buf, b"L\r", timeout)? {
        CmdResult::Ok => {
            drain_control_tokens(buf);
            return Ok(SilentOpenMode::LawicelListen);
        }
        CmdResult::Unconfirmed => {
            close_best_effort(io);
            return Err(AdapterError::SilentUnconfirmed);
        }
        CmdResult::Rejected => {}
    }
    match command(io, buf, b"M1\r", timeout)? {
        CmdResult::Ok => {}
        CmdResult::Rejected | CmdResult::Unconfirmed => {
            close_best_effort(io);
            return Err(AdapterError::SilentUnconfirmed);
        }
    }
    match command(io, buf, b"O\r", timeout)? {
        CmdResult::Ok => {
            drain_control_tokens(buf);
            Ok(SilentOpenMode::CanableM1ThenO)
        }
        CmdResult::Rejected | CmdResult::Unconfirmed => {
            close_best_effort(io);
            Err(AdapterError::SilentUnconfirmed)
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::VecDeque;

    struct Scripted {
        writes: Vec<u8>,
        reads: VecDeque<Result<Vec<u8>, std::io::ErrorKind>>,
    }

    impl Scripted {
        fn new(reads: Vec<Result<Vec<u8>, std::io::ErrorKind>>) -> Self {
            Self {
                writes: Vec::new(),
                reads: reads.into(),
            }
        }
    }

    impl SlcanIo for Scripted {
        fn write_all(&mut self, data: &[u8]) -> Result<(), AdapterError> {
            self.writes.extend_from_slice(data);
            Ok(())
        }
        fn read(&mut self, buf: &mut [u8]) -> Result<usize, AdapterError> {
            match self.reads.pop_front() {
                None | Some(Err(std::io::ErrorKind::TimedOut)) => Err(AdapterError::Io(
                    std::io::Error::new(std::io::ErrorKind::TimedOut, "timeout"),
                )),
                Some(Err(kind)) => Err(AdapterError::Io(std::io::Error::new(kind, "io"))),
                Some(Ok(data)) => {
                    let n = data.len().min(buf.len());
                    buf[..n].copy_from_slice(&data[..n]);
                    Ok(n)
                }
            }
        }
    }

    fn run(
        reads: Vec<Result<Vec<u8>, std::io::ErrorKind>>,
    ) -> (Result<SilentOpenMode, AdapterError>, Vec<u8>) {
        let mut io = Scripted::new(reads);
        let mut buf = Vec::new();
        let result = confirm_listen_only(&mut io, &mut buf, Duration::from_millis(30));
        (result, io.writes)
    }

    fn cr() -> Result<Vec<u8>, std::io::ErrorKind> {
        Ok(b"\r".to_vec())
    }
    fn bel() -> Result<Vec<u8>, std::io::ErrorKind> {
        Ok(vec![0x07])
    }
    fn to() -> Result<Vec<u8>, std::io::ErrorKind> {
        Err(std::io::ErrorKind::TimedOut)
    }

    #[test]
    fn lawicel_l_success_never_sends_o() {
        let (result, writes) = run(vec![cr(), cr(), cr()]);
        assert_eq!(result.unwrap(), SilentOpenMode::LawicelListen);
        assert_eq!(writes, b"C\rS6\rL\r".to_vec());
        assert!(!writes.windows(2).any(|w| w == b"O\r"));
        assert!(!writes.windows(3).any(|w| w == b"M1\r"));
    }

    #[test]
    fn l_rejected_m1_o_fallback() {
        let (result, writes) = run(vec![cr(), cr(), bel(), cr(), cr()]);
        assert_eq!(result.unwrap(), SilentOpenMode::CanableM1ThenO);
        assert_eq!(writes, b"C\rS6\rL\rM1\rO\r".to_vec());
    }

    #[test]
    fn both_silent_mechanisms_fail_closed_no_o() {
        let (result, writes) = run(vec![cr(), cr(), bel(), bel()]);
        assert!(matches!(result, Err(AdapterError::SilentUnconfirmed)));
        assert!(!writes.windows(2).any(|w| w == b"O\r"));
        assert!(writes.ends_with(b"C\r"));
    }

    #[test]
    fn l_timeout_is_not_rejection_and_does_not_open() {
        let (result, writes) = run(vec![cr(), cr(), to(), to(), to(), to(), to()]);
        assert!(matches!(result, Err(AdapterError::SilentUnconfirmed)));
        assert_eq!(writes.windows(2).filter(|w| *w == b"L\r").count(), 1);
        assert!(!writes.windows(3).any(|w| w == b"M1\r"));
        assert!(!writes.windows(2).any(|w| w == b"O\r"));
    }

    #[test]
    fn negative_s6_never_sends_o() {
        let (result, writes) = run(vec![cr(), bel()]);
        assert!(matches!(result, Err(AdapterError::SilentUnconfirmed)));
        assert!(!writes.windows(2).any(|w| w == b"O\r"));
        assert!(!writes.windows(2).any(|w| w == b"L\r"));
    }

    #[test]
    fn drain_leaves_can_frames() {
        let mut buf = b"\r\x07t100100\r".to_vec();
        drain_control_tokens(&mut buf);
        assert_eq!(buf, b"t100100\r");
    }
}
