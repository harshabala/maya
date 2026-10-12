use maya_rpc::{ActionPlan, RiskClass};

#[cfg(feature = "transmit")]
compile_error!(
    "the `transmit` feature is a tripwire: this version of Maya has no transmit path and \
     must not be built with one. See SAFETY.md."
);

/// Compile-time statement that nothing in this build may transmit on a vehicle bus.
/// It is `false` unconditionally; enabling the (deliberately failing) `transmit`
/// cargo feature is a compile error. Tests assert this stays `false`.
pub const TRANSMIT_ENABLED: bool = false;

/// Classification of a diagnostic *request* service identifier (OBD-II modes and
/// ISO 14229 UDS services). Deny-by-default: anything not on the read allowlist
/// is not `ReadOnly`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ServiceClass {
    /// Reads data or DTCs and does not change ECU state.
    ReadOnly,
    /// Writes, clears, actuates, resets, flashes, or otherwise changes ECU or
    /// vehicle state.
    StateChanging,
    /// Session/authentication services that only matter as a gateway to writes
    /// (diagnostic session, security access, authentication, tester present).
    SessionOrAuth,
    /// Not recognised. Treated as hostile.
    Unknown,
}

/// Classify a request service identifier.
pub fn classify_service(sid: u8) -> ServiceClass {
    match sid {
        // OBD-II: current data, freeze frame, stored DTCs, pending DTCs, vehicle
        // info, permanent DTCs.
        0x01 | 0x02 | 0x03 | 0x07 | 0x09 | 0x0A => ServiceClass::ReadOnly,
        // UDS: ReadDTCInformation, ReadDataByIdentifier, ReadMemoryByAddress,
        // ReadScalingDataByIdentifier, ReadDataByPeriodicIdentifier.
        0x19 | 0x22 | 0x23 | 0x24 | 0x2A => ServiceClass::ReadOnly,
        // OBD-II: clear DTCs (0x04), control on-board system (0x08).
        0x04 | 0x08 => ServiceClass::StateChanging,
        // UDS: ECUReset, ClearDiagnosticInformation, CommunicationControl,
        // DynamicallyDefineDataIdentifier, WriteDataByIdentifier,
        // InputOutputControlByIdentifier, RoutineControl, RequestDownload,
        // RequestUpload, TransferData, RequestTransferExit, RequestFileTransfer,
        // WriteMemoryByAddress, AccessTimingParameter, SecuredDataTransmission,
        // ControlDTCSetting, ResponseOnEvent, LinkControl.
        0x11 | 0x14 | 0x28 | 0x2C | 0x2E | 0x2F | 0x31 | 0x34..=0x38 | 0x3D | 0x83..=0x87 => {
            ServiceClass::StateChanging
        }
        // UDS: DiagnosticSessionControl, SecurityAccess, Authentication, TesterPresent.
        0x10 | 0x27 | 0x29 | 0x3E => ServiceClass::SessionOrAuth,
        _ => ServiceClass::Unknown,
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ServiceDecision {
    pub sid: u8,
    pub class: ServiceClass,
    /// Whether this request may be put on the bus. Always `false` in this version.
    pub transmit_permitted: bool,
    pub reason: &'static str,
}

/// Decide whether a diagnostic request may be transmitted. This version has no
/// transmit path, so the answer is always "no"; the class is reported so callers
/// and tests can see *why* and so a future phase has a deny-by-default base.
pub fn decide_service(sid: u8) -> ServiceDecision {
    let class = classify_service(sid);
    let reason = match class {
        ServiceClass::ReadOnly => "read-class service, but this version has no transmit path",
        ServiceClass::StateChanging => "write-class service is permanently denied in this version",
        ServiceClass::SessionOrAuth => {
            "session/authentication services are denied: they only gate writes"
        }
        ServiceClass::Unknown => "unknown service is denied by default",
    };
    ServiceDecision {
        sid,
        class,
        transmit_permitted: TRANSMIT_ENABLED && class == ServiceClass::ReadOnly,
        reason,
    }
}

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

    const ALL_RISK_CLASSES: [RiskClass; 12] = [
        RiskClass::ReadOnly,
        RiskClass::ClearDtc,
        RiskClass::ComfortCoding,
        RiskClass::ServiceRoutine,
        RiskClass::UnknownWrite,
        RiskClass::SafetyCriticalWrite,
        RiskClass::PowertrainCalibration,
        RiskClass::FirmwareFlash,
        RiskClass::ImmobilizerOrKey,
        RiskClass::OdometerOrIdentity,
        RiskClass::EmissionsOrCompliance,
        RiskClass::SecurityBypass,
    ];

    /// Forces this test to be revisited when a `RiskClass` is added.
    #[allow(dead_code)]
    fn exhaustive(c: RiskClass) {
        match c {
            RiskClass::ReadOnly
            | RiskClass::ClearDtc
            | RiskClass::ComfortCoding
            | RiskClass::ServiceRoutine
            | RiskClass::UnknownWrite
            | RiskClass::SafetyCriticalWrite
            | RiskClass::PowertrainCalibration
            | RiskClass::FirmwareFlash
            | RiskClass::ImmobilizerOrKey
            | RiskClass::OdometerOrIdentity
            | RiskClass::EmissionsOrCompliance
            | RiskClass::SecurityBypass => {}
        }
    }

    #[test]
    fn no_risk_class_is_ever_executable() {
        for class in ALL_RISK_CLASSES {
            for confidence in [0.0, 0.5, 1.0, f64::MAX] {
                let mut p = plan(class);
                p.agent_confidence = confidence;
                let d = decide(&p);
                assert!(!d.executable, "{class:?} must not be executable");
                assert!(!d.reasons.is_empty());
            }
        }
    }

    #[test]
    fn transmit_is_compiled_out() {
        const _: () = assert!(!TRANSMIT_ENABLED);
        assert!(!TRANSMIT_ENABLED);
    }

    #[test]
    fn every_service_id_is_denied_transmit() {
        for sid in 0..=u8::MAX {
            let d = decide_service(sid);
            assert!(!d.transmit_permitted, "SID {sid:#04x} must not transmit");
        }
    }

    #[test]
    fn write_class_service_ids_are_classified_state_changing() {
        let writes: &[(u8, &str)] = &[
            (0x04, "OBD clear DTC"),
            (0x08, "OBD control on-board system"),
            (0x11, "ECUReset"),
            (0x14, "ClearDiagnosticInformation"),
            (0x28, "CommunicationControl"),
            (0x2C, "DynamicallyDefineDataIdentifier"),
            (0x2E, "WriteDataByIdentifier"),
            (0x2F, "InputOutputControlByIdentifier"),
            (0x31, "RoutineControl"),
            (0x34, "RequestDownload"),
            (0x35, "RequestUpload"),
            (0x36, "TransferData"),
            (0x37, "RequestTransferExit"),
            (0x38, "RequestFileTransfer"),
            (0x3D, "WriteMemoryByAddress"),
            (0x83, "AccessTimingParameter"),
            (0x84, "SecuredDataTransmission"),
            (0x85, "ControlDTCSetting"),
            (0x86, "ResponseOnEvent"),
            (0x87, "LinkControl"),
        ];
        for (sid, name) in writes {
            assert_eq!(
                classify_service(*sid),
                ServiceClass::StateChanging,
                "{name} ({sid:#04x})"
            );
            assert!(!decide_service(*sid).transmit_permitted, "{name}");
        }
    }

    #[test]
    fn session_and_auth_services_are_not_read_only() {
        for sid in [0x10u8, 0x27, 0x29, 0x3E] {
            assert_eq!(classify_service(sid), ServiceClass::SessionOrAuth);
        }
    }

    #[test]
    fn read_allowlist_is_exactly_the_documented_set() {
        let reads: Vec<u8> = (0..=u8::MAX)
            .filter(|s| classify_service(*s) == ServiceClass::ReadOnly)
            .collect();
        assert_eq!(
            reads,
            vec![0x01, 0x02, 0x03, 0x07, 0x09, 0x0A, 0x19, 0x22, 0x23, 0x24, 0x2A]
        );
    }

    #[test]
    fn response_and_negative_response_ids_are_not_read_requests() {
        // 0x7F is the negative-response SID; SID|0x40 are positive responses. Neither is
        // a request this app could ever send.
        assert_eq!(classify_service(0x7F), ServiceClass::Unknown);
        for sid in 0x40u8..=0x7F {
            assert_ne!(classify_service(sid), ServiceClass::ReadOnly, "{sid:#04x}");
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
