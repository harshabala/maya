use maya_can::{CanFrame, LoggedFrame};
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct VehicleProfile {
    pub nickname: String,
    pub make: String,
    pub model: String,
    pub generation: String,
    pub model_year: u16,
    pub trim: String,
    pub engine: String,
    pub transmission: String,
    pub platform: String,
    pub market: String,
    pub vin: Option<String>,
    pub verified_from_vehicle: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SimulatedModule {
    pub logical_address: String,
    pub role: String,
    pub source: String,
}

/// Seed profile only. Live discovery always overrides this.
pub fn seed_profile() -> VehicleProfile {
    VehicleProfile {
        nickname: "Maya".into(),
        make: "Skoda".into(),
        model: "Octavia".into(),
        generation: "III / 5E".into(),
        model_year: 2018,
        trim: "L&K".into(),
        engine: "1.8 TSI".into(),
        transmission: "7-speed DSG / DQ200 family".into(),
        platform: "MQB".into(),
        market: "India".into(),
        vin: None,
        verified_from_vehicle: false,
    }
}

pub fn seed_modules() -> Vec<SimulatedModule> {
    modules_for_kind("maya")
}

pub fn modules_for_kind(kind: &str) -> Vec<SimulatedModule> {
    match kind {
        "generic_obd" => [
            ("0C", "Engine (generic OBD docs)"),
            ("0D", "Speed (generic OBD docs)"),
        ]
        .into_iter()
        .map(|(addr, role)| SimulatedModule {
            logical_address: addr.into(),
            role: role.into(),
            source: "generic-obd-pack".into(),
        })
        .collect(),
        "unsupported" => Vec::new(),
        _ => [
            ("01", "Engine"),
            ("02", "Automatic transmission"),
            ("03", "ABS/brakes"),
            ("08", "HVAC"),
            ("09", "Central electronics"),
            ("16", "Steering wheel"),
            ("17", "Instruments"),
            ("19", "CAN Gateway"),
            ("5F", "Information electronics"),
        ]
        .into_iter()
        .map(|(addr, role)| SimulatedModule {
            logical_address: addr.into(),
            role: role.into(),
            source: "seed_profile_unverified".into(),
        })
        .collect(),
    }
}

pub fn generic_obd_idle_frames() -> Vec<LoggedFrame> {
    const IDS: [u32; 4] = [0x110, 0x118, 0x220, 0x310];
    IDS.iter()
        .enumerate()
        .map(|(i, id)| {
            LoggedFrame::from_rx(
                (i as u64) * 1_000_000,
                "obd_can",
                &CanFrame {
                    arbitration_id: *id,
                    extended: false,
                    remote: false,
                    dlc: 8,
                    data: vec![0xAA, i as u8, 0, 0, 0, 0, 0, 0],
                },
            )
        })
        .collect()
}

/// Synthetic MQB-shaped idle traffic for replay tests.
/// This is **not** a capture from Maya and must not be treated as ECU evidence.
pub fn synthetic_idle_frames() -> Vec<LoggedFrame> {
    const IDS: [u32; 12] = [
        0x100, 0x108, 0x120, 0x1A0, 0x200, 0x280, 0x3C0, 0x3D0, 0x50E, 0x5F0, 0x6A0, 0x6B0,
    ];
    IDS.iter()
        .enumerate()
        .map(|(i, id)| {
            let data = vec![i as u8, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00];
            LoggedFrame::from_rx(
                (i as u64) * 1_000_000,
                "obd_can",
                &CanFrame {
                    arbitration_id: *id,
                    extended: false,
                    remote: false,
                    dlc: 8,
                    data,
                },
            )
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn seed_never_claims_live_vin() {
        assert!(seed_profile().vin.is_none());
        assert!(!seed_profile().verified_from_vehicle);
    }

    #[test]
    fn gateway_is_in_seed_map() {
        assert!(seed_modules().iter().any(|m| m.logical_address == "19"));
    }

    #[test]
    fn synthetic_idle_is_rx_only() {
        let frames = synthetic_idle_frames();
        assert_eq!(frames.len(), 12);
        assert!(frames.iter().all(|f| f.direction == "rx"));
        assert!(frames.iter().all(|f| f.channel == "obd_can"));
    }

    #[test]
    fn generic_profile_has_no_vag_gateway() {
        assert!(!modules_for_kind("generic_obd")
            .iter()
            .any(|m| m.logical_address == "19"));
        assert!(modules_for_kind("unsupported").is_empty());
    }
}
