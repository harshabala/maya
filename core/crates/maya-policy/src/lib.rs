use maya_rpc::{ActionPlan, RiskClass};

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PolicyDecision {
    pub allowed_to_store: bool,
    pub executable: bool,
    pub reasons: Vec<String>,
}

/// Immutable write policy for this app version.
/// Phase 0: nothing that could reach the bus is executable.
pub fn decide(plan: &ActionPlan) -> PolicyDecision {
    match plan.risk_class {
        RiskClass::ReadOnly => PolicyDecision {
            allowed_to_store: true,
            executable: false,
            reasons: vec!["Phase 0 is read-only; even read plans are not auto-executed".into()],
        },
        RiskClass::ClearDtc | RiskClass::ComfortCoding | RiskClass::ServiceRoutine => {
            PolicyDecision {
                allowed_to_store: true,
                executable: false,
                reasons: vec![
                    "Write-class plans may be stored as proposals".into(),
                    "Execution is disabled until Phase 7 and owner approval".into(),
                ],
            }
        }
        other => PolicyDecision {
            allowed_to_store: true,
            executable: false,
            reasons: vec![format!(
                "{other:?} is permanently blocked; the plan is stored as a rejected proposal only"
            )],
        },
    }
}

pub fn is_permanently_blocked(class: &RiskClass) -> bool {
    !matches!(
        class,
        RiskClass::ReadOnly
            | RiskClass::ClearDtc
            | RiskClass::ComfortCoding
            | RiskClass::ServiceRoutine
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    use uuid::Uuid;

    fn plan(class: RiskClass) -> ActionPlan {
        use maya_rpc::{
            CompatibilityStatus, EcuMatch, EvidenceRef, Preconditions, RollbackSpec,
            VerificationStep,
        };
        ActionPlan {
            schema_version: 1,
            plan_id: Uuid::nil(),
            intent: "test".into(),
            vehicle_id: "maya".into(),
            ecu_match: EcuMatch {
                logical_address: "19".into(),
                allowed_part_numbers: vec![],
                allowed_datasets: vec![],
            },
            preconditions: Preconditions::default(),
            compatibility: CompatibilityStatus::Unknown,
            evidence: vec![EvidenceRef {
                id: "t1".into(),
                tier: None,
                note: None,
            }],
            verification: vec![VerificationStep {
                operation: "READ".into(),
                target: None,
                expected: None,
            }],
            rollback: RollbackSpec {
                use_captured_pre_value: true,
                value: None,
            },
            evidence_ids: vec![],
            assumptions: vec![],
            proposed_recipe_id: None,
            risk_class: class,
            expected_effect: String::new(),
            possible_side_effects: vec![],
            agent_confidence: 1.0,
        }
    }

    #[test]
    fn raw_unknown_write_is_not_executable() {
        let d = decide(&plan(RiskClass::UnknownWrite));
        assert!(!d.executable);
        assert!(is_permanently_blocked(&RiskClass::UnknownWrite));
    }

    #[test]
    fn airbag_class_is_blocked() {
        let d = decide(&plan(RiskClass::SafetyCriticalWrite));
        assert!(!d.executable);
    }

    #[test]
    fn comfort_coding_is_not_executable_in_phase_0() {
        let d = decide(&plan(RiskClass::ComfortCoding));
        assert!(d.allowed_to_store);
        assert!(!d.executable);
    }

    #[test]
    fn agent_confidence_cannot_unblock() {
        let mut p = plan(RiskClass::FirmwareFlash);
        p.agent_confidence = 1.0;
        assert!(!decide(&p).executable);
    }
}
