use crate::slcan_setup::{confirm_listen_only, drain_control_tokens, SilentOpenMode, SlcanIo};
use crate::{AdapterError, AdapterIdentity, CanConfig, CanSource, SourceKind};
use maya_can::{parse_slcan_line, LoggedFrame, SlcanMessage};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

const LIVE_CMD_TIMEOUT: Duration = Duration::from_millis(500);

struct LivePort(Box<dyn serialport::SerialPort>);

impl SlcanIo for LivePort {
    fn write_all(&mut self, data: &[u8]) -> Result<(), AdapterError> {
        std::io::Write::write_all(&mut self.0, data)?;
        Ok(())
    }

    fn read(&mut self, buf: &mut [u8]) -> Result<usize, AdapterError> {
        Ok(std::io::Read::read(&mut self.0, buf)?)
    }
}

enum PortInner {
    Live(LivePort),
    #[cfg(test)]
    Scripted(ScriptedIo),
}

impl SlcanIo for PortInner {
    fn write_all(&mut self, data: &[u8]) -> Result<(), AdapterError> {
        match self {
            PortInner::Live(p) => p.write_all(data),
            #[cfg(test)]
            PortInner::Scripted(p) => p.write_all(data),
        }
    }

    fn read(&mut self, buf: &mut [u8]) -> Result<usize, AdapterError> {
        match self {
            PortInner::Live(p) => p.read(buf),
            #[cfg(test)]
            PortInner::Scripted(p) => p.read(buf),
        }
    }
}

/// Live CANable over USB CDC. Opens listen-only only. Never writes CAN data frames.
pub struct SerialListenOnly {
    path: String,
    inner: Option<PortInner>,
    buf: Vec<u8>,
    timestamp_base: u64,
    silent_mode: Option<SilentOpenMode>,
}

impl SerialListenOnly {
    pub fn new(path: impl Into<String>) -> Self {
        Self {
            path: path.into(),
            inner: None,
            buf: Vec::new(),
            timestamp_base: 0,
            silent_mode: None,
        }
    }

    fn now_ns(&self) -> u64 {
        SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .map(|d| d.as_nanos() as u64)
            .unwrap_or(0)
    }

    fn take_frame_from_buf(&mut self) -> Result<Option<LoggedFrame>, AdapterError> {
        while !self.buf.is_empty() {
            if self.buf[0] == 0x07 {
                self.buf.remove(0);
                continue;
            }
            let Some(pos) = self.buf.iter().position(|b| *b == b'\r' || *b == b'\n') else {
                return Ok(None);
            };
            let line = self.buf.drain(..=pos).collect::<Vec<_>>();
            let text = String::from_utf8_lossy(&line);
            match parse_slcan_line(text.as_ref()) {
                Ok(SlcanMessage::Frame(frame)) => {
                    let ts = self.now_ns().saturating_sub(self.timestamp_base);
                    return Ok(Some(LoggedFrame::from_rx(ts, "obd_can", &frame)));
                }
                Ok(_) | Err(maya_can::SlcanError::Empty) => continue,
                Err(err) => return Err(AdapterError::Message(format!("slcan parse: {err}"))),
            }
        }
        Ok(None)
    }
}

impl CanSource for SerialListenOnly {
    fn identity(&self) -> AdapterIdentity {
        AdapterIdentity {
            kind: SourceKind::Serial,
            path: Some(self.path.clone()),
            label: self.path.clone(),
        }
    }

    fn open(&mut self, cfg: &CanConfig) -> Result<(), AdapterError> {
        cfg.validate()?;
        let mut inner = match self.inner.take() {
            Some(existing) => existing,
            None => {
                let port = serialport::new(&self.path, 115_200)
                    .timeout(Duration::from_millis(50))
                    .open()
                    .map_err(|e| AdapterError::Message(format!("open {}: {e}", self.path)))?;
                PortInner::Live(LivePort(port))
            }
        };
        self.buf.clear();
        match confirm_listen_only(&mut inner, &mut self.buf, LIVE_CMD_TIMEOUT) {
            Ok(mode) => {
                drain_control_tokens(&mut self.buf);
                self.timestamp_base = self.now_ns();
                self.silent_mode = Some(mode);
                self.inner = Some(inner);
                Ok(())
            }
            Err(err) => {
                self.inner = None;
                self.silent_mode = None;
                Err(err)
            }
        }
    }

    fn close(&mut self) -> Result<(), AdapterError> {
        if let Some(mut inner) = self.inner.take() {
            let _ = inner.write_all(b"C\r");
        }
        self.silent_mode = None;
        Ok(())
    }

