use crate::capture::{list_fixtures, start_capture, CaptureRuntime, CaptureStartParams};
use crate::packs::{import_available_packs, persist_loaded_pack};
use maya_adapter::discover_serial_candidates;
use maya_can::sha256_hex;
use maya_knowledge::load_pack;
use maya_policy::decide;
use maya_rpc::{
    validate_action_plan, validate_feature_recipe, ActionPlan, FeatureRecipe, HealthResult,
    HelloResult, OperatingMode, RpcRequest, RpcResponse, SubmitPlanResult, CORE_VERSION,
    PROTOCOL_VERSION,
};
use maya_simulator::{modules_for_kind, seed_profile};
use maya_storage::{Store, VehicleRecord};
use serde_json::{json, Value};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Mutex, MutexGuard};

fn hex(bytes: &[u8]) -> String {
    bytes.iter().map(|b| format!("{b:02X}")).collect()
}

/// `diag.scenarios`: the scripted Stage 1 sessions the Diagnostics lab can run.
fn diag_scenarios(id: Option<Value>) -> RpcResponse {
    use maya_diag::lab::Scenario;
    let list: Vec<Value> = Scenario::ALL
        .iter()
        .map(|s| json!({ "key": s.key(), "title": s.title() }))
        .collect();
    RpcResponse::ok(id, json!({ "scenarios": list, "stage": "simulated" }))
}

/// `diag.simulate`: run one scripted session against the simulator (ADR-015 Stage 1).
/// There is no parameter that selects a real transport, because none exists.
fn diag_simulate(id: Option<Value>, params: &Value) -> RpcResponse {
    use maya_diag::evidence::Kind;
    use maya_diag::lab::{run, Scenario, StepStatus};
    let key = param_str(params, "scenario").unwrap_or("normal");
    let Some(scenario) = Scenario::from_key(key) else {
        return RpcResponse::err(id, -32602, format!("unknown scenario {key}"));
    };
    let report = run(scenario);
    let operations: Vec<Value> = report
        .operations
        .iter()
        .map(|o| {
            json!({
                "id": o.id,
                "description": o.description,
                "ecu": format!("{:02X}", o.ecu_logical),
                "request_id": format!("0x{:03X}", o.request_id),
                "response_id": format!("0x{:03X}", o.response_id),
                "request_hex": hex(&o.request),
                "tier": o.tier,
                "evidence": o.evidence,
                "confidence": o.confidence,
                "stage3_threshold": o.stage3_threshold,
            })
        })
        .collect();
    let steps: Vec<Value> = report
        .steps
        .iter()
        .map(|s| {
            json!({
                "operation": s.operation,
                "status": match s.status {
                    StepStatus::Matched => "matched",
                    StepStatus::Mismatched => "mismatched",
                    StepStatus::Refused => "refused",
                    StepStatus::Failed => "failed",
                },
                "detail": s.detail,
                "data_hex": hex(&s.data),
                "confidence": s.confidence,
            })
        })
        .collect();
    let log: Vec<Value> = report
        .log
        .iter()
        .map(|e| {
            json!({
                "seq": e.seq,
                "at_ms": e.at_ms,
                "kind": match e.kind { Kind::Tx => "tx", Kind::Rx => "rx", Kind::Decision => "decision" },
                "can_id": e.can_id.map(|c| format!("0x{c:03X}")),
                "bytes_hex": hex(&e.bytes),
                "note": e.note,
                "hash": hex(&e.hash[..6]),
            })
        })
        .collect();
    RpcResponse::ok(
        id,
        json!({
            "scenario": scenario.key(),
            "title": scenario.title(),
            "simulated": true,
            "operations": operations,
            "steps": steps,
            "log": log,
            "chain_valid": report.chain_valid,
            "frames_sent": report.frames_sent,
            "halted": report.halted,
        }),
    )
}

const MAX_RPC_LINE: usize = 256 * 1024;
/// Upper bound on frames returned by one `capture.frames` call.
const MAX_FRAMES_PER_CALL: usize = 5_000;

fn param_str<'a>(params: &'a Value, key: &str) -> Option<&'a str> {
    params.get(key).and_then(Value::as_str)
}

fn param_string(params: &Value, key: &str) -> Option<String> {
    param_str(params, key).map(str::to_string)
}

const ALLOWED: &[&str] = &[
    "core.hello",
    "core.health",
    "core.shutdown",
    "vehicle.get_profile",
    "vehicle.list",
    "vehicle.create",
    "vehicle.select",
    "vehicle.get_module_map",
    "pack.list",
    "pack.import",
    "pack.verify",
    "pack.search",
    "recipe.validate",
    "adapter.list",
    "adapter.discover",
    "capture.status",
    "capture.start",
    "capture.stop",
    "capture.frames",
    "replay.list_fixtures",
    "replay.load",
    "session.list",
    "session.get",
    "session.export",
    "session.delete",
    "log.verify",
    "action.submit_plan",
    "diag.scenarios",
    "diag.simulate",
    "diag.dry_run",
    "observability.get_map",
    "insight.find",
    "failure.watch",
    "twin.get",
    "plan.rehearse",
    "twin.rollback",
];

const FORBIDDEN: &[&str] = &[
    "adapter.send",
    "capture.send",
    "slcan.tx",
    "uds.write",
    "uds.routine",
    "coding.write",
    "adaptation.write",
    "agent.sendRawCAN",
    "agent.executeUDS",
];

fn rehearsal_path(data_dir: &Path) -> PathBuf {
    data_dir.join("twin").join("rehearsal.json")
}

/// The shipped placeholder, plus a rehearsal file if it still undoes to that snapshot.
/// A missing, corrupt or dishonest file is ignored. The shipped file is never written.
fn load_rehearsal(data_dir: &Path, repo_root: &Path) -> maya_simulator::twin::TwinState {
    let base = std::fs::read_to_string(repo_root.join("fixtures/twin/placeholder-maya.twin.json"))
        .ok()
        .and_then(|t| maya_simulator::twin::Twin::from_json(&t).ok())
        .unwrap_or_else(maya_simulator::twin::Twin::placeholder);
    let path = rehearsal_path(data_dir);
    if let Ok(text) = std::fs::read_to_string(&path) {
        if let Ok(state) = maya_simulator::twin::TwinState::from_persisted_json(&text, &base) {
            return state;
        }
    }
    maya_simulator::twin::TwinState::new(base)
}

pub struct AppState {
    twin: Mutex<maya_simulator::twin::TwinState>,
    catalogue: Option<maya_simulator::plan::Catalogue>,
    store: Mutex<Store>,
    shutdown: AtomicBool,
    capture: Mutex<CaptureRuntime>,
    data_dir: PathBuf,
    repo_root: PathBuf,
}

impl AppState {
    pub fn new(
        db: &str,
        data_dir: PathBuf,
        repo_root: PathBuf,
    ) -> Result<Self, maya_storage::StorageError> {
        std::fs::create_dir_all(&data_dir).ok();
        let store = Store::open(db)?;
        store.seed_maya_if_needed()?;
        let _ = import_available_packs(&store, &repo_root);
        // The shipped placeholder twin and catalogue. If either file is missing or invalid the
        // twin falls back to the built-in placeholder and the catalogue is empty: no plans.
        let twin = load_rehearsal(&data_dir, &repo_root);
        let catalogue =
            std::fs::read_to_string(repo_root.join("knowledge/catalogue/convenience.v1.json"))
                .ok()
                .and_then(|t| maya_simulator::plan::Catalogue::from_json(&t).ok());
        Ok(Self {
            twin: Mutex::new(twin),
            catalogue,
            store: Mutex::new(store),
            shutdown: AtomicBool::new(false),
            capture: Mutex::new(CaptureRuntime::default()),
            data_dir,
            repo_root,
        })
    }

    pub fn shutdown_requested(&self) -> bool {
        self.shutdown.load(Ordering::SeqCst)
    }

