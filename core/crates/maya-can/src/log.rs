use crate::CanFrame;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::fs;
use std::io::Read;
use std::path::Path;
use thiserror::Error;

pub const LOG_SCHEMA_VERSION: u32 = 1;

#[derive(Debug, Error)]
pub enum LogError {
    #[error("io: {0}")]
    Io(#[from] std::io::Error),
    #[error("json: {0}")]
    Json(#[from] serde_json::Error),
    #[error("log contains a non-rx direction (tx is forbidden in Phase 1)")]
    TransmitInLog,
    #[error("unsupported log schema {0}")]
    Schema(u32),
    #[error("empty log")]
    Empty,
}

/// Append-only capture record. `direction` must be `rx` in this product version.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct LoggedFrame {
    pub timestamp_ns: u64,
    pub direction: String,
    pub channel: String,
    pub arbitration_id: u32,
    pub extended: bool,
    pub dlc: u8,
    pub data_hex: String,
    #[serde(default)]
    pub remote: bool,
}

impl LoggedFrame {
    pub fn from_rx(timestamp_ns: u64, channel: &str, frame: &CanFrame) -> Self {
        Self {
            timestamp_ns,
            direction: "rx".into(),
            channel: channel.into(),
            arbitration_id: frame.arbitration_id,
            extended: frame.extended,
            dlc: frame.dlc,
            data_hex: frame.data_hex(),
            remote: frame.remote,
        }
    }

    pub fn to_frame(&self) -> Result<CanFrame, LogError> {
        if self.direction != "rx" {
            return Err(LogError::TransmitInLog);
        }
        let mut data = Vec::new();
        let hex = self.data_hex.as_bytes();
        for chunk in hex.chunks(2) {
            if chunk.len() < 2 {
                break;
            }
            let s = std::str::from_utf8(chunk).unwrap_or("00");
            data.push(u8::from_str_radix(s, 16).unwrap_or(0));
        }
        Ok(CanFrame {
            arbitration_id: self.arbitration_id,
            extended: self.extended,
            remote: self.remote,
            dlc: self.dlc,
            data,
        })
    }
}

#[derive(Debug, Clone)]
pub struct RawLog {
    pub schema_version: u32,
    pub frames: Vec<LoggedFrame>,
}

pub fn write_log(path: &Path, frames: &[LoggedFrame]) -> Result<String, LogError> {
    if frames.is_empty() {
        return Err(LogError::Empty);
    }
    for f in frames {
        if f.direction != "rx" {
            return Err(LogError::TransmitInLog);
        }
    }
    let mut body = String::new();
    body.push_str(&format!(
        "{}\n",
        serde_json::to_string(&serde_json::json!({
            "schema_version": LOG_SCHEMA_VERSION,
            "kind": "maya.raw_can",
            "write_capable": false
        }))?
    ));
    for f in frames {
        body.push_str(&serde_json::to_string(f)?);
        body.push('\n');
    }
    if path.extension().and_then(|s| s.to_str()) == Some("zst") {
        let compressed = zstd::encode_all(body.as_bytes(), 3)?;
        fs::write(path, compressed)?;
    } else {
        fs::write(path, body.as_bytes())?;
    }
    sha256_hex(path)
}

pub fn read_log(path: &Path) -> Result<RawLog, LogError> {
    let bytes = fs::read(path)?;
    let text = if path.extension().and_then(|s| s.to_str()) == Some("zst") {
        let decoded = zstd::decode_all(bytes.as_slice())?;
        String::from_utf8(decoded).map_err(|e| LogError::Io(std::io::Error::other(e)))?
    } else {
        String::from_utf8(bytes).map_err(|e| LogError::Io(std::io::Error::other(e)))?
    };
    let mut frames = Vec::new();
    let mut schema = LOG_SCHEMA_VERSION;
    for (i, line) in text.lines().enumerate() {
        if line.trim().is_empty() {
            continue;
        }
        if i == 0 && line.contains("schema_version") && line.contains("maya.raw_can") {
            let header: serde_json::Value = serde_json::from_str(line)?;
            if let Some(v) = header.get("schema_version").and_then(|v| v.as_u64()) {
                schema = v as u32;
            }
            if schema != LOG_SCHEMA_VERSION {
                return Err(LogError::Schema(schema));
            }
            continue;
        }
        let frame: LoggedFrame = serde_json::from_str(line)?;
        if frame.direction != "rx" {
            return Err(LogError::TransmitInLog);
        }
        frames.push(frame);
    }
    Ok(RawLog {
        schema_version: schema,
        frames,
    })
}

pub fn sha256_hex(path: &Path) -> Result<String, LogError> {
    let mut file = fs::File::open(path)?;
    let mut hasher = Sha256::new();
    let mut buf = [0u8; 8192];
    loop {
        let n = file.read(&mut buf)?;
        if n == 0 {
            break;
        }
        hasher.update(&buf[..n]);
    }
    Ok(format!("{:x}", hasher.finalize()))
}

pub fn verify_hash(path: &Path, expected: &str) -> Result<bool, LogError> {
    Ok(sha256_hex(path)? == expected)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::CanFrame;
    use std::time::{SystemTime, UNIX_EPOCH};

    fn tmp(name: &str) -> std::path::PathBuf {
        let nanos = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        std::env::temp_dir().join(format!("maya-log-{name}-{nanos}"))
    }

    fn sample() -> LoggedFrame {
        LoggedFrame::from_rx(
            1,
            "obd_can",
            &CanFrame {
                arbitration_id: 0x100,
                extended: false,
                remote: false,
                dlc: 2,
                data: vec![0xAA, 0xBB],
            },
        )
    }

    #[test]
    fn jsonl_round_trip() {
        let path = tmp("round.jsonl");
        let frames = vec![sample()];
        let hash = write_log(&path, &frames).unwrap();
        let loaded = read_log(&path).unwrap();
        assert_eq!(loaded.frames, frames);
        assert_eq!(sha256_hex(&path).unwrap(), hash);
        let _ = fs::remove_file(&path);
    }

    #[test]
    fn zst_round_trip() {
        let path = tmp("round.jsonl.zst");
        let frames = vec![sample()];
        write_log(&path, &frames).unwrap();
        let loaded = read_log(&path).unwrap();
        assert_eq!(loaded.frames[0].arbitration_id, 0x100);
        let _ = fs::remove_file(&path);
    }

    #[test]
    fn rejects_tx_direction() {
        let path = tmp("tx.jsonl");
        let mut f = sample();
        f.direction = "tx".into();
        assert!(write_log(&path, &[f]).is_err());
        let _ = fs::remove_file(&path);
    }
}
