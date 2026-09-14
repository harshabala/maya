use crate::capture::{list_fixtures, start_capture, CaptureRuntime, CaptureStartParams};
use maya_adapter::discover_serial_candidates;
use maya_can::sha256_hex;
use maya_policy::decide;
use maya_rpc::{
    ActionPlan, HealthResult, HelloResult, OperatingMode, RpcRequest, RpcResponse,
    SubmitPlanResult, CORE_VERSION, PROTOCOL_VERSION,
};
use maya_simulator::{seed_modules, seed_profile};
use maya_storage::Store;
use serde_json::{json, Value};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Mutex;

const MAX_RPC_LINE: usize = 256 * 1024;

const ALLOWED: &[&str] = &[
    "core.hello",
    "core.health",
    "core.shutdown",
    "vehicle.get_profile",
    "vehicle.get_module_map",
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
    "log.verify",
    "action.submit_plan",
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

pub struct AppState {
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
        Ok(Self {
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
                let cap = self.capture.lock().expect("capture");
                RpcResponse::ok(
                    req.id,
                    serde_json::to_value(HealthResult {
                        ok: true,
                        database: "ok".into(),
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
            "vehicle.get_profile" => {
                RpcResponse::ok(req.id, serde_json::to_value(seed_profile()).unwrap())
            }
            "vehicle.get_module_map" => RpcResponse::ok(
                req.id,
                json!({
                    "authoritative": false,
                    "source": "seed_profile_unverified",
                    "modules": seed_modules(),
                    "note": "Gateway installation list from the vehicle always overrides this seed."
                }),
            ),
            "adapter.list" | "adapter.discover" => RpcResponse::ok(
                req.id,
                json!({ "candidates": discover_serial_candidates() }),
            ),
            "capture.status" => {
                let cap = self.capture.lock().expect("capture");
                RpcResponse::ok(req.id, serde_json::to_value(cap.status()).unwrap())
            }
            "capture.frames" => {
                let limit = req
                    .params
                    .get("limit")
                    .and_then(|v| v.as_u64())
                    .unwrap_or(50) as usize;
                let cap = self.capture.lock().expect("capture");
                RpcResponse::ok(
                    req.id,
                    json!({ "frames": cap.recent_frames(limit), "transmitting": false }),
                )
            }
            "capture.stop" => {
                let mut cap = self.capture.lock().expect("capture");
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
                let store = self.store.lock().expect("store");
                match store.list_sessions() {
                    Ok(rows) => RpcResponse::ok(req.id, json!({ "sessions": rows })),
                    Err(err) => RpcResponse::err(req.id, -32000, err.to_string()),
                }
            }
            "session.get" => {
                let id = req.params.get("id").and_then(|v| v.as_str()).unwrap_or("");
                let store = self.store.lock().expect("store");
                match store.get_session(id) {
                    Ok(row) => RpcResponse::ok(req.id, json!({ "session": row })),
                    Err(err) => RpcResponse::err(req.id, -32000, err.to_string()),
                }
            }
            "log.verify" => {
                let path = req.params.get("path").and_then(|v| v.as_str());
                let expected = req.params.get("sha256").and_then(|v| v.as_str());
                match (path, expected) {
                    (Some(path), Some(expected)) => match sha256_hex(Path::new(path)) {
                        Ok(actual) => RpcResponse::ok(
                            req.id,
                            json!({ "ok": actual == expected, "actual": actual, "expected": expected }),
                        ),
                        Err(err) => RpcResponse::err(req.id, -32000, err.to_string()),
                    },
                    _ => RpcResponse::err(req.id, -32602, "path and sha256 required"),
                }
            }
            "action.submit_plan" => self.submit_plan(req.id, req.params),
            other => RpcResponse::err(req.id, -32601, format!("method not found: {other}")),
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
        let store = self.store.lock().expect("store");
        let mut cap = self.capture.lock().expect("capture");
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
        let decision = decide(&plan);
        let store = self.store.lock().expect("store lock");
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
        assert_eq!(v["result"]["verified_from_vehicle"], false);
    }

    #[test]
    fn submitted_plan_is_never_executable() {
        let (state, _d) = state();
        let plan = json!({
            "schema_version": 1,
            "plan_id": "00000000-0000-0000-0000-000000000001",
            "intent": "raw can",
            "vehicle_id": "maya",
            "risk_class": "UNKNOWN_WRITE",
            "agent_confidence": 0.99
        });
        let v: Value = rpc(&state, "action.submit_plan", plan);
        assert_eq!(v["result"]["executable"], false);
        assert_eq!(v["result"]["stored"], true);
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

    fn state_repo_fixture() -> String {
        PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("../../../fixtures/simulated/mqb-idle.jsonl")
            .canonicalize()
            .unwrap()
            .display()
            .to_string()
    }

    #[test]
    fn health_never_write_capable() {
        let (state, _d) = state();
        let v: Value = rpc(&state, "core.health", json!({}));
        assert_eq!(v["result"]["write_capable"], false);
        assert_eq!(v["result"]["transmitting"], false);
    }
}
