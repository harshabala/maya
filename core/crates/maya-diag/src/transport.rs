//! The transport seam. In Stage 1 exactly one implementation exists: `sim::SimBus`.
//! `maya-policy/tests/no_transmit_path.rs` fails if a second one appears, or if this
//! crate gains any dependency that could reach hardware.

use thiserror::Error;

use crate::isotp::Frame;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct RxFrame {
    pub can_id: u16,
    pub data: Frame,
    pub at_ms: u64,
}

#[derive(Debug, Clone, PartialEq, Eq, Error)]
pub enum TransportError {
    #[error("transport is closed")]
    Closed,
}

pub trait DiagTransport {
    /// True for the simulator. Real transports are refused below Stage 3 (ADR-015).
    fn is_simulated(&self) -> bool;
    fn now_ms(&self) -> u64;
    fn send(&mut self, can_id: u16, frame: Frame) -> Result<(), TransportError>;
    /// The next frame that arrives no later than `deadline_ms`, or None at the deadline.
    fn receive_until(&mut self, deadline_ms: u64) -> Option<RxFrame>;
}
