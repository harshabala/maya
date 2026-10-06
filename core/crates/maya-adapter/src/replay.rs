use crate::{AdapterError, AdapterIdentity, CanConfig, CanSource, SourceKind};
use maya_can::LoggedFrame;

/// Offline source that yields previously recorded or simulated RX frames.
pub struct ReplaySource {
    identity: AdapterIdentity,
    frames: Vec<LoggedFrame>,
    index: usize,
    open: bool,
}

impl ReplaySource {
    pub fn new(path: Option<String>, frames: Vec<LoggedFrame>) -> Self {
        for f in &frames {
            assert_eq!(f.direction, "rx", "replay frames must be rx");
        }
        Self {
            identity: AdapterIdentity {
                kind: SourceKind::Replay,
                label: path.as_deref().unwrap_or("replay").to_string(),
                path,
            },
            frames,
            index: 0,
            open: false,
        }
    }

    pub fn simulator(frames: Vec<LoggedFrame>) -> Self {
        let mut src = Self::new(Some("simulator://mqb-idle".into()), frames);
        src.identity.kind = SourceKind::Simulator;
        src.identity.label = "simulator".into();
        src
    }
}

impl CanSource for ReplaySource {
    fn identity(&self) -> AdapterIdentity {
        self.identity.clone()
    }

    fn open(&mut self, cfg: &CanConfig) -> Result<(), AdapterError> {
        cfg.validate()?;
        self.index = 0;
        self.open = true;
        Ok(())
    }

    fn close(&mut self) -> Result<(), AdapterError> {
        self.open = false;
        Ok(())
    }

    fn recv(&mut self) -> Result<Option<LoggedFrame>, AdapterError> {
        if !self.open {
            return Err(AdapterError::Closed);
        }
        let frame = match self.frames.get(self.index) {
            Some(frame) => frame.clone(),
            None => return Ok(None),
        };
        self.index += 1;
        Ok(Some(frame))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use maya_can::{CanFrame, LoggedFrame};

    #[test]
    fn replays_in_order() {
        let f = LoggedFrame::from_rx(
            1,
            "obd_can",
            &CanFrame {
                arbitration_id: 0x10,
                extended: false,
                remote: false,
                dlc: 1,
                data: vec![0x01],
            },
        );
        let mut src = ReplaySource::new(None, vec![f.clone()]);
        src.open(&CanConfig::observer_500k()).unwrap();
        assert_eq!(src.recv().unwrap().unwrap().arbitration_id, 0x10);
        assert!(src.recv().unwrap().is_none());
    }
}
