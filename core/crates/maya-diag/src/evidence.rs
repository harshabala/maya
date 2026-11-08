//! Hash-chained evidence log for diagnostic sessions (ADR-015 C8).
//!
//! Every frame sent or received, every decision, and every prediction is appended
//! before its result is used. Each entry's hash covers the previous hash, so any edit
//! or deletion breaks `verify`.

use sha2::{Digest, Sha256};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Kind {
    Tx,
    Rx,
    Decision,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Entry {
    pub seq: u64,
    pub at_ms: u64,
    pub kind: Kind,
    pub can_id: Option<u16>,
    pub bytes: Vec<u8>,
    pub note: String,
    pub prev_hash: [u8; 32],
    pub hash: [u8; 32],
}

fn digest(
    seq: u64,
    at_ms: u64,
    kind: Kind,
    can_id: Option<u16>,
    bytes: &[u8],
    note: &str,
    prev: &[u8; 32],
) -> [u8; 32] {
    let mut h = Sha256::new();
    h.update(prev);
    h.update(seq.to_be_bytes());
    h.update(at_ms.to_be_bytes());
    h.update([kind as u8]);
    match can_id {
        Some(id) => h.update([1, (id >> 8) as u8, id as u8]),
        None => h.update([0]),
    }
    h.update((bytes.len() as u64).to_be_bytes());
    h.update(bytes);
    h.update(note.as_bytes());
    h.finalize().into()
}

#[derive(Debug, Default, Clone)]
pub struct EvidenceLog {
    entries: Vec<Entry>,
}

impl EvidenceLog {
    pub fn new() -> Self {
        Self::default()
    }

    pub fn append(
        &mut self,
        at_ms: u64,
        kind: Kind,
        can_id: Option<u16>,
        bytes: &[u8],
        note: impl Into<String>,
    ) {
        let note = note.into();
        let seq = self.entries.len() as u64;
        let prev_hash = self.entries.last().map(|e| e.hash).unwrap_or([0; 32]);
        let hash = digest(seq, at_ms, kind, can_id, bytes, &note, &prev_hash);
        self.entries.push(Entry {
            seq,
            at_ms,
            kind,
            can_id,
            bytes: bytes.to_vec(),
            note,
            prev_hash,
            hash,
        });
    }

    pub fn entries(&self) -> &[Entry] {
        &self.entries
    }

    /// Recomputes the chain. Returns the first sequence number that does not verify.
    pub fn verify(&self) -> Result<(), u64> {
        let mut prev = [0u8; 32];
        for (i, e) in self.entries.iter().enumerate() {
            let expected = digest(e.seq, e.at_ms, e.kind, e.can_id, &e.bytes, &e.note, &prev);
            if e.seq != i as u64 || e.prev_hash != prev || e.hash != expected {
                return Err(i as u64);
            }
            prev = e.hash;
        }
        Ok(())
    }

    #[cfg(test)]
    pub(crate) fn entries_mut(&mut self) -> &mut Vec<Entry> {
        &mut self.entries
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn any_edit_or_removal_breaks_the_chain() {
        let mut log = EvidenceLog::new();
        log.append(
            1,
            Kind::Tx,
            Some(0x710),
            &[0x03, 0x22, 0xF1, 0x87],
            "request",
        );
        log.append(
            6,
            Kind::Rx,
            Some(0x77A),
            &[0x05, 0x62, 0xF1, 0x87, 0x35],
            "response",
        );
        log.append(6, Kind::Decision, None, &[], "matched prediction");
        assert_eq!(log.verify(), Ok(()));

        let mut edited = log.clone();
        edited.entries_mut()[1].bytes[4] = 0x36;
        assert_eq!(edited.verify(), Err(1));

        let mut removed = log.clone();
        removed.entries_mut().remove(1);
        assert_eq!(removed.verify(), Err(1));

        let mut renoted = log.clone();
        renoted.entries_mut()[2].note = "approved".into();
        assert_eq!(renoted.verify(), Err(2));
    }
}
