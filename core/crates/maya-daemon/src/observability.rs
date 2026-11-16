//! `observability.get_map`: what Maya can see right now, signal by signal.
//!
//! The map is computed from two things only: the signals the loaded knowledge packs define
//! (plus names the owner needs that no pack defines) and the frames the capture holds. A
//! value appears only when a pack-supplied decode spec was applied to a frame that is
//! named in the entry as evidence. `verify_honesty` re-derives every value from the frames
//! and refuses a map that shows anything it did not read. Nothing here sends anything.

use maya_can::LoggedFrame;
use maya_diag::lab::{Stage, CURRENT_STAGE};
use maya_knowledge::{
    DecodeSpec, LoadedPack, PackDefinition, Retrieval, SensorType, SignalSource, WANTED_SIGNALS,
};
use serde::Serialize;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
#[serde(rename_all = "snake_case")]
pub enum SignalState {
    /// Decoded from a live listen-only capture.
    DecodedLive,
    /// Decoded from a recording, fixture or simulator run: not a live reading.
    DecodedFromRecording,
    /// Defined by a pack as a request/response signal. Nothing reads it before Stage 3.
    NeedsReadRequest,
    /// A broadcast signal a pack defines, with no matching frame in the capture held.
    DefinedNotSeen,
    /// Needed, but no loaded pack defines it. Maya does not guess.
    NotInPack,
}

impl SignalState {
    pub fn label(self) -> &'static str {
        match self {
            SignalState::DecodedLive => "decoded live",
            SignalState::DecodedFromRecording => "decoded from recording",
            SignalState::NeedsReadRequest => "needs a read request (Stage 3)",
            SignalState::DefinedNotSeen => "defined, not seen in this capture",
            SignalState::NotInPack => "not in pack",
        }
    }

    fn is_decoded(self) -> bool {
        matches!(
            self,
            SignalState::DecodedLive | SignalState::DecodedFromRecording
        )
    }
}

#[derive(Debug, Clone, Serialize)]
pub struct StageInfo {
    pub number: u8,
    pub key: &'static str,
    pub name: &'static str,
    pub summary: &'static str,
}

#[derive(Debug, Clone, Serialize)]
pub struct CaptureInfo {
    pub source_kind: Option<String>,
    pub frame_count: u64,
    pub first_ns: Option<u64>,
    pub last_ns: Option<u64>,
}

#[derive(Debug, Clone, Serialize)]
pub struct DefinedBy {
    pub pack_id: String,
    pub pack_version: String,
    pub identifier: String,
    pub verification: Option<String>,
}

/// The frame a value was read from.
#[derive(Debug, Clone, Serialize)]
pub struct Evidence {
    pub frame_index: usize,
    pub timestamp_ns: u64,
    pub can_id: String,
    pub data_hex: String,
}

#[derive(Debug, Clone, Serialize)]
pub struct SignalEntry {
    pub id: String,
    pub key: String,
    pub name: String,
    pub state: SignalState,
    pub state_label: &'static str,
    pub reason: String,
    pub defined_by: Option<DefinedBy>,
    pub source: Option<SignalSource>,
    pub retrieval: Option<Retrieval>,
    /// Only when the defining pack states it.
    pub sensor_type: Option<SensorType>,
    pub unit: Option<String>,
    pub update_rate_hz: Option<f64>,
    pub last_seen_ns: Option<u64>,
    pub sample_count: u64,
    /// The most recent decoded value. Present only with `evidence`.
    pub value: Option<f64>,
    pub evidence: Option<Evidence>,
}

#[derive(Debug, Clone, Serialize)]
pub struct ObservabilityMap {
    pub stage: StageInfo,
    /// Non-rx frames in the capture held. The log refuses any, so this is zero until Stage 3
    /// adds a counted path; it is measured, not asserted.
    pub frames_sent: u64,
    pub capture: CaptureInfo,
    pub signals: Vec<SignalEntry>,
    /// Packs that failed to load (integrity or definition errors). Their signals are absent.
    pub pack_issues: Vec<String>,
}

