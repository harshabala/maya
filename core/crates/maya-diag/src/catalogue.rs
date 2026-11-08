//! The closed operation catalogue (ADR-015 C2). Every request Maya can make is an
//! entry here, chosen by ID. The AI names an entry; it never supplies bytes.

use crate::uds::{Request, Session};

/// ADR-015 stages. The build's ceiling is `CURRENT_STAGE`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub enum Stage {
    Observer,
    Simulated,
    DryRun,
    ReadOnly,
    Service,
    Coding,
}

/// Gate A is open (ADR-015 gate log, 2026-11-08): this build may run Stage 1 only.
pub const CURRENT_STAGE: Stage = Stage::Simulated;

/// Physical addressing for one ECU: the CAN ID Maya sends to and the one it listens on.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub struct EcuAddress {
    pub logical: u8,
    pub request_id: u16,
    pub response_id: u16,
}

/// How much a catalogue entry is worth before Maya has seen it work on this car.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum EvidenceTier {
    /// Defined by ISO 14229 / ISO 15031 for every compliant ECU.
    Standard,
    /// Documented by the manufacturer or an owner-supplied diagnostic export.
    VendorDocumented,
    /// Widely reported by the community, not documented.
    Community,
    /// Plausible but unconfirmed.
    Unverified,
}

impl EvidenceTier {
    /// Prior probability that the ECU answers as expected. Deliberately modest:
    /// observed outcomes on this car move it (see `predict`).
    pub fn prior(self) -> f64 {
        match self {
            EvidenceTier::Standard => 0.75,
            EvidenceTier::VendorDocumented => 0.6,
            EvidenceTier::Community => 0.4,
            EvidenceTier::Unverified => 0.2,
        }
    }
}

/// The shape a positive answer must have to count as "what we expected".
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ExpectedResponse {
    pub min_data_len: usize,
    pub max_data_len: usize,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Operation {
    pub id: &'static str,
    pub description: &'static str,
    pub ecu: EcuAddress,
    pub request: Request,
    pub session: Session,
    pub expected: ExpectedResponse,
    pub tier: EvidenceTier,
    pub evidence: &'static str,
    pub min_stage: Stage,
}

/// MQB gateway (J533). Addressing is the common MQB convention and must be confirmed
/// from passive traffic in Stage 2 before anything is sent to a real car.
pub const GATEWAY: EcuAddress = EcuAddress {
    logical: 0x19,
    request_id: 0x710,
    response_id: 0x77A,
};
/// Engine ECU on the OBD-II physical IDs (ISO 15765-4).
pub const ENGINE: EcuAddress = EcuAddress {
    logical: 0x01,
    request_id: 0x7E0,
    response_id: 0x7E8,
};

/// The seed catalogue. Small on purpose: identification reads first (ADR-015 Stage 3).
pub fn seed() -> Vec<Operation> {
    let ident = ExpectedResponse {
        min_data_len: 1,
        max_data_len: 32,
    };
    vec![
        Operation {
            id: "gateway.part_number",
            description: "Gateway spare part number",
            ecu: GATEWAY,
            request: Request::ReadDataById(0xF187),
            session: Session::Default,
            expected: ident.clone(),
            tier: EvidenceTier::Standard,
            evidence: "ISO 14229-1 Annex C: 0xF187 vehicleManufacturerSparePartNumber",
            min_stage: Stage::ReadOnly,
        },
        Operation {
            id: "gateway.software_version",
            description: "Gateway application software version",
            ecu: GATEWAY,
            request: Request::ReadDataById(0xF189),
            session: Session::Default,
            expected: ident.clone(),
            tier: EvidenceTier::Standard,
            evidence: "ISO 14229-1 Annex C: 0xF189 vehicleManufacturerECUSoftwareVersionNumber",
            min_stage: Stage::ReadOnly,
        },
        Operation {
            id: "gateway.vin",
            description: "Vehicle identification number held by the gateway",
            ecu: GATEWAY,
            request: Request::ReadDataById(0xF190),
            session: Session::Default,
            expected: ExpectedResponse {
                min_data_len: 17,
                max_data_len: 17,
            },
            tier: EvidenceTier::Standard,
            evidence: "ISO 14229-1 Annex C: 0xF190 VIN",
            min_stage: Stage::ReadOnly,
        },
        Operation {
            id: "gateway.asam_dataset",
            description: "ASAM/ODX dataset name",
            ecu: GATEWAY,
            request: Request::ReadDataById(0xF19E),
            session: Session::Default,
            expected: ident.clone(),
            tier: EvidenceTier::Community,
            evidence:
                "VAG convention reported by open-source MQB tools; not manufacturer-documented",
            min_stage: Stage::ReadOnly,
        },
        Operation {
            id: "engine.dtcs_confirmed",
            description: "Engine DTCs with the confirmed bit set",
            ecu: ENGINE,
            request: Request::ReadDtcByStatusMask(0x08),
            session: Session::Default,
            expected: ExpectedResponse {
                min_data_len: 1,
                max_data_len: 1 + 4 * 255,
            },
            tier: EvidenceTier::Standard,
            evidence: "ISO 14229-1 §11.3: ReadDTCInformation reportDTCByStatusMask",
            min_stage: Stage::ReadOnly,
        },
        Operation {
            id: "engine.extended_session",
            description: "Enter the extended diagnostic session on the engine ECU",
            ecu: ENGINE,
            request: Request::SessionControl(Session::Extended),
            session: Session::Default,
            expected: ExpectedResponse {
                min_data_len: 0,
                max_data_len: 4,
            },
            tier: EvidenceTier::Standard,
            evidence: "ISO 14229-1 §9.2: DiagnosticSessionControl extendedDiagnosticSession",
            min_stage: Stage::ReadOnly,
        },
    ]
}

/// Looks an operation up by ID. Unknown IDs are simply absent: there is no fallback.
pub fn find<'a>(catalogue: &'a [Operation], id: &str) -> Option<&'a Operation> {
    catalogue.iter().find(|op| op.id == id)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ids_are_unique_and_requests_reparse() {
        let cat = seed();
        let mut ids: Vec<_> = cat.iter().map(|o| o.id).collect();
        ids.sort();
        ids.dedup();
        assert_eq!(ids.len(), cat.len());
        for op in &cat {
            assert_eq!(
                crate::uds::decode_request(&op.request.encode()),
                Ok(op.request)
            );
            assert!(op.expected.min_data_len <= op.expected.max_data_len);
            assert!(
                op.min_stage >= Stage::ReadOnly,
                "{}: nothing reaches a car before Stage 3",
                op.id
            );
        }
    }

    #[test]
    fn unknown_operations_are_absent() {
        assert!(find(&seed(), "gateway.write_coding").is_none());
    }
}
