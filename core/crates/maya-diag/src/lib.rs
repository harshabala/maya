//! Maya diagnostics, Stage 1 of ADR-015: UDS over ISO-TP against a simulated ECU.
//!
//! This crate has no route to hardware. Its only transport is `sim::SimBus`, and
//! `maya-policy/tests/no_transmit_path.rs` proves that nothing else in the workspace
//! depends on it and that it depends on nothing that could reach an adapter.

pub mod catalogue;
pub mod client;
pub mod dryrun;
pub mod evidence;
pub mod isotp;
pub mod lab;
pub mod predict;
pub mod review;
pub mod sim;
pub mod transport;
pub mod uds;