fn stage_info() -> StageInfo {
    match CURRENT_STAGE {
        Stage::Observer => StageInfo {
            number: 0,
            key: "observer",
            name: "Observer",
            summary: "Passive capture only.",
        },
        Stage::Simulated => StageInfo {
            number: 1,
            key: "simulated",
            name: "Simulated",
            summary: "Diagnostics run against a simulator. Nothing reaches the car.",
        },
        Stage::DryRun => StageInfo {
            number: 2,
            key: "dry_run",
            name: "Dry run",
            summary: "Frames are shown, never sent.",
        },
        Stage::ReadOnly => StageInfo {
            number: 3,
            key: "read_only",
            name: "Read-only",
            summary: "Catalogue reads may be sent.",
        },
        Stage::Service => StageInfo {
            number: 4,
            key: "service",
            name: "Service",
            summary: "Service operations may be sent.",
        },
        Stage::Coding => StageInfo {
            number: 5,
            key: "coding",
            name: "Coding",
            summary: "Convenience coding may be sent.",
        },
    }
}

fn parse_hex(hex: &str) -> Option<Vec<u8>> {
    if hex.len() & 1 == 1 || !hex.is_ascii() {
        return None;
    }
    (0..hex.len())
        .step_by(2)
        .map(|i| u8::from_str_radix(&hex[i..i + 2], 16).ok())
        .collect()
}

fn frame_matches(f: &LoggedFrame, can_id: u32, extended: bool) -> bool {
    f.direction == "rx" && !f.remote && f.arbitration_id == can_id && f.extended == extended
}

fn decode_frame(f: &LoggedFrame, spec: &DecodeSpec) -> Option<f64> {
    spec.apply(&parse_hex(&f.data_hex)?)
}

fn base_entry(
    id: String,
    key: &str,
    name: &str,
    state: SignalState,
    reason: String,
) -> SignalEntry {
    SignalEntry {
        id,
        key: key.into(),
        name: name.into(),
        state,
        state_label: state.label(),
        reason,
        defined_by: None,
        source: None,
        retrieval: None,
        sensor_type: None,
        unit: None,
        update_rate_hz: None,
        last_seen_ns: None,
        sample_count: 0,
        value: None,
        evidence: None,
    }
}

fn entry_for_definition(
    pack: &LoadedPack,
    def: &PackDefinition,
    source_kind: Option<&str>,
    frames: &[LoggedFrame],
) -> SignalEntry {
    let key = def.signal.clone().unwrap_or_default();
    let mut e = base_entry(
        format!("{}:{}", pack.manifest.pack_id, def.identifier),
        &key,
        &def.name,
        SignalState::NeedsReadRequest,
        String::new(),
    );
    e.defined_by = Some(DefinedBy {
        pack_id: pack.manifest.pack_id.clone(),
        pack_version: pack.manifest.version.clone(),
        identifier: def.identifier.clone(),
        verification: def.verification.clone(),
    });
    e.source = def.source.clone();
    e.retrieval = def.retrieval;
    e.sensor_type = def.sensor_type;
    e.unit = def.unit.clone();

    let (Some(Retrieval::Broadcast), Some(SignalSource::CanFrame { can_id, extended }), Some(spec)) =
        (def.retrieval, &def.source, &def.decode)
    else {
        e.reason = "The pack defines this as a request and response value. Maya sends no \
                    requests before Stage 3, so nothing has been read."
            .into();
        return e;
    };

    let mut first_ns = None;
    for (index, f) in frames.iter().enumerate() {
        if !frame_matches(f, *can_id, *extended) {
            continue;
        }
        let Some(v) = decode_frame(f, spec) else {
            continue;
        };
        first_ns.get_or_insert(f.timestamp_ns);
        e.sample_count += 1;
        e.last_seen_ns = Some(f.timestamp_ns);
        e.value = Some(v);
        e.evidence = Some(Evidence {
            frame_index: index,
            timestamp_ns: f.timestamp_ns,
            can_id: format!("0x{:03X}", f.arbitration_id),
            data_hex: f.data_hex.clone(),
        });
    }
    if e.sample_count == 0 {
        e.state = SignalState::DefinedNotSeen;
        e.reason = "The pack defines this broadcast signal, but no matching frame is in the \
                    capture held."
            .into();
        return e;
    }
    if let (Some(first), Some(last)) = (first_ns, e.last_seen_ns) {
        if e.sample_count >= 2 && last > first {
            e.update_rate_hz = Some((e.sample_count - 1) as f64 / ((last - first) as f64 / 1e9));
        }
    }
    if source_kind == Some("serial") {
        e.state = SignalState::DecodedLive;
        e.reason = "Decoded from a listen-only capture.".into();
    } else {
        e.state = SignalState::DecodedFromRecording;
        e.reason = "Decoded from a recording or simulator run, not read live from the car.".into();
    }
    e
}

