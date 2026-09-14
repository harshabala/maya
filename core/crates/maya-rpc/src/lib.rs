use serde::{Deserialize, Serialize};
use serde_json::Value;
use uuid::Uuid;

pub const PROTOCOL_VERSION: &str = "1";
pub const CORE_VERSION: &str = env!("CARGO_PKG_VERSION");

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RpcRequest {
    pub jsonrpc: String,
    #[serde(default)]
    pub id: Option<Value>,
    pub method: String,
    #[serde(default)]
    pub params: Value,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RpcError {
    pub code: i64,
    pub message: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub data: Option<Value>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RpcResponse {
    pub jsonrpc: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub id: Option<Value>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub result: Option<Value>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub error: Option<RpcError>,
}

impl RpcResponse {
    pub fn ok(id: Option<Value>, result: Value) -> Self {
        Self {
            jsonrpc: "2.0".into(),
            id,
            result: Some(result),
            error: None,
        }
    }

    pub fn err(id: Option<Value>, code: i64, message: impl Into<String>) -> Self {
        Self {
            jsonrpc: "2.0".into(),
            id,
            result: None,
            error: Some(RpcError {
                code,
                message: message.into(),
                data: None,
            }),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct HelloResult {
    pub product: String,
    pub core_version: String,
    pub protocol_version: String,
    pub write_capable: bool,
    pub operating_mode: OperatingMode,
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum OperatingMode {
    Observer,
    Diagnostics,
    Service,
    ConvenienceCoding,
    Developer,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct HealthResult {
    pub ok: bool,
    pub database: String,
    pub adapter_candidates: usize,
    pub simulator: bool,
    pub capture_active: bool,
    pub transmitting: bool,
    pub write_capable: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CaptureStatus {
    pub active: bool,
    pub mode: String,
    pub source_kind: Option<String>,
    pub session_id: Option<String>,
    pub frame_count: u64,
    pub transmitting: bool,
    pub listen_only: bool,
    pub log_path: Option<String>,
    pub log_sha256: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FrameView {
    pub timestamp_ns: u64,
    pub arbitration_id: String,
    pub dlc: u8,
    pub data_hex: String,
    pub direction: String,
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum RiskClass {
    ReadOnly,
    ClearDtc,
    ComfortCoding,
    ServiceRoutine,
    UnknownWrite,
    SafetyCriticalWrite,
    PowertrainCalibration,
    FirmwareFlash,
    ImmobilizerOrKey,
    OdometerOrIdentity,
    EmissionsOrCompliance,
    SecurityBypass,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ActionPlan {
    pub schema_version: u32,
    pub plan_id: Uuid,
    pub intent: String,
    pub vehicle_id: String,
    #[serde(default)]
    pub evidence_ids: Vec<String>,
    #[serde(default)]
    pub assumptions: Vec<String>,
    pub proposed_recipe_id: Option<String>,
    pub risk_class: RiskClass,
    #[serde(default)]
    pub expected_effect: String,
    #[serde(default)]
    pub possible_side_effects: Vec<String>,
    #[serde(default)]
    pub agent_confidence: f64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SubmitPlanResult {
    pub accepted: bool,
    pub stored: bool,
    pub executable: bool,
    pub blocking_reasons: Vec<String>,
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn hello_is_never_write_capable() {
        let hello = HelloResult {
            product: "Maya".into(),
            core_version: CORE_VERSION.into(),
            protocol_version: PROTOCOL_VERSION.into(),
            write_capable: false,
            operating_mode: OperatingMode::Observer,
        };
        assert!(!hello.write_capable);
        let health = HealthResult {
            ok: true,
            database: "ok".into(),
            adapter_candidates: 0,
            simulator: true,
            capture_active: false,
            transmitting: false,
            write_capable: false,
        };
        assert!(!health.transmitting);
        assert!(!health.write_capable);
    }
}
