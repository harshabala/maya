use crate::RiskClass;
use serde::{Deserialize, Serialize};
use serde_json::Value;
use uuid::Uuid;

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum CompatibilityStatus {
    Verified,
    Likely,
    Unknown,
    Incompatible,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct EcuMatch {
    pub logical_address: String,
    #[serde(default)]
    pub allowed_part_numbers: Vec<String>,
    #[serde(default)]
    pub allowed_datasets: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct Preconditions {
    #[serde(default)]
    pub vehicle_stationary: Option<bool>,
    #[serde(default)]
    pub ignition_state: Option<String>,
    #[serde(default)]
    pub engine_state: Option<String>,
    #[serde(default)]
    pub module_identity_verified: Option<bool>,
    #[serde(default)]
    pub backup_current_value: Option<bool>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct EvidenceRef {
    pub id: String,
    #[serde(default)]
    pub tier: Option<String>,
    #[serde(default)]
    pub note: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct VerificationStep {
    pub operation: String,
    #[serde(default)]
    pub target: Option<String>,
    #[serde(default)]
    pub expected: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct RollbackSpec {
    #[serde(default)]
    pub use_captured_pre_value: bool,
    #[serde(default)]
    pub value: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ActionPlan {
    pub schema_version: u32,
    pub plan_id: Uuid,
    pub intent: String,
    pub vehicle_id: String,
    pub ecu_match: EcuMatch,
    pub preconditions: Preconditions,
    pub compatibility: CompatibilityStatus,
    #[serde(default)]
    pub evidence: Vec<EvidenceRef>,
    pub verification: Vec<VerificationStep>,
    pub rollback: RollbackSpec,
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
pub struct FeatureRecipe {
    pub schema_version: u32,
    pub id: String,
    pub name: String,
    #[serde(default)]
    pub category: Option<String>,
    pub ecu_match: EcuMatch,
    pub preconditions: Preconditions,
    pub compatibility: CompatibilityStatus,
    pub evidence: Vec<EvidenceRef>,
    pub risk: RecipeRisk,
    pub steps: Vec<Value>,
    pub verification: Vec<VerificationStep>,
    pub rollback: RollbackSpec,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RecipeRisk {
    pub class: RiskClass,
    #[serde(default)]
    pub rationale: Option<String>,
}

#[derive(Debug, Clone)]
pub struct ValidationError {
    pub field: String,
    pub message: String,
}

pub fn validate_action_plan(plan: &ActionPlan) -> Vec<ValidationError> {
    let mut errs = Vec::new();
    if plan.schema_version != 1 {
        errs.push(err("schema_version", "must be 1"));
    }
    if plan.vehicle_id.trim().is_empty() {
        errs.push(err("vehicle_id", "required"));
    }
    if plan.ecu_match.logical_address.trim().is_empty() {
        errs.push(err("ecu_match.logical_address", "required"));
    }
    if plan.verification.is_empty() {
        errs.push(err("verification", "at least one step required"));
    }
    if !plan.rollback.use_captured_pre_value && plan.rollback.value.is_none() {
        errs.push(err(
            "rollback",
            "must set use_captured_pre_value or an explicit value",
        ));
    }
    if plan.evidence.is_empty() && plan.evidence_ids.is_empty() {
        errs.push(err("evidence", "at least one evidence ref required"));
    }
    if matches!(
        plan.compatibility,
        CompatibilityStatus::Incompatible | CompatibilityStatus::Unknown
    ) && !matches!(plan.risk_class, RiskClass::ReadOnly)
    {
        errs.push(err(
            "compatibility",
            "UNKNOWN/INCOMPATIBLE plans cannot be treated as executable later",
        ));
    }
    errs
}

pub fn validate_feature_recipe(recipe: &FeatureRecipe) -> Vec<ValidationError> {
    let mut errs = Vec::new();
    if recipe.schema_version != 1 {
        errs.push(err("schema_version", "must be 1"));
    }
    if recipe.id.trim().is_empty() {
        errs.push(err("id", "required"));
    }
    if recipe.ecu_match.logical_address.trim().is_empty() {
        errs.push(err("ecu_match.logical_address", "required"));
    }
    if recipe.steps.is_empty() {
        errs.push(err("steps", "at least one step required"));
    }
    if recipe.verification.is_empty() {
        errs.push(err("verification", "at least one step required"));
    }
    if recipe.evidence.is_empty() {
        errs.push(err("evidence", "at least one evidence ref required"));
    }
    if !recipe.rollback.use_captured_pre_value && recipe.rollback.value.is_none() {
        errs.push(err("rollback", "rollback must be defined"));
    }
    errs
}

fn err(field: &str, message: &str) -> ValidationError {
    ValidationError {
        field: field.into(),
        message: message.into(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn min_plan() -> ActionPlan {
        ActionPlan {
            schema_version: 1,
            plan_id: Uuid::nil(),
            intent: "read".into(),
            vehicle_id: "maya".into(),
            ecu_match: EcuMatch {
                logical_address: "19".into(),
                allowed_part_numbers: vec![],
                allowed_datasets: vec![],
            },
            preconditions: Preconditions::default(),
            compatibility: CompatibilityStatus::Unknown,
            evidence: vec![EvidenceRef {
                id: "e1".into(),
                tier: Some("D".into()),
                note: None,
            }],
            verification: vec![VerificationStep {
                operation: "READ_IDENTITY".into(),
                target: Some("19".into()),
                expected: None,
            }],
            rollback: RollbackSpec {
                use_captured_pre_value: true,
                value: None,
            },
            evidence_ids: vec![],
            assumptions: vec![],
            proposed_recipe_id: None,
            risk_class: RiskClass::ReadOnly,
            expected_effect: String::new(),
            possible_side_effects: vec![],
            agent_confidence: 0.0,
        }
    }

    #[test]
    fn complete_readonly_plan_validates() {
        assert!(validate_action_plan(&min_plan()).is_empty());
    }

    #[test]
    fn missing_ecu_match_rejected() {
        let mut p = min_plan();
        p.ecu_match.logical_address.clear();
        assert!(!validate_action_plan(&p).is_empty());
    }

    #[test]
    fn comfort_unknown_compatibility_flagged() {
        let mut p = min_plan();
        p.risk_class = RiskClass::ComfortCoding;
        p.compatibility = CompatibilityStatus::Unknown;
        assert!(validate_action_plan(&p)
            .iter()
            .any(|e| e.field == "compatibility"));
    }
}