/// Build the map. Pure: same packs and frames, same map.
pub fn build_map(
    packs: &[LoadedPack],
    source_kind: Option<&str>,
    frames: &[LoggedFrame],
) -> ObservabilityMap {
    let mut sorted: Vec<&LoadedPack> = packs.iter().collect();
    sorted.sort_by(|a, b| a.manifest.pack_id.cmp(&b.manifest.pack_id));

    let mut signals = Vec::new();
    let mut covered: Vec<String> = Vec::new();
    for pack in sorted {
        for def in pack.definitions.iter().filter(|d| d.is_signal()) {
            if let Some(k) = &def.signal {
                covered.push(k.clone());
            }
            signals.push(entry_for_definition(pack, def, source_kind, frames));
        }
    }
    for w in WANTED_SIGNALS {
        if covered.iter().any(|k| k == w.key) {
            continue;
        }
        signals.push(base_entry(
            format!("wanted:{}", w.key),
            w.key,
            w.name,
            SignalState::NotInPack,
            format!(
                "No loaded pack defines this signal ({}). Maya does not guess where it is.",
                w.why
            ),
        ));
    }
    ObservabilityMap {
        stage: stage_info(),
        frames_sent: frames.iter().filter(|f| f.direction != "rx").count() as u64,
        capture: CaptureInfo {
            source_kind: source_kind.map(str::to_string),
            frame_count: frames.len() as u64,
            first_ns: frames.iter().map(|f| f.timestamp_ns).min(),
            last_ns: frames.iter().map(|f| f.timestamp_ns).max(),
        },
        signals,
        pack_issues: Vec::new(),
    }
}

/// Every way the map claims more than the frames and packs support. Empty means honest.
/// A decoded value must be re-derivable from the frame its evidence names, using the
/// defining pack's decode spec.
pub fn verify_honesty(
    map: &ObservabilityMap,
    packs: &[LoadedPack],
    frames: &[LoggedFrame],
) -> Vec<String> {
    let mut problems = Vec::new();
    for s in &map.signals {
        let id = &s.id;
        if !s.state.is_decoded() {
            if s.value.is_some()
                || s.evidence.is_some()
                || s.last_seen_ns.is_some()
                || s.update_rate_hz.is_some()
                || s.sample_count != 0
            {
                problems.push(format!(
                    "{id}: state '{}' shows a reading it did not make",
                    s.state_label
                ));
            }
            if s.state == SignalState::NotInPack && (s.defined_by.is_some() || s.source.is_some()) {
                problems.push(format!(
                    "{id}: 'not in pack' cites a pack entry or a source"
                ));
            }
            continue;
        }
        let (Some(value), Some(ev), Some(by)) = (s.value, &s.evidence, &s.defined_by) else {
            problems.push(format!(
                "{id}: decoded without a value, evidence and defining entry"
            ));
            continue;
        };
        let def = packs
            .iter()
            .filter(|p| p.manifest.pack_id == by.pack_id)
            .flat_map(|p| p.definitions.iter())
            .find(|d| d.identifier == by.identifier);
        let (Some(def), Some(frame)) = (def, frames.get(ev.frame_index)) else {
            problems.push(format!(
                "{id}: evidence points at a missing pack entry or frame"
            ));
            continue;
        };
        let (Some(SignalSource::CanFrame { can_id, extended }), Some(spec)) =
            (&def.source, &def.decode)
        else {
            problems.push(format!("{id}: the defining entry has no decoder"));
            continue;
        };
        if !frame_matches(frame, *can_id, *extended) {
            problems.push(format!(
                "{id}: evidence frame is not the signal's source frame"
            ));
        } else if decode_frame(frame, spec) != Some(value) {
            problems.push(format!("{id}: value does not match the evidence frame"));
        }
        if frame.timestamp_ns != ev.timestamp_ns || s.last_seen_ns != Some(ev.timestamp_ns) {
            problems.push(format!("{id}: last seen does not match the evidence frame"));
        }
        if s.state == SignalState::DecodedLive
            && map.capture.source_kind.as_deref() != Some("serial")
        {
            problems.push(format!("{id}: 'decoded live' without a live capture"));
        }
    }
    if map.frames_sent != frames.iter().filter(|f| f.direction != "rx").count() as u64 {
        problems.push("frames_sent does not match the capture".into());
    }
    problems
}

#[cfg(test)]
mod tests {
    use super::*;
    use maya_knowledge::{load_all, PackKind, PackManifest, PackProvenance};
    use std::path::PathBuf;

    fn repo_root() -> PathBuf {
        PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("../../..")
            .canonicalize()
            .unwrap()
    }

    fn bundled() -> Vec<LoadedPack> {
        let (packs, errors) = load_all(&repo_root());
        assert!(errors.is_empty(), "{errors:?}");
        packs
    }

