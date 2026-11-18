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
    /// The bitrate the source was opened at. For a replay this is a default, not a measurement.
    pub bitrate: Option<u32>,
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
        let start = self.frames.len().saturating_sub(limit);
        self.frames[start..]
            .iter()
            .map(|f| FrameView {
                timestamp_ns: f.timestamp_ns,
                arbitration_id: format!("0x{:03X}", f.arbitration_id),
                dlc: f.dlc,
                data_hex: f.data_hex.clone(),
                direction: f.direction.clone(),
            })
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

    let collected = collect_frames(source.as_mut(), matches!(kind, SourceKind::Serial))?;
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

    let now = utc_now_rfc3339();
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
        bitrate: Some(i64::from(cfg.bitrate)),
        started_at: now.clone(),
        ended_at: Some(now),
        raw_log_path: (!hash.is_empty()).then(|| log_path.display().to_string()),
        raw_log_sha256: (!hash.is_empty()).then(|| hash.clone()),
        source_kind: params.source.clone(),
        listen_only: true,
        transmitting: false,
        frame_count: collected.len() as u64,
        notes: Some("Phase 1 listen-only / replay. No CAN transmit.".into()),
    };
    store.insert_session(&session).map_err(|e| e.to_string())?;

    runtime.active = false;
    runtime.source_kind = Some(params.source);
    runtime.bitrate = Some(cfg.bitrate);
    runtime.session_id = Some(session_id);
    runtime.frames = collected;
    runtime.log_path = (!hash.is_empty()).then_some(log_path);
    runtime.log_sha256 = (!hash.is_empty()).then_some(hash);
    runtime.transmitting = false;
    Ok(runtime.status())
}

fn collect_frames(
    source: &mut (dyn CanSource + Send),
    bounded: bool,
) -> Result<Vec<LoggedFrame>, String> {
    let mut collected = Vec::new();
    let mut polls = 0;
    loop {
        if bounded && polls >= 200 {
            break;
        }
        match source.recv() {
            Ok(Some(frame)) => collected.push(frame),
            // Bounded poll so a missing bus cannot hang the RPC thread forever.
            Ok(None) if bounded => std::thread::sleep(std::time::Duration::from_millis(10)),
            Ok(None) => break,
            Err(err) => {
                let _ = source.close();
                return Err(map_err(err));
            }
        }
        if bounded {
            polls += 1;
        }
    }
    Ok(collected)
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
            let name = p.file_name().and_then(|s| s.to_str()).unwrap_or("");
            if name.ends_with(".jsonl") || name.ends_with(".jsonl.zst") {
                out.push(p.display().to_string());
            }
        }
    }
    out.sort();
    out
}

/// UTC timestamp for session rows. Replaces `chrono`, which cargo-deny rejects as
/// unmaintained (RUSTSEC-2026-0543) with no upgrade. Format matches `to_rfc3339` on UTC.
fn utc_now_rfc3339() -> String {
    let dur = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap_or_default();
    format_unix_rfc3339(dur.as_secs(), dur.subsec_nanos())
}

fn format_unix_rfc3339(secs: u64, nanos: u32) -> String {
    let days = (secs / 86_400) as i64;
    let tod = secs % 86_400;
    let hour = tod / 3600;
    let min = (tod % 3600) / 60;
    let sec = tod % 60;
    let (year, month, day) = civil_from_unix_days(days);
    if nanos == 0 {
        format!("{year:04}-{month:02}-{day:02}T{hour:02}:{min:02}:{sec:02}+00:00")
    } else {
        format!("{year:04}-{month:02}-{day:02}T{hour:02}:{min:02}:{sec:02}.{nanos:09}+00:00")
    }
}

/// Howard Hinnant's civil-from-days, days since 1970-01-01.
fn civil_from_unix_days(days: i64) -> (i32, u32, u32) {
    let z = days + 719_468;
    let era = if z >= 0 { z } else { z - 146_096 } / 146_097;
    let doe = (z - era * 146_097) as u64;
    let yoe = (doe - doe / 1_460 + doe / 36_524 - doe / 146_096) / 365;
    let y = yoe as i64 + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let day = (doy - (153 * mp + 2) / 5 + 1) as u32;
    let month = (if mp < 10 { mp + 3 } else { mp - 9 }) as u32;
    let year = (if month <= 2 { y + 1 } else { y }) as i32;
    (year, month, day)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn unix_timestamps_format_as_utc_rfc3339() {
        assert_eq!(format_unix_rfc3339(0, 0), "1970-01-01T00:00:00+00:00");
        assert_eq!(format_unix_rfc3339(86_400, 0), "1970-01-02T00:00:00+00:00");
        assert_eq!(
            format_unix_rfc3339(1_700_000_000, 0),
            "2023-11-14T22:13:20+00:00"
        );
        assert_eq!(
            format_unix_rfc3339(1_763_456_789, 0),
            "2025-11-18T09:06:29+00:00"
        );
        assert_eq!(
            format_unix_rfc3339(1, 1),
            "1970-01-01T00:00:01.000000001+00:00"
        );
    }
}
