//! ISO 15765-2 (ISO-TP) framing for classic 8-byte CAN frames.
//!
//! Pure functions and a small state machine. Nothing here touches a bus.

use thiserror::Error;

/// Padding byte for unused frame bytes.
pub const PAD: u8 = 0xAA;
/// Largest payload a classic first frame can announce (12-bit length).
pub const MAX_PAYLOAD: usize = 4095;

pub type Frame = [u8; 8];

#[derive(Debug, Clone, PartialEq, Eq, Error)]
pub enum IsoTpError {
    #[error("payload is empty")]
    Empty,
    #[error("payload of {0} bytes exceeds the ISO-TP limit of 4095")]
    TooLong(usize),
    #[error("unknown protocol control information 0x{0:X}")]
    UnknownPci(u8),
    #[error("single frame announces {0} bytes, which does not fit")]
    BadSingleLength(u8),
    #[error("first frame announces {0} bytes; a single frame should have been used")]
    FirstFrameTooShort(usize),
    #[error("consecutive frame with no transfer in progress")]
    UnexpectedConsecutive,
    #[error("consecutive frame sequence {got}, expected {expected}")]
    WrongSequence { expected: u8, got: u8 },
    #[error("a new transfer started before the previous one finished")]
    InterruptedTransfer,
    #[error("flow control frame arrived as data")]
    UnexpectedFlowControl,
}

/// Splits a payload into frames: one single frame (≤ 7 bytes), or a first frame
/// followed by consecutive frames numbered 1…15, 0, 1… as the standard requires.
pub fn segment(payload: &[u8]) -> Result<Vec<Frame>, IsoTpError> {
    if payload.is_empty() {
        return Err(IsoTpError::Empty);
    }
    if payload.len() > MAX_PAYLOAD {
        return Err(IsoTpError::TooLong(payload.len()));
    }
    if payload.len() <= 7 {
        let mut f = [PAD; 8];
        f[0] = payload.len() as u8;
        f[1..=payload.len()].copy_from_slice(payload);
        return Ok(vec![f]);
    }
    let len = payload.len();
    let mut frames = Vec::new();
    let mut first = [PAD; 8];
    first[0] = 0x10 | ((len >> 8) as u8 & 0x0F);
    first[1] = (len & 0xFF) as u8;
    first[2..8].copy_from_slice(&payload[..6]);
    frames.push(first);
    let mut seq: u8 = 1;
    for chunk in payload[6..].chunks(7) {
        let mut f = [PAD; 8];
        f[0] = 0x20 | seq;
        f[1..=chunk.len()].copy_from_slice(chunk);
        frames.push(f);
        seq = (seq + 1) & 0x0F;
    }
    Ok(frames)
}

/// Flow control "continue to send", no block limit, no separation time.
pub fn flow_control_clear_to_send() -> Frame {
    let mut f = [PAD; 8];
    f[0] = 0x30;
    f[1] = 0x00;
    f[2] = 0x00;
    f
}