    fn frames_of(name: &str) -> Vec<LoggedFrame> {
        maya_can::read_log(&repo_root().join("fixtures/simulated").join(name))
            .unwrap()
            .frames
    }

    /// A pack for tests only. The CAN ID is one that appears in the synthetic traffic fixture
    /// and means nothing about any real car; the pack never ships.
    fn synthetic_pack() -> LoadedPack {
        let defs: Vec<PackDefinition> = serde_json::from_str(
            r#"[{"identifier":"SYN_1","name":"Synthetic counter","kind":"measurement",
                 "description":"test only","signal":"synthetic_counter","retrieval":"broadcast",
                 "source":{"kind":"can_frame","can_id":134},
                 "decode":{"start_byte":0,"length_bytes":1,"factor":2.0,"offset":1.0},
                 "unit":"count","sensor_type":"inferred","verification":"unverified"},
                {"identifier":"SYN_2","name":"Synthetic absent","kind":"measurement",
                 "description":"test only","signal":"synthetic_absent","retrieval":"broadcast",
                 "source":{"kind":"can_frame","can_id":2047},
                 "decode":{"start_byte":0,"length_bytes":1,"factor":1.0,"offset":0.0},
                 "verification":"unverified"}]"#,
        )
        .unwrap();
        for d in &defs {
            d.check_signal().unwrap();
        }
        LoadedPack {
            manifest: PackManifest {
                schema_version: 1,
                pack_id: "synthetic-test".into(),
                kind: PackKind::VagMqb,
                version: "0.0.0".into(),
                title: "test".into(),
                definitions_file: "definitions.json".into(),
                content_sha256: String::new(),
                provenance: PackProvenance {
                    source: "test".into(),
                    license: "none".into(),
                    retrieved_at: "2026-11-16".into(),
                },
            },
            definitions: defs,
            path: PathBuf::new(),
        }
    }

    fn state_of<'a>(m: &'a ObservabilityMap, id: &str) -> &'a SignalEntry {
        m.signals.iter().find(|s| s.id == id).unwrap()
    }

    #[test]
    fn every_pack_signal_is_listed_on_every_bundled_fixture() {
        let packs = bundled();
        let expected: Vec<String> = packs
            .iter()
            .flat_map(|p| {
                p.definitions
                    .iter()
                    .filter(|d| d.is_signal())
                    .map(|d| format!("{}:{}", p.manifest.pack_id, d.identifier))
                    .collect::<Vec<_>>()
            })
            .collect();
        assert_eq!(expected.len(), 3);
        for name in [
            "mqb-idle.jsonl",
            "generic-obd-idle.jsonl",
            "mqb-traffic.jsonl",
            "mqb-with-tester.jsonl",
        ] {
            let frames = frames_of(name);
            let map = build_map(&packs, Some("replay"), &frames);
            for id in &expected {
                let s = state_of(&map, id);
                assert_eq!(s.state, SignalState::NeedsReadRequest, "{name} {id}");
                assert!(s.defined_by.is_some() && s.source.is_some());
            }
            assert!(verify_honesty(&map, &packs, &frames).is_empty());
        }
    }

    #[test]
    fn bundled_fixtures_show_no_value_because_no_decoder_exists() {
        let packs = bundled();
        let frames = frames_of("mqb-traffic.jsonl");
        let map = build_map(&packs, Some("replay"), &frames);
        assert!(map
            .signals
            .iter()
            .all(|s| s.value.is_none() && s.evidence.is_none() && s.last_seen_ns.is_none()));
        assert!(map.signals.iter().all(|s| !s.state.is_decoded()));
    }

    #[test]
    fn wanted_signals_without_a_pack_are_not_in_pack() {
        let map = build_map(&bundled(), None, &[]);
        for key in ["battery_voltage", "oil_temperature", "knock_retard"] {
            let s = state_of(&map, &format!("wanted:{key}"));
            assert_eq!(s.state, SignalState::NotInPack);
            assert!(s.defined_by.is_none() && s.source.is_none());
        }
        // Covered by a pack, so no duplicate "not in pack" row.
        assert!(map
            .signals
            .iter()
            .all(|s| s.id != "wanted:coolant_temperature"));
        assert_eq!(
            map.signals
                .iter()
                .filter(|s| s.key == "coolant_temperature")
                .count(),
            1
        );
    }

    #[test]
    fn open_stage_and_zero_frames_sent() {
        let frames = frames_of("mqb-with-tester.jsonl");
        let map = build_map(&bundled(), Some("replay"), &frames);
        assert_eq!(map.stage.key, "simulated");
        assert_eq!(map.stage.number, 1);
        assert_eq!(map.frames_sent, 0);
        assert_eq!(map.capture.frame_count, frames.len() as u64);
    }

    #[test]
    fn a_non_rx_frame_is_counted_in_frames_sent() {
        let mut frames = frames_of("mqb-idle.jsonl");
        frames[0].direction = "tx".into();
        let map = build_map(&bundled(), Some("replay"), &frames);
        assert_eq!(map.frames_sent, 1);
    }

    #[test]
    fn a_broadcast_signal_is_decoded_from_the_frame_it_names() {
        let mut packs = bundled();
        packs.push(synthetic_pack());
        let frames = frames_of("mqb-traffic.jsonl");
        let map = build_map(&packs, Some("replay"), &frames);
        let s = state_of(&map, "synthetic-test:SYN_1");
        assert_eq!(s.state, SignalState::DecodedFromRecording);
        assert_eq!(s.sensor_type, Some(SensorType::Inferred));
        let last = frames.iter().rfind(|f| f.arbitration_id == 134).unwrap();
        let first_byte = u8::from_str_radix(&last.data_hex[..2], 16).unwrap();
        assert_eq!(s.value, Some(f64::from(first_byte) * 2.0 + 1.0));
        assert_eq!(s.last_seen_ns, Some(last.timestamp_ns));
        assert!(s.sample_count > 1 && s.update_rate_hz.unwrap() > 0.0);
        assert!(verify_honesty(&map, &packs, &frames).is_empty());

        let absent = state_of(&map, "synthetic-test:SYN_2");
        assert_eq!(absent.state, SignalState::DefinedNotSeen);
        assert!(absent.value.is_none());

        let live = build_map(&packs, Some("serial"), &frames);
        assert_eq!(
            state_of(&live, "synthetic-test:SYN_1").state,
            SignalState::DecodedLive
        );
    }

    #[test]
    fn honesty_audit_fails_when_a_signal_shows_a_value_it_did_not_read() {
        let mut packs = bundled();
        packs.push(synthetic_pack());
        let frames = frames_of("mqb-traffic.jsonl");
        let honest = build_map(&packs, Some("replay"), &frames);
        assert!(verify_honesty(&honest, &packs, &frames).is_empty());

        // 1. A request-only signal given a number.
        let mut m = honest.clone();
        let s = m
            .signals
            .iter_mut()
            .find(|s| s.id == "generic-obd:PID_05")
            .unwrap();
        s.value = Some(90.0);
        assert!(!verify_honesty(&m, &packs, &frames).is_empty());

        // 2. A not-in-pack signal given a number.
        let mut m = honest.clone();
        let s = m
            .signals
            .iter_mut()
            .find(|s| s.id == "wanted:battery_voltage")
            .unwrap();
        s.value = Some(12.6);
        assert!(!verify_honesty(&m, &packs, &frames).is_empty());

        // 3. A decoded signal whose number differs from its evidence frame.
        let mut m = honest.clone();
        let s = m
            .signals
            .iter_mut()
            .find(|s| s.id == "synthetic-test:SYN_1")
            .unwrap();
        s.value = s.value.map(|v| v + 1.0);
        assert!(!verify_honesty(&m, &packs, &frames).is_empty());

        // 4. A decoded signal without evidence.
        let mut m = honest.clone();
        let s = m
            .signals
            .iter_mut()
            .find(|s| s.id == "synthetic-test:SYN_1")
            .unwrap();
        s.evidence = None;
        assert!(!verify_honesty(&m, &packs, &frames).is_empty());

        // 5. A signal that was never seen but claims a last-seen time.
        let mut m = honest.clone();
        let s = m
            .signals
            .iter_mut()
            .find(|s| s.id == "synthetic-test:SYN_2")
            .unwrap();
        s.last_seen_ns = Some(1);
        assert!(!verify_honesty(&m, &packs, &frames).is_empty());

        // 6. Live claimed over a recording.
        let mut m = honest.clone();
        let s = m
            .signals
            .iter_mut()
            .find(|s| s.id == "synthetic-test:SYN_1")
            .unwrap();
        s.state = SignalState::DecodedLive;
        assert!(!verify_honesty(&m, &packs, &frames).is_empty());

        // 7. A forged frame counter.
        let mut m = honest;
        m.frames_sent = 3;
        assert!(!verify_honesty(&m, &packs, &frames).is_empty());
    }
}