    fn recv(&mut self) -> Result<Option<LoggedFrame>, AdapterError> {
        if self.inner.is_none() {
            return Err(AdapterError::Closed);
        }
        loop {
            if let Some(frame) = self.take_frame_from_buf()? {
                return Ok(Some(frame));
            }
            let inner = self.inner.as_mut().ok_or(AdapterError::Closed)?;
            let mut tmp = [0u8; 256];
            match inner.read(&mut tmp) {
                Ok(0) => return Ok(None),
                Ok(n) => {
                    self.buf.extend_from_slice(&tmp[..n]);
                }
                Err(AdapterError::Io(err)) if err.kind() == std::io::ErrorKind::TimedOut => {
                    return Ok(None);
                }
                Err(err) => return Err(err),
            }
        }
    }
}

#[cfg(test)]
struct ScriptedIo {
    writes: Vec<u8>,
    reads: std::collections::VecDeque<Result<Vec<u8>, std::io::ErrorKind>>,
    read_count: usize,
}

#[cfg(test)]
impl ScriptedIo {
    fn new(reads: Vec<Result<Vec<u8>, std::io::ErrorKind>>) -> Self {
        Self {
            writes: Vec::new(),
            reads: reads.into(),
            read_count: 0,
        }
    }
}

#[cfg(test)]
impl SlcanIo for ScriptedIo {
    fn write_all(&mut self, data: &[u8]) -> Result<(), AdapterError> {
        self.writes.extend_from_slice(data);
        Ok(())
    }

    fn read(&mut self, buf: &mut [u8]) -> Result<usize, AdapterError> {
        self.read_count += 1;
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

#[cfg(test)]
impl SerialListenOnly {
    fn scripted(reads: Vec<Result<Vec<u8>, std::io::ErrorKind>>) -> Self {
        Self {
            path: "scripted".into(),
            inner: Some(PortInner::Scripted(ScriptedIo::new(reads))),
            buf: Vec::new(),
            timestamp_base: 0,
            silent_mode: None,
        }
    }

    fn read_count(&self) -> usize {
        match &self.inner {
            Some(PortInner::Scripted(s)) => s.read_count,
            _ => 0,
        }
    }

    fn writes(&self) -> Vec<u8> {
        match &self.inner {
            Some(PortInner::Scripted(s)) => s.writes.clone(),
            _ => Vec::new(),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::CanConfig;

    fn cr() -> Result<Vec<u8>, std::io::ErrorKind> {
        Ok(b"\r".to_vec())
    }

    #[test]
    fn refuses_non_listen_only_config() {
        let mut src = SerialListenOnly::new("/dev/null");
        let cfg = CanConfig {
            bitrate: 500_000,
            listen_only: false,
        };
        assert!(matches!(
            src.open(&cfg),
            Err(AdapterError::TransmitForbidden)
        ));
    }

    #[test]
    fn setup_responses_consumed_before_frame_parse() {
        let mut src = SerialListenOnly::scripted(vec![
            cr(),
            cr(),
            Ok(b"\rt10081122334455667788\rt10880000000000000000\r".to_vec()),
        ]);
        src.open(&CanConfig::observer_500k()).unwrap();
        assert_eq!(src.silent_mode, Some(SilentOpenMode::LawicelListen));
        let first = src.recv().unwrap().unwrap();
        assert_eq!(first.arbitration_id, 0x100);
        assert_eq!(first.direction, "rx");
    }

    #[test]
    fn buffered_frames_returned_without_another_serial_read() {
        let mut src = SerialListenOnly::scripted(vec![
            cr(),
            cr(),
            cr(),
            Ok(b"t100100\rt108100\rt120100\r".to_vec()),
            Err(std::io::ErrorKind::TimedOut),
        ]);
        src.open(&CanConfig::observer_500k()).unwrap();
        let reads_after_open = src.read_count();
        let a = src.recv().unwrap().unwrap();
        let reads_after_first = src.read_count();
        let b = src.recv().unwrap().unwrap();
        let c = src.recv().unwrap().unwrap();
        assert_eq!(a.arbitration_id, 0x100);
        assert_eq!(b.arbitration_id, 0x108);
        assert_eq!(c.arbitration_id, 0x120);
        assert_eq!(src.read_count(), reads_after_first);
        assert!(reads_after_first > reads_after_open);
        let none = src.recv().unwrap();
        assert!(none.is_none());
        assert_eq!(src.read_count(), reads_after_first + 1);
    }

    #[test]
    fn lawicel_open_does_not_write_normal_mode_o() {
        let mut src = SerialListenOnly::scripted(vec![cr(), cr(), cr()]);
        src.open(&CanConfig::observer_500k()).unwrap();
        let w = src.writes();
        assert_eq!(w, b"C\rS6\rL\r");
        assert!(!w.windows(2).any(|x| x == b"O\r"));
    }

    #[test]
    fn listen_only_always_true_and_no_send() {
        let src = SerialListenOnly::new("/dev/null");
        assert!(src.listen_only());
    }
}