/// True for a flow-control frame (PCI type 3).
pub fn is_flow_control(frame: &Frame) -> bool {
    frame[0] >> 4 == 0x3
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Feed {
    /// A complete payload.
    Complete(Vec<u8>),
    /// A first frame arrived: the receiver must answer with flow control.
    NeedFlowControl,
    /// More consecutive frames are expected.
    Pending,
}

/// Reassembles one payload at a time. Any protocol violation resets it and is
/// reported, so a corrupt transfer can never be glued onto the next one.
#[derive(Debug, Default)]
pub struct Reassembler {
    buffer: Vec<u8>,
    expected_len: usize,
    next_seq: u8,
    active: bool,
}

impl Reassembler {
    pub fn new() -> Self {
        Self::default()
    }

    pub fn reset(&mut self) {
        *self = Self::default();
    }

    pub fn is_active(&self) -> bool {
        self.active
    }

    pub fn feed(&mut self, frame: &Frame) -> Result<Feed, IsoTpError> {
        let pci = frame[0] >> 4;
        let result = match pci {
            0x0 => {
                if self.active {
                    Err(IsoTpError::InterruptedTransfer)
                } else {
                    let len = frame[0] & 0x0F;
                    if len == 0 || len > 7 {
                        Err(IsoTpError::BadSingleLength(len))
                    } else {
                        Ok(Feed::Complete(frame[1..=len as usize].to_vec()))
                    }
                }
            }
            0x1 => {
                if self.active {
                    Err(IsoTpError::InterruptedTransfer)
                } else {
                    let len = (((frame[0] & 0x0F) as usize) << 8) | frame[1] as usize;
                    if len <= 7 {
                        Err(IsoTpError::FirstFrameTooShort(len))
                    } else {
                        self.buffer = frame[2..8].to_vec();
                        self.expected_len = len;
                        self.next_seq = 1;
                        self.active = true;
                        Ok(Feed::NeedFlowControl)
                    }
                }
            }
            0x2 => {
                if !self.active {
                    Err(IsoTpError::UnexpectedConsecutive)
                } else {
                    let seq = frame[0] & 0x0F;
                    if seq != self.next_seq {
                        Err(IsoTpError::WrongSequence {
                            expected: self.next_seq,
                            got: seq,
                        })
                    } else {
                        let remaining = self.expected_len - self.buffer.len();
                        let take = remaining.min(7);
                        self.buffer.extend_from_slice(&frame[1..=take]);
                        self.next_seq = (self.next_seq + 1) & 0x0F;
                        if self.buffer.len() == self.expected_len {
                            let done = std::mem::take(&mut self.buffer);
                            self.reset();
                            Ok(Feed::Complete(done))
                        } else {
                            Ok(Feed::Pending)
                        }
                    }
                }
            }
            0x3 => Err(IsoTpError::UnexpectedFlowControl),
            other => Err(IsoTpError::UnknownPci(other)),
        };
        if result.is_err() {
            self.reset();
        }
        result
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn roundtrip(payload: &[u8]) -> Vec<u8> {
        let frames = segment(payload).unwrap();
        let mut r = Reassembler::new();
        for f in &frames {
            if let Feed::Complete(p) = r.feed(f).unwrap() {
                return p;
            }
        }
        panic!("never completed");
    }

    #[test]
    fn single_and_multi_frame_roundtrip() {
        for len in [1, 7, 8, 13, 14, 20, 111, 112, 4095] {
            let payload: Vec<u8> = (0..len).map(|i| (i * 7 % 251) as u8).collect();
            assert_eq!(roundtrip(&payload), payload, "len {len}");
        }
    }

    #[test]
    fn sequence_wraps_after_fifteen() {
        let payload = vec![0x42; 6 + 7 * 17];
        let frames = segment(&payload).unwrap();
        assert_eq!(frames[15][0], 0x2F);
        assert_eq!(frames[16][0], 0x20);
        assert_eq!(frames[17][0], 0x21);
    }

    #[test]
    fn rejects_empty_and_oversized() {
        assert_eq!(segment(&[]), Err(IsoTpError::Empty));
        assert_eq!(segment(&vec![0; 4096]), Err(IsoTpError::TooLong(4096)));
    }

    #[test]
    fn out_of_order_consecutive_resets_the_transfer() {
        let frames = segment(&[1u8; 20]).unwrap();
        let mut r = Reassembler::new();
        assert_eq!(r.feed(&frames[0]), Ok(Feed::NeedFlowControl));
        assert_eq!(
            r.feed(&frames[2]),
            Err(IsoTpError::WrongSequence {
                expected: 1,
                got: 2
            })
        );
        assert!(!r.is_active());
        assert_eq!(r.feed(&frames[1]), Err(IsoTpError::UnexpectedConsecutive));
    }

    #[test]
    fn a_new_first_frame_mid_transfer_is_an_error_not_a_merge() {
        let frames = segment(&[1u8; 20]).unwrap();
        let mut r = Reassembler::new();
        r.feed(&frames[0]).unwrap();
        assert_eq!(r.feed(&frames[0]), Err(IsoTpError::InterruptedTransfer));
    }

    #[test]
    fn flow_control_is_never_data() {
        let mut r = Reassembler::new();
        assert_eq!(
            r.feed(&flow_control_clear_to_send()),
            Err(IsoTpError::UnexpectedFlowControl)
        );
        assert!(is_flow_control(&flow_control_clear_to_send()));
    }

    #[test]
    fn bad_single_frame_lengths_are_rejected() {
        let mut r = Reassembler::new();
        assert_eq!(
            r.feed(&[0x00, 0, 0, 0, 0, 0, 0, 0]),
            Err(IsoTpError::BadSingleLength(0))
        );
        assert_eq!(
            r.feed(&[0x08, 0, 0, 0, 0, 0, 0, 0]),
            Err(IsoTpError::BadSingleLength(8))
        );
        assert_eq!(
            r.feed(&[0x10, 0x05, 0, 0, 0, 0, 0, 0]),
            Err(IsoTpError::FirstFrameTooShort(5))
        );
    }
}
