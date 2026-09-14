use maya_adapter::{open_source, AdapterError, CanConfig, CanSource, SourceKind};
use maya_can::{read_log, write_log, LoggedFrame};
use maya_rpc::{CaptureStatus, FrameView};
use maya_simulator::synthetic_idle_frames;
use maya_storage::{CaptureSession, Store};
use serde::Deserialize;
use std::path::{Path, PathBuf};
use uuid::Uuid;

#[derive(Debug, Deserialize)]
pub struct CaptureStartParams {
    pub source: String,
    #[serde(default)]
    pub path: Option<String>,
    #[serde(default)]
    pub bitrate: Option<u32>,
    #[serde(default)]
    pub vehicle_id: Option<String>,
}

#[derive(Default)]
pub struct CaptureRuntime {
    pub active: bool,
    pub source_kind: Option<String>,
    pub session_id: Option<String>,
    pub frames: Vec<LoggedFrame>,
    pub transmitting: bool,
    pub log_path: Option<PathBuf>,
    pub log_sha256: Option<String>,
}

impl CaptureRuntime {
    pub fn status(&self) -> CaptureStatus {
        CaptureStatus {
            active: self.active,
            mode: if self.active {
                "observer".into()
            } else {
                "idle".into()
            },
            source_kind: self.source_kind.clone(),
            session_id: self.session_id.clone(),
            frame_count: self.frames.len() as u64,
            transmitting: false,
            listen_only: true,
            log_path: self.log_path.as_ref().map(|p| p.display().to_string()),
            log_sha256: self.log_sha256.clone(),
        }
    }

    pub fn recent_frames(&self, limit: usize) -> Vec<FrameView> {
        self.frames
            .iter()
            .rev()
            .take(limit)
            .map(|f| FrameView {
                timestamp_ns: f.timestamp_ns,
                arbitration_id: format!("0x{:03X}", f.arbitration_id),
                dlc: f.dlc,
                data_hex: f.data_hex.clone(),
                direction: f.direction.clone(),
            })
            .collect::<Vec<_>>()
            .into_iter()
            .rev()
            .collect()
    }
}

pub fn start_capture(
    store: &Store,
    runtime: &mut CaptureRuntime,
    data_dir: &Path,
    params: CaptureStartParams,
) -> Result<CaptureStatus, String> {
    if runtime.active {
        return Err("capture already active".into());
    }
    runtime.transmitting = false;

    let kind = match params.source.as_str() {
        "replay" => SourceKind::Replay,
        "simulator" => SourceKind::Simulator,
        "serial" => SourceKind::Serial,
        other => return Err(format!("unknown source '{other}'")),
    };

    let frames_in = match kind {
        SourceKind::Simulator => Some(synthetic_idle_frames()),
        SourceKind::Replay => {
            let path = params
                .path
                .clone()
                .ok_or_else(|| "replay requires params.path".to_string())?;
            Some(
                read_log(Path::new(&path))
                    .map_err(|e| e.to_string())?
                    .frames,
            )
        }
        SourceKind::Serial => None,
    };

    let mut source: Box<dyn CanSource + Send> =
        open_source(kind.clone(), params.path.as_deref(), frames_in).map_err(map_err)?;
    let cfg = CanConfig {
        bitrate: params.bitrate.unwrap_or(500_000),
        listen_only: true,
    };
    source.open(&cfg).map_err(map_err)?;

    let mut collected = Vec::new();
    match kind {
        SourceKind::Serial => {
            // Bounded poll so a missing bus cannot hang the RPC thread forever.
            for _ in 0..200 {
                match source.recv() {
                    Ok(Some(frame)) => collected.push(frame),
                    Ok(None) => std::thread::sleep(std::time::Duration::from_millis(10)),
                    Err(err) => {
                        let _ = source.close();
                        return Err(map_err(err));
                    }
                }
            }
        }
        _ => loop {
            match source.recv() {
                Ok(Some(frame)) => collected.push(frame),
                Ok(None) => break,
                Err(err) => {
                    let _ = source.close();
                    return Err(map_err(err));
                }
            }
        },
    }
    let _ = source.close();

    if collected.iter().any(|f| f.direction != "rx") {
        return Err("capture produced a non-rx frame; aborting".into());
    }

    let session_id = Uuid::new_v4().to_string();
    let log_dir = data_dir.join("logs");
    std::fs::create_dir_all(&log_dir).map_err(|e| e.to_string())?;
    let log_path = log_dir.join(format!("{session_id}.jsonl.zst"));
    let hash = if collected.is_empty() && matches!(kind, SourceKind::Serial) {
        String::new()
    } else if collected.is_empty() {
        return Err("source produced no frames".into());
    } else {
        write_log(&log_path, &collected).map_err(|e| e.to_string())?
    };

    let now = chrono::Utc::now().to_rfc3339();
    let vehicle_id = params
        .vehicle_id
        .clone()
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| "maya".into());
    let session = CaptureSession {
        id: session_id.clone(),
        vehicle_id,
        adapter_identity: Some(source.identity().label),
        firmware_identity: None,
        device_path: params.path.clone(),
        bitrate: Some(500_000),
        started_at: now.clone(),
        ended_at: Some(now),
        raw_log_path: if hash.is_empty() {
            None
        } else {
            Some(log_path.display().to_string())
        },
        raw_log_sha256: if hash.is_empty() {
            None
        } else {
            Some(hash.clone())
        },
        source_kind: params.source.clone(),
        listen_only: true,
        transmitting: false,
        frame_count: collected.len() as u64,
        notes: Some("Phase 1 listen-only / replay. No CAN transmit.".into()),
    };
    store.insert_session(&session).map_err(|e| e.to_string())?;

    runtime.active = false;
    runtime.source_kind = Some(params.source);
    runtime.session_id = Some(session_id);
    runtime.frames = collected;
    runtime.log_path = if hash.is_empty() {
        None
    } else {
        Some(log_path)
    };
    runtime.log_sha256 = if hash.is_empty() { None } else { Some(hash) };
    runtime.transmitting = false;
    Ok(runtime.status())
}

fn map_err(err: AdapterError) -> String {
    err.to_string()
}

pub fn list_fixtures(root: &Path) -> Vec<String> {
    let dir = root.join("fixtures").join("simulated");
    let mut out = Vec::new();
    if let Ok(entries) = std::fs::read_dir(dir) {
        for e in entries.flatten() {
            let p = e.path();
            if p.extension().and_then(|s| s.to_str()) == Some("jsonl")
                || p.file_name()
                    .and_then(|s| s.to_str())
                    .is_some_and(|n| n.ends_with(".jsonl.zst"))
            {
                out.push(p.display().to_string());
            }
        }
    }
    out.sort();
    out
}