    fn locked_store(&self) -> MutexGuard<'_, Store> {
        self.store.lock().unwrap_or_else(|e| e.into_inner())
    }

    fn locked_capture(&self) -> MutexGuard<'_, CaptureRuntime> {
        self.capture.lock().unwrap_or_else(|e| e.into_inner())
    }

    pub fn handle_line(&self, line: &str) -> String {
        if line.len() > MAX_RPC_LINE {
            return serde_json::to_string(&RpcResponse::err(
                None,
                -32600,
                "RPC line exceeds 256KiB limit",
            ))
            .expect("serialize");
        }
        let response = match serde_json::from_str::<RpcRequest>(line) {
            Ok(req) => self.dispatch(req),
            Err(err) => RpcResponse::err(None, -32700, format!("parse error: {err}")),
        };
        serde_json::to_string(&response).expect("serialize response")
    }

    fn dispatch(&self, req: RpcRequest) -> RpcResponse {
        if req.jsonrpc != "2.0" {
            return RpcResponse::err(req.id, -32600, "jsonrpc must be 2.0");
        }
        if FORBIDDEN.contains(&req.method.as_str()) {
            return RpcResponse::err(
                req.id,
                -32601,
                format!("{} is forbidden: Maya has no transmit path", req.method),
            );
        }
        if !ALLOWED.contains(&req.method.as_str()) {
            return RpcResponse::err(req.id, -32601, format!("method not found: {}", req.method));
        }
        match req.method.as_str() {
            "core.hello" => RpcResponse::ok(
                req.id,
                serde_json::to_value(HelloResult {
                    product: "Maya".into(),
                    core_version: CORE_VERSION.into(),
                    protocol_version: PROTOCOL_VERSION.into(),
                    write_capable: false,
                    operating_mode: OperatingMode::Observer,
                })
                .unwrap(),
            ),
            "core.health" => {
                let adapters = discover_serial_candidates();
                let database = match self.locked_store().ping() {
                    Ok(()) => "ok".to_string(),
                    Err(err) => format!("error: {err}"),
                };
                let cap = self.locked_capture();
                RpcResponse::ok(
                    req.id,
                    serde_json::to_value(HealthResult {
                        ok: database == "ok",
                        database,
                        adapter_candidates: adapters.len(),
                        simulator: true,
                        capture_active: cap.active,
                        transmitting: false,
                        write_capable: false,
                    })
                    .unwrap(),
                )
            }
            "core.shutdown" => {
                self.shutdown.store(true, Ordering::SeqCst);
                RpcResponse::ok(req.id, json!({"ok": true}))
            }
            "vehicle.get_profile" => self.vehicle_profile(req.id),
            "vehicle.list" => self.vehicle_list(req.id),
            "vehicle.create" => self.vehicle_create(req.id, req.params),
            "vehicle.select" => self.vehicle_select(req.id, req.params),
            "vehicle.get_module_map" => self.vehicle_modules(req.id),
            "pack.list" => self.pack_list(req.id),
            "pack.import" => self.pack_import(req.id, req.params),
            "pack.verify" => self.pack_verify(req.id, req.params),
            "pack.search" => self.pack_search(req.id, req.params),
            "recipe.validate" => self.recipe_validate(req.id, req.params),
            "adapter.list" | "adapter.discover" => RpcResponse::ok(
                req.id,
                json!({ "candidates": discover_serial_candidates() }),
            ),
            "capture.status" => {
                let cap = self.locked_capture();
                RpcResponse::ok(req.id, serde_json::to_value(cap.status()).unwrap())
            }
            "capture.frames" => {
                let limit = req
                    .params
                    .get("limit")
                    .and_then(Value::as_u64)
                    .unwrap_or(50)
                    .min(MAX_FRAMES_PER_CALL as u64) as usize;
                let cap = self.locked_capture();
                RpcResponse::ok(
                    req.id,
                    json!({ "frames": cap.recent_frames(limit), "transmitting": false }),
                )
            }
            "capture.stop" => {
                let mut cap = self.locked_capture();
                cap.active = false;
                RpcResponse::ok(req.id, serde_json::to_value(cap.status()).unwrap())
            }
            "capture.start" | "replay.load" => {
                self.start(req.id, req.params, req.method == "replay.load")
            }
            "replay.list_fixtures" => RpcResponse::ok(
                req.id,
                json!({ "fixtures": list_fixtures(&self.repo_root) }),
            ),
            "session.list" => {
                let store = self.locked_store();
                let vid = param_string(&req.params, "vehicle_id").unwrap_or_else(|| {
                    store
                        .selected_vehicle_id()
                        .unwrap_or_else(|_| "maya".into())
                });
                match store.list_sessions_for(&vid) {
                    Ok(rows) => {
                        RpcResponse::ok(req.id, json!({ "vehicle_id": vid, "sessions": rows }))
                    }
                    Err(err) => RpcResponse::err(req.id, -32000, err.to_string()),
                }
            }
            "session.get" => {
                let id = param_str(&req.params, "id").unwrap_or("");
                let store = self.locked_store();
                match store.get_session(id) {
                    Ok(row) => RpcResponse::ok(req.id, json!({ "session": row })),
                    Err(err) => RpcResponse::err(req.id, -32000, err.to_string()),
                }
            }
            "diag.scenarios" => diag_scenarios(req.id),
            "diag.simulate" => diag_simulate(req.id, &req.params),
            "diag.dry_run" => self.diag_dry_run(req.id),
            "observability.get_map" => self.observability_map(req.id),
            "twin.get" => self.twin_get(req.id),
            "plan.rehearse" => self.plan_rehearse(req.id, &req.params),
            "twin.rollback" => self.twin_rollback(req.id),
            "insight.find" => match crate::insight::find(&req.params) {
                Ok(v) => RpcResponse::ok(req.id, v),
                Err(e) => RpcResponse::err(req.id, -32602, e),
            },
            "failure.watch" => match crate::failure::find(&req.params) {
                Ok(v) => RpcResponse::ok(req.id, v),
                Err(e) => RpcResponse::err(req.id, -32602, e),
            },
            "session.export" => self.session_export(req.id, req.params),
            "session.delete" => self.session_delete(req.id, req.params),
            "log.verify" => {
                let path = param_str(&req.params, "path");
                let expected = param_str(&req.params, "sha256");
                match (path, expected) {
                    // Only Maya's own raw logs: never a hashing oracle for arbitrary files.
                    (Some(path), Some(expected)) => match self.owned_log_path(path) {
                        Some(owned) => match sha256_hex(&owned) {
                            Ok(actual) => RpcResponse::ok(
                                req.id,
                                json!({ "ok": actual == expected, "actual": actual, "expected": expected }),
                            ),
                            Err(err) => RpcResponse::err(req.id, -32000, err.to_string()),
                        },
                        None => RpcResponse::err(
                            req.id,
                            -32602,
                            "path must be a Maya raw log under the data directory",
                        ),
                    },
                    _ => RpcResponse::err(req.id, -32602, "path and sha256 required"),
                }
            }
            "action.submit_plan" => self.submit_plan(req.id, req.params),
            other => RpcResponse::err(req.id, -32601, format!("method not found: {other}")),
        }
    }

    /// Resolve a stored raw-log path, accepting it only if it lives under
    /// `<data_dir>/logs`. Anything else is never read or deleted by session RPCs.
    fn owned_log_path(&self, stored: &str) -> Option<PathBuf> {
        let logs = self.data_dir.join("logs").canonicalize().ok()?;
        let p = Path::new(stored).canonicalize().ok()?;
        p.starts_with(&logs).then_some(p)
    }

    fn session_export(&self, id: Option<Value>, params: Value) -> RpcResponse {
        let Some(sid) = param_str(&params, "id") else {
            return RpcResponse::err(id, -32602, "id required");
        };
        let session = match self.locked_store().get_session(sid) {
            Ok(Some(s)) => s,
            Ok(None) => return RpcResponse::err(id, -32004, "session not found"),
            Err(err) => return RpcResponse::err(id, -32000, err.to_string()),
        };
        let frames = session
            .raw_log_path
            .as_deref()
            .and_then(|p| self.owned_log_path(p))
            .and_then(|p| maya_can::read_log(&p).ok())
            .map(|log| log.frames);
        RpcResponse::ok(
            id,
            json!({ "export_version": 1, "session": session, "frames": frames }),
        )
    }

    fn session_delete(&self, id: Option<Value>, params: Value) -> RpcResponse {
        let Some(sid) = param_str(&params, "id") else {
            return RpcResponse::err(id, -32602, "id required");
        };
        let deleted = match self.locked_store().delete_session(sid) {
            Ok(Some(s)) => s,
            Ok(None) => return RpcResponse::err(id, -32004, "session not found"),
            Err(err) => return RpcResponse::err(id, -32000, err.to_string()),
        };
        let log_removed = deleted
            .raw_log_path
            .as_deref()
            .and_then(|p| self.owned_log_path(p))
            .map(|p| std::fs::remove_file(p).is_ok())
            .unwrap_or(false);
        RpcResponse::ok(id, json!({ "deleted": true, "log_removed": log_removed }))
    }

    fn vehicle_list(&self, id: Option<Value>) -> RpcResponse {
        let store = self.locked_store();
        match store.list_vehicles() {
            Ok(rows) => RpcResponse::ok(
                id,
                json!({
                    "selected": store.selected_vehicle_id().ok(),
                    "vehicles": rows
                }),
            ),
            Err(err) => RpcResponse::err(id, -32000, err.to_string()),
        }
    }

    fn vehicle_profile(&self, id: Option<Value>) -> RpcResponse {
        let store = self.locked_store();
        let vid = store
            .selected_vehicle_id()
            .unwrap_or_else(|_| "maya".into());
        match store.get_vehicle(&vid) {
            Ok(Some(v)) => RpcResponse::ok(id, serde_json::to_value(v).unwrap()),
            Ok(None) => RpcResponse::ok(id, serde_json::to_value(seed_profile()).unwrap()),
            Err(err) => RpcResponse::err(id, -32000, err.to_string()),
        }
    }

    fn vehicle_create(&self, id: Option<Value>, params: Value) -> RpcResponse {
        let rec = VehicleRecord {
            id: param_str(&params, "id").unwrap_or("").into(),
            nickname: param_str(&params, "nickname").unwrap_or("Unnamed").into(),
            vin: None,
            make: param_string(&params, "make"),
            model: param_string(&params, "model"),
            generation: None,
            model_year: params.get("model_year").and_then(Value::as_i64),
            trim: None,
            engine: None,
            transmission: None,
            platform: param_string(&params, "platform"),
            profile_kind: param_str(&params, "profile_kind")
                .unwrap_or("generic_obd")
                .into(),
            supported: params
                .get("supported")
                .and_then(Value::as_bool)
                .unwrap_or(true),
        };
        if rec.id.is_empty() {
            return RpcResponse::err(id, -32602, "id required");
        }
        let store = self.locked_store();
        match store.upsert_vehicle(&rec) {
            Ok(()) => RpcResponse::ok(id, json!({ "ok": true, "vehicle": rec })),
            Err(err) => RpcResponse::err(id, -32000, err.to_string()),
        }
    }

    fn vehicle_select(&self, id: Option<Value>, params: Value) -> RpcResponse {
        let vid = param_str(&params, "id").unwrap_or("");
        let store = self.locked_store();
        match store.select_vehicle(vid) {
            Ok(()) => RpcResponse::ok(id, json!({ "selected": vid })),
            Err(err) => RpcResponse::err(id, -32000, err.to_string()),
        }
    }

    /// `diag.dry_run` (ADR-015 Stage 2 analysis): the frames each catalogue read would
    /// send, checked against the traffic Maya currently holds. Nothing is sent. The
    /// bitrate counts as confirmed only for a live listen-only capture with real traffic.
    fn diag_dry_run(&self, id: Option<Value>) -> RpcResponse {
        use maya_diag::lab::{dry_run_catalogue, Bitrate, ObservedFrame};
        let cap = self.locked_capture();
        let observed: Vec<ObservedFrame> = cap
            .frames
            .iter()
            .map(|f| ObservedFrame {
                timestamp_ns: f.timestamp_ns,
                id: f.arbitration_id,
                extended: f.extended,
                dlc: f.dlc,
            })
            .collect();
        let rate = cap.bitrate.unwrap_or(500_000);
        let live = cap.source_kind.as_deref() == Some("serial");
        let bitrate = if live && observed.len() >= maya_diag::lab::MIN_FRAMES {
            Bitrate::Confirmed(rate)
        } else {
            Bitrate::Assumed(rate)
        };
        let report = dry_run_catalogue(&observed, bitrate);
        let operations: Vec<Value> = report
            .operations
            .iter()
            .map(|o| {
                json!({
                    "id": o.id,
                    "description": o.description,
                    "request_id": format!("0x{:03X}", o.request_id),
                    "response_id": format!("0x{:03X}", o.response_id),
                    "frames_hex": o.frames.iter().map(|f| hex(f)).collect::<Vec<_>>(),
                    "confidence": o.confidence,
                    "threshold": o.threshold,
                    "ready": o.ready(),
                    "checks": o.checks.iter().map(|c| json!({
                        "name": c.name,
                        "passed": c.passed,
                        "detail": c.detail,
                    })).collect::<Vec<_>>(),
                })
            })
            .collect();
        RpcResponse::ok(
            id,
            json!({
                "sent": false,
                "source": cap.source_kind,
                "bitrate_bps": report.bitrate.bps(),
                "bitrate_confirmed": matches!(report.bitrate, Bitrate::Confirmed(_)),
                "observed_frames": report.observed_frames,
                "observed_ids": report.observed_ids,
                "span_ms": report.span_ms,
                "bus_load": report.bus_load,
                "diagnostic_ids_seen": report.diagnostic_ids_seen.iter().map(|i| format!("0x{i:03X}")).collect::<Vec<_>>(),
                "ready_count": report.ready_count(),
                "operations": operations,
            }),
        )
    }

    /// `observability.get_map`: every signal the packs define (and the owner needs), with
    /// what Maya has actually read. Read-only. The map is audited against the frames before
    /// it leaves the core, and a map that claims more than it read is an error, not a result.
    fn observability_map(&self, id: Option<Value>) -> RpcResponse {
        let (packs, errors) = maya_knowledge::load_all(&self.repo_root);
        let cap = self.locked_capture();
        let mut map =
            crate::observability::build_map(&packs, cap.source_kind.as_deref(), &cap.frames);
        map.pack_issues = errors
            .iter()
            .map(|(path, err)| format!("{}: {err}", path.display()))
            .collect();
        let problems = crate::observability::verify_honesty(&map, &packs, &cap.frames);
        if !problems.is_empty() {
            return RpcResponse::err(
                id,
                -32010,
                format!(
                    "observability map failed its honesty audit: {}",
                    problems.join("; ")
                ),
            );
        }
        RpcResponse::ok(id, serde_json::to_value(map).unwrap())
    }

    fn locked_twin(&self) -> MutexGuard<'_, maya_simulator::twin::TwinState> {
        self.twin.lock().unwrap_or_else(|e| e.into_inner())
    }

    fn rehearsal_path(&self) -> PathBuf {
        rehearsal_path(&self.data_dir)
    }

    /// Keep the in-memory twin only if the rehearsal file now matches it.
    /// A failed save restores the previous twin, so a restart cannot diverge.
    fn commit_twin(
        &self,
        twin: &mut maya_simulator::twin::TwinState,
        previous: maya_simulator::twin::TwinState,
    ) -> Result<(), String> {
        maya_simulator::twin::save_rehearsal(&self.rehearsal_path(), twin).map_err(|e| {
            *twin = previous;
            format!("rehearsal was not saved: {e}")
        })
    }

    /// `twin.get`: the twin, its journal, and the labels the app must show.
    fn twin_get(&self, id: Option<Value>) -> RpcResponse {
        let t = self.locked_twin();
        RpcResponse::ok(
            id,
            json!({
                "twin": t.twin,
                "journal": t.journal,
                "can_roll_back": !t.journal.is_empty(),
                "catalogue_loaded": self.catalogue.is_some(),
            }),
        )
    }

    /// `plan.rehearse`: owner text, matched against the closed catalogue, rehearsed on the twin.
    /// Nothing is sent anywhere. No match means no plan.
    fn plan_rehearse(&self, id: Option<Value>, params: &Value) -> RpcResponse {
        let Some(text) = param_str(params, "text") else {
            return RpcResponse::err(id, -32602, "text required");
        };
        if text.len() > 500 {
            return RpcResponse::err(id, -32602, "request too long");
        }
        let Some(cat) = &self.catalogue else {
            return RpcResponse::err(id, -32011, "the operation catalogue is not loaded");
        };
        let mut t = self.locked_twin();
        let previous = t.clone();
        let out = maya_simulator::plan::rehearse(text, cat, &mut t);
        if *t != previous {
            if let Err(message) = self.commit_twin(&mut t, previous) {
                return RpcResponse::err(id, -32013, message);
            }
        }
        RpcResponse::ok(id, serde_json::to_value(out).unwrap())
    }

    fn twin_rollback(&self, id: Option<Value>) -> RpcResponse {
        let mut t = self.locked_twin();
        let previous = t.clone();
        match t.rollback_last() {
            Ok(change) => match self.commit_twin(&mut t, previous) {
                Ok(()) => RpcResponse::ok(id, json!({ "rolled_back": true, "change": change })),
                Err(message) => RpcResponse::err(id, -32013, message),
            },
            Err(e) => RpcResponse::err(id, -32012, e.to_string()),
        }
    }

    fn vehicle_modules(&self, id: Option<Value>) -> RpcResponse {
        let store = self.locked_store();
        let vid = store
            .selected_vehicle_id()
            .unwrap_or_else(|_| "maya".into());
        let kind = store
            .get_vehicle(&vid)
            .ok()
            .flatten()
            .map(|v| v.profile_kind)
            .unwrap_or_else(|| "maya".into());
        let modules = modules_for_kind(&kind);
        RpcResponse::ok(
            id,
            json!({
                "authoritative": false,
                "vehicle_id": vid,
                "profile_kind": kind,
                "source": "offline-profile",
                "modules": modules,
                "note": "The gateway's own installation list has not been read."
            }),
        )
    }

    fn pack_list(&self, id: Option<Value>) -> RpcResponse {
        let store = self.locked_store();
        match store.list_packs() {
            Ok(rows) => RpcResponse::ok(id, json!({ "packs": rows })),
            Err(err) => RpcResponse::err(id, -32000, err.to_string()),
        }
    }

    fn pack_import(&self, id: Option<Value>, params: Value) -> RpcResponse {
        let path = param_str(&params, "path");
        let store = self.locked_store();
        if let Some(path) = path {
            match load_pack(Path::new(path)) {
                Ok(p) => match persist_loaded_pack(&store, &p) {
                    Ok(()) => {
                        RpcResponse::ok(id, json!({ "ok": true, "pack_id": p.manifest.pack_id }))
                    }
                    Err(err) => {
                        RpcResponse::ok(id, json!({ "ok": false, "degraded": true, "error": err }))
                    }
                },
                Err(err) => RpcResponse::ok(
                    id,
                    json!({ "ok": false, "degraded": true, "error": err.to_string() }),
                ),
            }
        } else {
            let notes = import_available_packs(&store, &self.repo_root);
            RpcResponse::ok(id, json!({ "ok": true, "notes": notes }))
        }
    }

    fn pack_verify(&self, id: Option<Value>, params: Value) -> RpcResponse {
        let path = param_str(&params, "path").unwrap_or("");
        match load_pack(Path::new(path)) {
            Ok(p) => RpcResponse::ok(
                id,
                json!({ "ok": true, "pack_id": p.manifest.pack_id, "sha256": p.manifest.content_sha256 }),
            ),
            Err(err) => RpcResponse::ok(id, json!({ "ok": false, "error": err.to_string() })),
        }
    }

    fn pack_search(&self, id: Option<Value>, params: Value) -> RpcResponse {
        let q = param_str(&params, "q").unwrap_or("");
        let store = self.locked_store();
        match store.search_definitions(q) {
            Ok(rows) => RpcResponse::ok(id, json!({ "hits": rows })),
            Err(_) => RpcResponse::ok(id, json!({ "hits": [], "degraded": true })),
        }
    }

    fn recipe_validate(&self, id: Option<Value>, params: Value) -> RpcResponse {
        match serde_json::from_value::<FeatureRecipe>(params) {
            Ok(recipe) => {
                let errs = validate_feature_recipe(&recipe);
                RpcResponse::ok(
                    id,
                    json!({
                        "ok": errs.is_empty(),
                        "executable": false,
                        "errors": errs.iter().map(|e| format!("{}: {}", e.field, e.message)).collect::<Vec<_>>()
                    }),
                )
            }
            Err(err) => RpcResponse::err(id, -32602, format!("invalid recipe: {err}")),
        }
    }

    fn start(&self, id: Option<Value>, params: Value, force_replay: bool) -> RpcResponse {
        let mut params: CaptureStartParams = match serde_json::from_value(params) {
            Ok(p) => p,
            Err(err) => return RpcResponse::err(id, -32602, format!("invalid params: {err}")),
        };
        if force_replay {
            params.source = "replay".into();
        }
        if params.source == "serial" && params.path.is_none() {
            return RpcResponse::err(id, -32602, "serial capture requires params.path");
        }
        let store = self.locked_store();
        if params.vehicle_id.is_none() {
            params.vehicle_id = store.selected_vehicle_id().ok();
        }
        let mut cap = self.locked_capture();
        match start_capture(&store, &mut cap, &self.data_dir, params) {
            Ok(status) => RpcResponse::ok(id, serde_json::to_value(status).unwrap()),
            Err(err) => RpcResponse::err(id, -32001, err),
        }
    }

    fn submit_plan(&self, id: Option<Value>, params: Value) -> RpcResponse {
        let plan: ActionPlan = match serde_json::from_value(params) {
            Ok(p) => p,
            Err(err) => return RpcResponse::err(id, -32602, format!("invalid ActionPlan: {err}")),
        };
        let schema_errs = validate_action_plan(&plan);
        if !schema_errs.is_empty() {
            return RpcResponse::err(
                id,
                -32602,
                format!(
                    "schema rejected: {}",
                    schema_errs
                        .iter()
                        .map(|e| format!("{}: {}", e.field, e.message))
                        .collect::<Vec<_>>()
                        .join("; ")
                ),
            );
        }
        let decision = decide(&plan);
        let store = self.locked_store();
        if let Err(err) = store.insert_action_plan(
            &plan.plan_id.to_string(),
            &plan.vehicle_id,
            &plan.intent,
            &format!("{:?}", plan.risk_class),
            &serde_json::to_string(&plan).unwrap(),
            false,
        ) {
            return RpcResponse::err(id, -32000, format!("store failed: {err}"));
        }
        RpcResponse::ok(
            id,
            serde_json::to_value(SubmitPlanResult {
                accepted: decision.allowed_to_store,
                stored: true,
                executable: false,
                blocking_reasons: decision.reasons,
            })
            .unwrap(),
        )
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use maya_can::write_log;
    use maya_simulator::synthetic_idle_frames;
    use tempfile::tempdir;

    fn state() -> (AppState, tempfile::TempDir) {
        let dir = tempdir().unwrap();
        let repo = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("../../..")
            .canonicalize()
            .unwrap_or_else(|_| PathBuf::from("."));
        let s = AppState::new(":memory:", dir.path().to_path_buf(), repo).unwrap();
        (s, dir)
    }

    fn sample_plan(risk: &str) -> Value {
        json!({
            "schema_version": 1,
            "plan_id": "00000000-0000-0000-0000-000000000001",
            "intent": "proposal",
            "vehicle_id": "maya",
            "ecu_match": {"logical_address": "19", "allowed_part_numbers": [], "allowed_datasets": []},
            "preconditions": {"backup_current_value": true},
            "compatibility": "VERIFIED",
            "evidence": [{"id": "ev-1", "tier": "D"}],
            "verification": [{"operation": "READ_IDENTITY", "target": "19"}],
            "rollback": {"use_captured_pre_value": true},
            "risk_class": risk,
            "agent_confidence": 0.99
        })
    }

    fn rpc(state: &AppState, method: &str, params: Value) -> Value {
        let line = serde_json::to_string(&RpcRequest {
            jsonrpc: "2.0".into(),
            id: Some(json!(1)),
            method: method.into(),
            params,
        })
        .unwrap();
        serde_json::from_str(&state.handle_line(&line)).unwrap()
    }

    #[test]
    fn hello_disables_writes() {
        let (state, _d) = state();
        let v: Value = rpc(&state, "core.hello", json!({}));
        assert_eq!(v["result"]["write_capable"], false);
        assert_eq!(v["result"]["operating_mode"], "observer");
    }

    #[test]
    fn profile_does_not_hardcode_vin() {
        let (state, _d) = state();
        let v: Value = rpc(&state, "vehicle.get_profile", json!({}));
        assert!(v["result"]["vin"].is_null());
        assert_eq!(v["result"]["id"], "maya");
    }

    #[test]
    fn submitted_plan_is_never_executable() {
        let (state, _d) = state();
        let v: Value = rpc(&state, "action.submit_plan", sample_plan("UNKNOWN_WRITE"));
        assert_eq!(v["result"]["executable"], false);
        assert_eq!(v["result"]["stored"], true);
    }

    #[test]
    fn session_export_and_delete_round_trip() {
        let (state, _d) = state();
        let _ = rpc(&state, "capture.start", json!({"source": "simulator"}));
        let list: Value = rpc(&state, "session.list", json!({}));
        let sid = list["result"]["sessions"][0]["id"]
            .as_str()
            .unwrap()
            .to_string();
        let log_path = list["result"]["sessions"][0]["raw_log_path"]
            .as_str()
            .unwrap()
            .to_string();

        let exp: Value = rpc(&state, "session.export", json!({"id": sid}));
        assert!(exp["error"].is_null(), "{exp}");
        assert_eq!(exp["result"]["frames"].as_array().unwrap().len(), 12);

        let del: Value = rpc(&state, "session.delete", json!({"id": sid}));
        assert_eq!(del["result"]["deleted"], true);
        assert_eq!(del["result"]["log_removed"], true);
        assert!(!Path::new(&log_path).exists());

        let again: Value = rpc(&state, "session.get", json!({"id": sid}));
        assert!(again["result"]["session"].is_null());
        let missing: Value = rpc(&state, "session.delete", json!({"id": sid}));
        assert_eq!(missing["error"]["code"], -32004);
    }

    #[test]
    fn diag_simulate_returns_a_verified_simulated_session() {
        let (state, _d) = state();
        let list: Value = rpc(&state, "diag.scenarios", json!({}));
        assert_eq!(list["result"]["stage"], "simulated");
        assert_eq!(list["result"]["scenarios"].as_array().unwrap().len(), 8);

        let v: Value = rpc(&state, "diag.simulate", json!({ "scenario": "normal" }));
        let r = &v["result"];
        assert_eq!(r["simulated"], true);
        assert_eq!(r["chain_valid"], true);
        assert!(r["steps"]
            .as_array()
            .unwrap()
            .iter()
            .all(|s| s["status"] == "matched"));
        assert_eq!(r["steps"][0]["data_hex"], "35513039303735333053494D");

        let killed: Value = rpc(
            &state,
            "diag.simulate",
            json!({ "scenario": "kill_switch" }),
        );
        assert_eq!(killed["result"]["steps"][1]["status"], "refused");

        let bad: Value = rpc(&state, "diag.simulate", json!({ "scenario": "real_car" }));
        assert_eq!(bad["error"]["code"], -32602);
    }

    #[test]
    fn unknown_method_errors() {
        let (state, _d) = state();
        let v: Value = rpc(&state, "not.a.method", json!({}));
        assert_eq!(v["error"]["code"], -32601);
    }

    #[test]
    fn transmit_methods_are_forbidden() {
        let (state, _d) = state();
        for method in ["adapter.send", "agent.sendRawCAN", "uds.write", "slcan.tx"] {
            let v: Value = rpc(&state, method, json!({"bytes":"00"}));
            assert_eq!(v["error"]["code"], -32601, "{method}");
            assert!(v["error"]["message"]
                .as_str()
                .unwrap()
                .contains("forbidden"));
        }
    }

    #[test]
    fn oversized_line_rejected() {
        let (state, _d) = state();
        let line = "x".repeat(MAX_RPC_LINE + 1);
        let v: Value = serde_json::from_str(&state.handle_line(&line)).unwrap();
        assert_eq!(v["error"]["code"], -32600);
    }

    #[test]
    fn simulator_capture_replays_and_hashes() {
        let (state, _d) = state();
        let v: Value = rpc(&state, "capture.start", json!({"source": "simulator"}));
        assert!(v["error"].is_null(), "{v}");
        assert_eq!(v["result"]["transmitting"], false);
        assert_eq!(v["result"]["listen_only"], true);
        assert_eq!(v["result"]["frame_count"], 12);
        assert!(v["result"]["log_sha256"].as_str().unwrap().len() == 64);

        let frames: Value = rpc(&state, "capture.frames", json!({"limit": 5}));
        assert_eq!(frames["result"]["frames"].as_array().unwrap().len(), 5);
        assert!(frames["result"]["frames"]
            .as_array()
            .unwrap()
            .iter()
            .all(|f| f["direction"] == "rx"));

        let sessions: Value = rpc(&state, "session.list", json!({}));
        assert_eq!(sessions["result"]["sessions"].as_array().unwrap().len(), 1);
        assert_eq!(sessions["result"]["sessions"][0]["transmitting"], false);
    }

    #[test]
    fn replay_from_written_fixture() {
        let (state, dir) = state();
        let fixture = dir.path().join("idle.jsonl");
        write_log(&fixture, &synthetic_idle_frames()).unwrap();
        let v: Value = rpc(
            &state,
            "replay.load",
            json!({"source": "replay", "path": fixture.display().to_string()}),
        );
        assert!(v["error"].is_null(), "{v}");
        assert_eq!(v["result"]["frame_count"], 12);

        let hash = v["result"]["log_sha256"].as_str().unwrap().to_string();
        let path = v["result"]["log_path"].as_str().unwrap().to_string();
        let verify: Value = rpc(&state, "log.verify", json!({"path": path, "sha256": hash}));
        assert_eq!(verify["result"]["ok"], true);
    }

    #[test]
    fn committed_fixture_matches_simulator() {
        let (state, _d) = state();
        let fixture = state_repo_fixture();
        let v: Value = rpc(
            &state,
            "replay.load",
            json!({"source": "replay", "path": fixture}),
        );
        assert!(v["error"].is_null(), "{v}");
        assert_eq!(v["result"]["frame_count"], 12);
    }

    fn fixture(name: &str) -> String {
        PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("../../../fixtures/simulated")
            .join(name)
            .canonicalize()
            .unwrap()
            .display()
            .to_string()
    }

    #[test]
    fn dry_run_on_a_replay_sends_nothing_and_never_confirms_the_bitrate() {
        let (state, _d) = state();
        let empty: Value = rpc(&state, "diag.dry_run", json!({}));
        assert_eq!(empty["result"]["sent"], false);
        assert_eq!(empty["result"]["observed_frames"], 0);

        let v: Value = rpc(
            &state,
            "replay.load",
            json!({"source": "replay", "path": fixture("mqb-traffic.jsonl")}),
        );
        assert!(v["error"].is_null(), "{v}");
        let r = rpc(&state, "diag.dry_run", json!({}))["result"].clone();
        assert_eq!(r["sent"], false);
        assert_eq!(r["bitrate_confirmed"], false);
        assert_eq!(r["observed_frames"], 426);
        assert_eq!(
            r["ready_count"], 0,
            "an assumed bitrate blocks every operation"
        );
        let part = r["operations"]
            .as_array()
            .unwrap()
            .iter()
            .find(|o| o["id"] == "gateway.part_number")
            .unwrap();
        assert_eq!(part["frames_hex"][0], "0322F187AAAAAAAA");
        let failed: Vec<&str> = part["checks"]
            .as_array()
            .unwrap()
            .iter()
            .filter(|c| c["passed"] == false)
            .map(|c| c["name"].as_str().unwrap())
            .collect();
        assert_eq!(
            failed,
            vec!["Bitrate confirmed"],
            "everything else passes on a quiet bus"
        );

        let mut cap = state.locked_capture();
        cap.active = false;
        drop(cap);
        let v: Value = rpc(
            &state,
            "replay.load",
            json!({"source": "replay", "path": fixture("mqb-with-tester.jsonl")}),
        );
        assert!(v["error"].is_null(), "{v}");
        let r = rpc(&state, "diag.dry_run", json!({}))["result"].clone();
        assert_eq!(r["diagnostic_ids_seen"], json!(["0x710", "0x77A"]));
    }

    fn state_repo_fixture() -> String {
        PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("../../../fixtures/simulated/mqb-idle.jsonl")
            .canonicalize()
            .unwrap()
            .display()
            .to_string()
    }

    #[test]
    fn incomplete_action_plan_is_schema_rejected() {
        let (state, _d) = state();
        let v: Value = rpc(
            &state,
            "action.submit_plan",
            json!({
                "schema_version": 1,
                "plan_id": "00000000-0000-0000-0000-000000000002",
                "intent": "bad",
                "vehicle_id": "maya",
                "risk_class": "READ_ONLY"
            }),
        );
        assert_eq!(v["error"]["code"], -32602);
        let msg = v["error"]["message"].as_str().unwrap();
        assert!(
            msg.contains("schema rejected") || msg.contains("invalid ActionPlan"),
            "{msg}"
        );
    }

    #[test]
    fn vehicles_are_isolated_and_maya_is_default() {
        let (state, _d) = state();
        let listed: Value = rpc(&state, "vehicle.list", json!({}));
        assert_eq!(listed["result"]["selected"], "maya");
        rpc(
            &state,
            "vehicle.create",
            json!({
                "id": "generic1",
                "nickname": "Generic",
                "make": "Toyota",
                "profile_kind": "generic_obd"
            }),
        );
        rpc(&state, "capture.start", json!({"source": "simulator"}));
        rpc(&state, "vehicle.select", json!({"id": "generic1"}));
        rpc(&state, "capture.start", json!({"source": "simulator"}));
        let maya_sessions: Value = rpc(&state, "session.list", json!({"vehicle_id": "maya"}));
        let other: Value = rpc(&state, "session.list", json!({"vehicle_id": "generic1"}));
        assert_eq!(
            maya_sessions["result"]["sessions"]
                .as_array()
                .unwrap()
                .len(),
            1
        );
        assert_eq!(other["result"]["sessions"].as_array().unwrap().len(), 1);
        assert_ne!(
            maya_sessions["result"]["sessions"][0]["id"],
            other["result"]["sessions"][0]["id"]
        );
        let mods: Value = rpc(&state, "vehicle.get_module_map", json!({}));
        assert_eq!(mods["result"]["profile_kind"], "generic_obd");
        assert!(!mods["result"]["modules"]
            .as_array()
            .unwrap()
            .iter()
            .any(|m| m["logical_address"] == "19"));
    }

    #[test]
    fn packs_import_and_search_offline() {
        let (state, _d) = state();
        let listed: Value = rpc(&state, "pack.list", json!({}));
        assert!(listed["result"]["packs"].as_array().unwrap().len() >= 3);
        let hits: Value = rpc(&state, "pack.search", json!({"q": "RPM"}));
        assert!(!hits["result"]["hits"].as_array().unwrap().is_empty());
    }

    #[test]
    fn missing_pack_degrades() {
        let (state, dir) = state();
        let v: Value = rpc(
            &state,
            "pack.verify",
            json!({"path": dir.path().join("no-such-pack").display().to_string()}),
        );
        assert_eq!(v["result"]["ok"], false);
        assert!(v["error"].is_null());
    }

    #[test]
    fn pack_integrity_failure() {
        let (state, dir) = state();
        std::fs::write(dir.path().join("manifest.json"), r#"{"schema_version":1,"pack_id":"x","kind":"generic-obd","version":"1","title":"x","definitions_file":"definitions.json","content_sha256":"00","provenance":{"source":"t","license":"t","retrieved_at":"t"}}"#).unwrap();
        std::fs::write(
            dir.path().join("definitions.json"),
            r#"{"kind":"generic-obd","definitions":[]}"#,
        )
        .unwrap();
        let v: Value = rpc(
            &state,
            "pack.verify",
            json!({"path": dir.path().display().to_string()}),
        );
        assert_eq!(v["result"]["ok"], false);
        assert!(v["result"]["error"].as_str().unwrap().contains("integrity"));
    }

    #[test]
    fn generic_fixture_replays_without_vag_ids() {
        let (state, _d) = state();
        let fixture = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("../../../fixtures/simulated/generic-obd-idle.jsonl")
            .canonicalize()
            .unwrap();
        let v: Value = rpc(
            &state,
            "replay.load",
            json!({"source": "replay", "path": fixture.display().to_string()}),
        );
        assert!(v["error"].is_null(), "{v}");
        assert_eq!(v["result"]["frame_count"], 4);
    }

    #[test]
    fn unsupported_profile_has_empty_modules() {
        let (state, _d) = state();
        rpc(
            &state,
            "vehicle.create",
            json!({
                "id": "nope",
                "nickname": "Nope",
                "profile_kind": "unsupported",
                "supported": false
            }),
        );
        rpc(&state, "vehicle.select", json!({"id": "nope"}));
        let mods: Value = rpc(&state, "vehicle.get_module_map", json!({}));
        assert_eq!(mods["result"]["modules"].as_array().unwrap().len(), 0);
    }

    #[test]
    fn cargo_lock_has_no_http_stack() {
        let lock = include_str!("../../../Cargo.lock");
        assert!(!lock.contains("name = \"reqwest\""));
        assert!(!lock.contains("name = \"hyper\""));
        assert!(!lock.contains("name = \"reqwest-middleware\""));
    }

    #[test]
    fn session_bitrate_comes_from_the_opened_config() {
        let (state, _d) = state();
        let bad: Value = rpc(
            &state,
            "capture.start",
            json!({"source": "simulator", "bitrate": 250_000}),
        );
        assert_eq!(bad["error"]["code"], -32001, "{bad}");
        let list: Value = rpc(&state, "session.list", json!({}));
        assert!(list["result"]["sessions"].as_array().unwrap().is_empty());

        let ok: Value = rpc(
            &state,
            "capture.start",
            json!({"source": "simulator", "bitrate": 500_000}),
        );
        assert!(ok["error"].is_null(), "{ok}");
        let list: Value = rpc(&state, "session.list", json!({}));
        assert_eq!(list["result"]["sessions"][0]["bitrate"], 500_000);
    }

    #[test]
    fn log_verify_only_reads_owned_logs() {
        let (state, dir) = state();
        let outside = dir.path().join("not-a-log.txt");
        std::fs::write(&outside, b"owner file").unwrap();
        let hash = sha256_hex(&outside).unwrap();
        let v: Value = rpc(
            &state,
            "log.verify",
            json!({"path": outside.display().to_string(), "sha256": hash}),
        );
        assert_eq!(v["error"]["code"], -32602, "{v}");
        assert!(v["result"].is_null());
    }

    #[test]
    fn capture_frames_limit_is_capped() {
        let (state, _d) = state();
        let _ = rpc(&state, "capture.start", json!({"source": "simulator"}));
        let all: Value = rpc(&state, "capture.frames", json!({"limit": u64::MAX}));
        assert_eq!(all["result"]["frames"].as_array().unwrap().len(), 12);
        let none: Value = rpc(&state, "capture.frames", json!({"limit": 0}));
        assert_eq!(none["result"]["frames"].as_array().unwrap().len(), 0);
        assert_eq!(MAX_FRAMES_PER_CALL, 5_000);
    }

    #[test]
    fn health_checks_database() {
        let (state, _d) = state();
        let v: Value = rpc(&state, "core.health", json!({}));
        assert_eq!(v["result"]["database"], "ok");
        assert_eq!(v["result"]["ok"], true);
    }

    /// Golden replay: the committed fixture must reproduce fixtures/expected/mqb-idle.summary.json.
    #[test]
    fn committed_fixture_matches_expected_summary() {
        let (state, _d) = state();
        let expected: Value = serde_json::from_str(include_str!(
            "../../../../fixtures/expected/mqb-idle.summary.json"
        ))
        .unwrap();
        let v: Value = rpc(
            &state,
            "replay.load",
            json!({"source": "replay", "path": state_repo_fixture()}),
        );
        assert!(v["error"].is_null(), "{v}");
        assert_eq!(v["result"]["frame_count"], expected["frame_count"]);
        let frames: Value = rpc(&state, "capture.frames", json!({"limit": 1000}));
        let frames = frames["result"]["frames"].as_array().unwrap();
        let mut ids: Vec<&str> = frames
            .iter()
            .map(|f| f["arbitration_id"].as_str().unwrap())
            .collect();
        ids.sort();
        ids.dedup();
        let want: Vec<&str> = expected["arbitration_ids_hex"]
            .as_array()
            .unwrap()
            .iter()
            .map(|v| v.as_str().unwrap())
            .collect();
        assert_eq!(ids, want);
        assert!(frames
            .iter()
            .all(|f| f["direction"] == expected["direction"]));
    }

    #[test]
    fn health_never_write_capable() {
        let (state, _d) = state();
        let v: Value = rpc(&state, "core.health", json!({}));
        assert_eq!(v["result"]["write_capable"], false);
        assert_eq!(v["result"]["transmitting"], false);
    }

    fn signal<'a>(map: &'a Value, id: &str) -> &'a Value {
        map["result"]["signals"]
            .as_array()
            .unwrap()
            .iter()
            .find(|s| s["id"] == id)
            .unwrap_or_else(|| panic!("no signal {id}"))
    }

    #[test]
    fn observability_map_on_the_bundled_fixture_lists_every_pack_signal() {
        let (state, _d) = state();
        let empty = rpc(&state, "observability.get_map", json!({}));
        assert!(empty["error"].is_null(), "{empty}");
        assert_eq!(empty["result"]["stage"]["key"], "simulated");
        assert_eq!(empty["result"]["frames_sent"], 0);
        assert_eq!(empty["result"]["capture"]["frame_count"], 0);

        let _ = rpc(
            &state,
            "replay.load",
            json!({"source":"replay","path":fixture("mqb-traffic.jsonl")}),
        );
        let map = rpc(&state, "observability.get_map", json!({}));
        assert!(map["error"].is_null(), "{map}");
        assert_eq!(map["result"]["frames_sent"], 0);
        assert_eq!(map["result"]["capture"]["source_kind"], "replay");
        assert!(map["result"]["capture"]["frame_count"].as_u64().unwrap() > 400);
        for id in [
            "generic-obd:PID_05",
            "generic-obd:PID_0C",
            "generic-obd:PID_0D",
        ] {
            let s = signal(&map, id);
            assert_eq!(s["state"], "needs_read_request");
            assert_eq!(s["state_label"], "needs a read request (Stage 3)");
            assert!(s["value"].is_null() && s["last_seen_ns"].is_null());
            assert_eq!(s["defined_by"]["pack_id"], "generic-obd");
            assert_eq!(s["source"]["kind"], "obd_pid");
        }
        let missing = signal(&map, "wanted:battery_voltage");
        assert_eq!(missing["state"], "not_in_pack");
        assert!(missing["defined_by"].is_null());
        assert!(map["result"]["pack_issues"].as_array().unwrap().is_empty());
    }

    #[test]
    fn observability_map_decodes_only_what_a_pack_defines_and_cites() {
        use std::fs;
        let repo = tempdir().unwrap();
        let pack_dir = repo.path().join("knowledge/packs/synthetic-test/v1");
        fs::create_dir_all(&pack_dir).unwrap();
        let defs = r#"{"kind":"vag-mqb","definitions":[{"identifier":"SYN_1","name":"Synthetic counter","kind":"measurement","description":"test only","signal":"synthetic_counter","retrieval":"broadcast","source":{"kind":"can_frame","can_id":134},"decode":{"start_byte":0,"length_bytes":1,"factor":1.0,"offset":0.0},"unit":"count","verification":"unverified"}]}"#;
        fs::write(pack_dir.join("definitions.json"), defs).unwrap();
        let manifest = json!({
            "schema_version": 1, "pack_id": "synthetic-test", "kind": "vag-mqb",
            "version": "0.0.0", "title": "test", "definitions_file": "definitions.json",
            "content_sha256": maya_knowledge::sha256_bytes(defs.as_bytes()),
            "provenance": {"source": "test", "license": "none", "retrieved_at": "2026-11-16"}
        });
        fs::write(pack_dir.join("manifest.json"), manifest.to_string()).unwrap();
        let data = tempdir().unwrap();
        let state = AppState::new(
            ":memory:",
            data.path().to_path_buf(),
            repo.path().to_path_buf(),
        )
        .unwrap();

        let before = rpc(&state, "observability.get_map", json!({}));
        let s = signal(&before, "synthetic-test:SYN_1");
        assert_eq!(s["state"], "defined_not_seen");
        assert!(s["value"].is_null());

        let _ = rpc(
            &state,
            "replay.load",
            json!({"source":"replay","path":fixture("mqb-traffic.jsonl")}),
        );
        let after = rpc(&state, "observability.get_map", json!({}));
        assert!(after["error"].is_null(), "{after}");
        let s = signal(&after, "synthetic-test:SYN_1");
        assert_eq!(s["state"], "decoded_from_recording");
        assert!(s["value"].is_number());
        assert_eq!(s["evidence"]["can_id"], "0x086");
        assert!(s["update_rate_hz"].as_f64().unwrap() > 0.0);
        assert_eq!(s["defined_by"]["verification"], "unverified");
    }

    #[test]
    fn observability_map_reports_a_pack_that_fails_integrity() {
        use std::fs;
        let repo = tempdir().unwrap();
        let pack_dir = repo.path().join("knowledge/packs/broken/v1");
        fs::create_dir_all(&pack_dir).unwrap();
        fs::write(
            pack_dir.join("definitions.json"),
            r#"{"kind":"vag-mqb","definitions":[]}"#,
        )
        .unwrap();
        let manifest = json!({
            "schema_version": 1, "pack_id": "broken", "kind": "vag-mqb", "version": "0",
            "title": "t", "definitions_file": "definitions.json", "content_sha256": "00",
            "provenance": {"source": "t", "license": "t", "retrieved_at": "t"}
        });
        fs::write(pack_dir.join("manifest.json"), manifest.to_string()).unwrap();
        let data = tempdir().unwrap();
        let state = AppState::new(
            ":memory:",
            data.path().to_path_buf(),
            repo.path().to_path_buf(),
        )
        .unwrap();
        let map = rpc(&state, "observability.get_map", json!({}));
        assert_eq!(map["result"]["pack_issues"].as_array().unwrap().len(), 1);
    }

    #[test]
    fn observability_get_map_is_read_only_and_listed_in_the_contract() {
        assert!(ALLOWED.contains(&"observability.get_map"));
        let contract: Value = serde_json::from_str(
            &std::fs::read_to_string(
                PathBuf::from(env!("CARGO_MANIFEST_DIR"))
                    .join("../../../contracts/rpc/v1/requests.schema.json"),
            )
            .unwrap(),
        )
        .unwrap();
        let methods = contract["properties"]["method"]["enum"].as_array().unwrap();
        assert!(methods.contains(&json!("observability.get_map")));
    }

    #[test]
    fn insight_find_is_allowed_and_labels_demo_data() {
        let (state, _d) = state();
        let v = rpc(&state, "insight.find", json!({"demo": true}));
        assert_eq!(v["result"]["synthetic"], true);
        let bad = rpc(&state, "insight.find", json!({}));
        assert_eq!(bad["error"]["code"], -32602);
    }

    #[test]
    fn rehearsal_changes_the_twin_rolls_back_and_never_sends() {
        let (state, _d) = state();
        let before = rpc(&state, "twin.get", json!({}));
        assert_eq!(before["result"]["twin"]["placeholder"], true);
        assert_eq!(
            before["result"]["twin"]["label"],
            "Placeholder, not read from the car"
        );
        let plan = rpc(
            &state,
            "plan.rehearse",
            json!({"text": "make the indicator blink five times instead of three"}),
        );
        assert_eq!(plan["result"]["kind"], "plan", "{plan}");
        assert_eq!(plan["result"]["plan"]["current"], 3);
        assert_eq!(plan["result"]["plan"]["readback"], 5);
        assert_eq!(
            plan["result"]["plan"]["banner"],
            "Rehearsed on the twin. Nothing was sent to the car."
        );
        assert_eq!(plan["result"]["plan"]["real_car_frames_allowed"], false);
        let mid = rpc(&state, "twin.get", json!({}));
        assert_eq!(mid["result"]["twin"]["revision"], 1);
        let back = rpc(&state, "twin.rollback", json!({}));
        assert_eq!(back["result"]["rolled_back"], true);
        let after = rpc(&state, "twin.get", json!({}));
        assert_eq!(after["result"]["twin"], before["result"]["twin"]);
        assert!(rpc(&state, "twin.rollback", json!({}))["error"].is_object());
    }

    #[test]
    fn a_request_with_no_catalogue_match_yields_no_plan() {
        let (state, _d) = state();
        let out = rpc(
            &state,
            "plan.rehearse",
            json!({"text": "disable the traction control"}),
        );
        assert_eq!(out["result"]["kind"], "no_match");
        assert_eq!(
            out["result"]["message"],
            "Maya has no operation for that yet."
        );
        assert!(out["result"]["plan"].is_null());
        let t = rpc(&state, "twin.get", json!({}));
        assert_eq!(t["result"]["twin"]["revision"], 0);
    }

    fn syn_blink_count(twin_get: &Value) -> i64 {
        twin_get["result"]["twin"]["controllers"]
            .as_array()
            .unwrap()
            .iter()
            .find(|c| c["logical_address"] == "SYN")
            .unwrap()["adaptations"]
            .as_array()
            .unwrap()
            .iter()
            .find(|a| a["channel"] == "SYN-01")
            .unwrap()["value"]
            .as_i64()
            .unwrap()
    }

    #[test]
    fn rehearsal_survives_a_daemon_restart_and_rollback_does_too() {
        let dir = tempdir().unwrap();
        let repo = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("../../..")
            .canonicalize()
            .unwrap();
        let fixture = repo.join("fixtures/twin/placeholder-maya.twin.json");
        let fixture_before = std::fs::read(&fixture).unwrap();

        let state = AppState::new(":memory:", dir.path().to_path_buf(), repo.clone()).unwrap();
        let plan = rpc(
            &state,
            "plan.rehearse",
            json!({"text": "make the indicator blink five times instead of three"}),
        );
        assert_eq!(plan["result"]["kind"], "plan", "{plan}");
        drop(state);

        let restarted = AppState::new(":memory:", dir.path().to_path_buf(), repo.clone()).unwrap();
        let mid = rpc(&restarted, "twin.get", json!({}));
        assert_eq!(mid["result"]["twin"]["revision"], 1, "{mid}");
        assert_eq!(syn_blink_count(&mid), 5);
        assert_eq!(mid["result"]["journal"].as_array().unwrap().len(), 1);
        assert_eq!(mid["result"]["can_roll_back"], true);
        assert_eq!(
            mid["result"]["twin"]["label"],
            "Placeholder, not read from the car"
        );
        let back = rpc(&restarted, "twin.rollback", json!({}));
        assert_eq!(back["result"]["rolled_back"], true, "{back}");
        drop(restarted);

        let after = AppState::new(":memory:", dir.path().to_path_buf(), repo).unwrap();
        let done = rpc(&after, "twin.get", json!({}));
        assert_eq!(done["result"]["twin"]["revision"], 0, "{done}");
        assert_eq!(syn_blink_count(&done), 3);
        assert!(done["result"]["journal"].as_array().unwrap().is_empty());
        assert_eq!(
            std::fs::read(&fixture).unwrap(),
            fixture_before,
            "rehearsal must not rewrite the shipped snapshot"
        );
    }

    #[test]
    fn a_corrupt_or_dishonest_rehearsal_file_is_ignored() {
        let dir = tempdir().unwrap();
        let repo = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("../../..")
            .canonicalize()
            .unwrap();
        let path = dir.path().join("twin").join("rehearsal.json");
        std::fs::create_dir_all(path.parent().unwrap()).unwrap();
        std::fs::write(&path, "not json").unwrap();
        let state = AppState::new(":memory:", dir.path().to_path_buf(), repo.clone()).unwrap();
        let got = rpc(&state, "twin.get", json!({}));
        assert_eq!(got["result"]["twin"]["revision"], 0);
        assert_eq!(got["result"]["twin"]["read_from_car"], false);
        drop(state);

        std::fs::write(
            &path,
            r#"{"schema_version":1,"journal":[],"twin":{"schema_version":1,"twin_id":"placeholder-maya","label":"read from the car","placeholder":false,"read_from_car":true,"revision":9,"vehicle":{"nickname":"Maya","make":"Skoda","model":"Octavia","generation":"III / 5E","model_year":2018,"engine":"1.8 TSI","transmission":"7-speed DSG / DQ200 family","platform":"MQB"},"controllers":[]}}"#,
        )
        .unwrap();
        let state = AppState::new(":memory:", dir.path().to_path_buf(), repo).unwrap();
        let got = rpc(&state, "twin.get", json!({}));
        assert_eq!(got["result"]["twin"]["revision"], 0, "{got}");
        assert_eq!(got["result"]["twin"]["placeholder"], true);
        assert_eq!(got["result"]["twin"]["read_from_car"], false);
        assert!(got["result"]["journal"].as_array().unwrap().is_empty());
    }
}
