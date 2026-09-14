//! Read-only CAN sources. There is no `send` on the public trait.

mod discover;
mod replay;
mod serial;
mod slcan_setup;

pub use discover::{discover_serial_candidates, AdapterCandidate};
pub use replay::ReplaySource;
pub use serial::SerialListenOnly;

use maya_can::LoggedFrame;
use serde::{Deserialize, Serialize};
use thiserror::Error;

#[derive(Debug, Error)]
pub enum AdapterError {
    #[error("{0}")]
    Message(String),
    #[error("listen-only is required; transmit mode is forbidden")]
    TransmitForbidden,
    #[error("source is closed")]
    Closed,
    #[error("silent/listen-only mode was not positively confirmed; bus not opened")]
    SilentUnconfirmed,
    #[error("io: {0}")]
    Io(#[from] std::io::Error),
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum SourceKind {
    Serial,
    Replay,
    Simulator,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct AdapterIdentity {
    pub kind: SourceKind,
    pub path: Option<String>,
    pub label: String,
}

#[derive(Debug, Clone)]
pub struct CanConfig {
    pub bitrate: u32,
    pub listen_only: bool,
}

impl CanConfig {
    pub fn observer_500k() -> Self {
        Self {
            bitrate: 500_000,
            listen_only: true,
        }
    }

    pub fn validate(&self) -> Result<(), AdapterError> {
        if !self.listen_only {
            return Err(AdapterError::TransmitForbidden);
        }
        if self.bitrate != 500_000 {
            // Phase 1 only auto-opens the MQB candidate rate. Detection comes later.
            return Err(AdapterError::Message(format!(
                "Phase 1 listen-only open only supports 500000 bit/s, got {}",
                self.bitrate
            )));
        }
        Ok(())
    }
}

/// Pull-based CAN source. Implementations must not emit CAN data frames.
pub trait CanSource {
    fn identity(&self) -> AdapterIdentity;
    fn open(&mut self, cfg: &CanConfig) -> Result<(), AdapterError>;
    fn close(&mut self) -> Result<(), AdapterError>;
    fn recv(&mut self) -> Result<Option<LoggedFrame>, AdapterError>;
    fn listen_only(&self) -> bool {
        true
    }
}

pub fn open_source(
    kind: SourceKind,
    path: Option<&str>,
    frames: Option<Vec<LoggedFrame>>,
) -> Result<Box<dyn CanSource + Send>, AdapterError> {
    match kind {
        SourceKind::Replay => {
            let frames =
                frames.ok_or_else(|| AdapterError::Message("replay needs frames".into()))?;
            Ok(Box::new(ReplaySource::new(
                path.map(|s| s.to_string()),
                frames,
            )))
        }
        SourceKind::Simulator => {
            let frames =
                frames.ok_or_else(|| AdapterError::Message("simulator needs frames".into()))?;
            Ok(Box::new(ReplaySource::simulator(frames)))
        }
        SourceKind::Serial => {
            let path = path
                .ok_or_else(|| AdapterError::Message("serial source needs a device path".into()))?;
            Ok(Box::new(SerialListenOnly::new(path)))
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn config_rejects_active_mode() {
        let cfg = CanConfig {
            bitrate: 500_000,
            listen_only: false,
        };
        assert!(matches!(
            cfg.validate(),
            Err(AdapterError::TransmitForbidden)
        ));
    }

    #[test]
    fn trait_objects_are_listen_only() {
        let mut src = ReplaySource::new(None, vec![]);
        assert!(src.listen_only());
        src.open(&CanConfig::observer_500k()).unwrap();
        assert!(src.recv().unwrap().is_none());
    }
}
