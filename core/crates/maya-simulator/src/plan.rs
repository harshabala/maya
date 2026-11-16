//! Plain-language request to rehearsed plan. Deterministic: keyword groups from the catalogue
//! entry, no model. The flow produces frames only for the twin, and refuses to produce any for
//! a real car from an entry that is not verified. Nothing here can send anything.

use crate::twin::{Adaptation, Change, TwinError, TwinState};
use serde::{Deserialize, Serialize};

pub const NO_MATCH_MESSAGE: &str = "Maya has no operation for that yet.";
pub const REHEARSED_BANNER: &str = "Rehearsed on the twin. Nothing was sent to the car.";

#[derive(Debug, Clone, PartialEq, Deserialize)]
pub struct ValueSpec {
    pub unit: String,
    pub min: i64,
    pub max: i64,
}

#[derive(Debug, Clone, PartialEq, Deserialize)]
pub struct RealTarget {
    pub controller: String,
    pub channel: String,
    pub encoding: String,
    pub source: String,
}

#[derive(Debug, Clone, PartialEq, Deserialize)]
pub struct Standin {
    pub controller: String,
    pub channel: String,
    pub did: String,
    pub note: String,
}

#[derive(Debug, Clone, PartialEq, Deserialize)]
pub struct ConvenienceOp {
    pub id: String,
    pub title: String,
    pub verification: String,
    pub needs_source: Option<String>,
    pub keywords: Vec<Vec<String>>,
    pub value: ValueSpec,
    pub target: Option<RealTarget>,
    pub standin: Option<Standin>,
    pub risk: String,
    pub rollback: String,
}

#[derive(Debug, Clone, PartialEq, Deserialize)]
pub struct Catalogue {
    pub schema_version: u32,
    pub operations: Vec<ConvenienceOp>,
}

impl Catalogue {
    pub fn from_json(text: &str) -> Result<Catalogue, String> {
        let c: Catalogue = serde_json::from_str(text).map_err(|e| e.to_string())?;
        if c.schema_version != 1 {
            return Err("unsupported catalogue schema_version".into());
        }
        let mut ids: Vec<&String> = Vec::new();
        for o in &c.operations {
            if ids.contains(&&o.id) {
                return Err(format!("duplicate operation {}", o.id));
            }
            ids.push(&o.id);
            // The addressing of a real car may be stated only by a verified, cited entry.
            if o.verification != "verified" && (o.target.is_some() || o.needs_source.is_none()) {
                return Err(format!(
                    "{}: an unverified entry must have empty addressing and a needs_source note",
                    o.id
                ));
            }
            if let Some(t) = &o.target {
                if t.source.trim().is_empty() {
                    return Err(format!("{}: addressing needs a cited source", o.id));
                }
            }
            if o.value.min > o.value.max || o.keywords.is_empty() {
                return Err(format!("{}: bad value range or no keywords", o.id));
            }
        }
        Ok(c)
    }

    /// The operation whose every keyword group is hit by the text, if any. Deterministic:
    /// the first in catalogue order.
    pub fn match_request(&self, text: &str) -> Option<&ConvenienceOp> {
        let toks = tokens(text);
        self.operations.iter().find(|o| {
            o.keywords
                .iter()
                .all(|g| g.iter().any(|k| toks.contains(k)))
        })
    }
}

fn tokens(text: &str) -> Vec<String> {
    text.to_lowercase()
        .split(|c: char| !c.is_alphanumeric())
        .filter(|t| !t.is_empty())
        .map(str::to_string)
        .collect()
}

fn number_word(t: &str) -> Option<i64> {
    const W: [&str; 11] = [
        "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
    ];
    t.parse()
        .ok()
        .or_else(|| W.iter().position(|w| *w == t).map(|i| i as i64))
}

/// The value the owner asks for. Numbers that follow "instead of", "rather than" or "from"
/// describe the old value and are ignored.
pub fn requested_value(text: &str) -> Option<i64> {
    let toks = tokens(text);
    toks.iter().enumerate().find_map(|(i, t)| {
        let n = number_word(t)?;
        let prev = i.checked_sub(1).map(|j| toks[j].as_str());
        let prev2 = i.checked_sub(2).map(|j| toks[j].as_str());
        let old = matches!(prev, Some("from"))
            || matches!(
                (prev2, prev),
                (Some("instead"), Some("of")) | (Some("rather"), Some("than"))
            );
        (!old).then_some(n)
    })
}

#[derive(Debug, Clone, Serialize)]
pub struct Frame {
    pub purpose: String,
    pub payload_hex: String,
    /// `None`: there is no real addressing to state, so no CAN ID is invented.
    pub can_id: Option<String>,
    pub note: String,
}

#[derive(Debug, Clone, Serialize)]
pub struct Plan {
    pub request_text: String,
    pub operation_id: String,
    pub operation_title: String,
    pub verification: String,
    pub needs_source: Option<String>,
    pub synthetic: bool,
    pub synthetic_note: String,
    pub unit: String,
    pub current: i64,
    pub proposed: i64,
    pub frames: Vec<Frame>,
    pub predicted_response: Frame,
    pub readback: i64,
    pub matched_prediction: bool,
    pub change: Change,
    pub risk: String,
    pub rollback: String,
    pub banner: &'static str,
    pub real_car_frames_allowed: bool,
    pub real_car_refusal: String,
}

#[derive(Debug, Clone, Serialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum Outcome {
    /// No catalogue entry matches. No plan, no frames.
    NoMatch {
        message: String,
    },
    /// An entry matches but the request names no value.
    NeedsValue {
        operation_title: String,
        message: String,
    },
    OutOfRange {
        operation_title: String,
        message: String,
    },
    /// The twin cannot answer (for example its channel is unknown). No plan.
    Unavailable {
        operation_title: String,
        message: String,
    },
    Plan {
        plan: Box<Plan>,
    },
}

/// Why no frame is ever built for the car from this entry.
pub fn real_car_refusal(op: &ConvenienceOp) -> String {
    if op.verification != "verified" || op.target.is_none() {
        format!(
            "Refused: this entry is {} with no controller, channel or encoding from a cited source. {}",
            op.verification,
            op.needs_source.clone().unwrap_or_default()
        )
    } else {
        "Refused: no transport to the car exists at the open stage (ADR-015 Stage 1).".into()
    }
}

fn hex(bytes: &[u8]) -> String {
    bytes.iter().map(|b| format!("{b:02X}")).collect()
}

fn single_frame(payload: &[u8]) -> Vec<u8> {
    let mut f = vec![payload.len() as u8];
    f.extend_from_slice(payload);
    f.resize(8, 0xAA);
    f
}

fn did_bytes(did: &str) -> Option<[u8; 2]> {
    let v = u16::from_str_radix(did.trim_start_matches("0x"), 16).ok()?;
    Some(v.to_be_bytes())
}

/// Plan and rehearse a request against the twin. A plan means the write was applied to the
/// twin (and is in its journal, so it can be rolled back). The car is never involved.
pub fn rehearse(text: &str, cat: &Catalogue, state: &mut TwinState) -> Outcome {
    let Some(op) = cat.match_request(text) else {
        return Outcome::NoMatch {
            message: NO_MATCH_MESSAGE.into(),
        };
    };
    let title = op.title.clone();
    let Some(proposed) = requested_value(text) else {
        return Outcome::NeedsValue {
            operation_title: title,
            message: format!("Which {} do you want?", op.value.unit),
        };
    };
    if proposed < op.value.min || proposed > op.value.max {
        return Outcome::OutOfRange {
            operation_title: title,
            message: format!(
                "{} to {} {} is the range this entry allows.",
                op.value.min, op.value.max, op.value.unit
            ),
        };
    }
    let Some(standin) = &op.standin else {
        return Outcome::Unavailable {
            operation_title: title,
            message: "The twin has no channel for this operation.".into(),
        };
    };
    let Some(did) = did_bytes(&standin.did) else {
        return Outcome::Unavailable {
            operation_title: title,
            message: "Bad stand-in identifier.".into(),
        };
    };
    let current: Adaptation = match state.adaptation(&standin.controller, &standin.channel) {
        Ok(a) => a.clone(),
        Err(e) => {
            return Outcome::Unavailable {
                operation_title: title,
                message: e.to_string(),
            }
        }
    };
    let note =
        "SYNTHETIC stand-in channel. Payload only: no CAN ID, because there is no real addressing.";
    let frames = vec![
        Frame {
            purpose: "Read the current value".into(),
            payload_hex: hex(&single_frame(&[0x22, did[0], did[1]])),
            can_id: None,
            note: note.into(),
        },
        Frame {
            purpose: "Write the proposed value".into(),
            payload_hex: hex(&single_frame(&[0x2E, did[0], did[1], proposed as u8])),
            can_id: None,
            note: note.into(),
        },
        Frame {
            purpose: "Read it back".into(),
            payload_hex: hex(&single_frame(&[0x22, did[0], did[1]])),
            can_id: None,
            note: note.into(),
        },
    ];
    let predicted = Frame {
        purpose: "Predicted answer to the write".into(),
        payload_hex: hex(&single_frame(&[0x6E, did[0], did[1]])),
        can_id: None,
        note: "Positive response expected for a write of this kind.".into(),
    };
    let change = match state.apply(&standin.controller, &standin.channel, proposed) {
        Ok(c) => c,
        Err(TwinError::OutOfRange { min, max }) => {
            return Outcome::OutOfRange {
                operation_title: title,
                message: format!("The twin allows {min} to {max}."),
            }
        }
        Err(e) => {
            return Outcome::Unavailable {
                operation_title: title,
                message: e.to_string(),
            }
        }
    };
    let readback = state
        .adaptation(&standin.controller, &standin.channel)
        .map(|a| a.value)
        .unwrap_or(current.value);
    Outcome::Plan {
        plan: Box::new(Plan {
            request_text: text.into(),
            operation_id: op.id.clone(),
            operation_title: title,
            verification: op.verification.clone(),
            needs_source: op.needs_source.clone(),
            synthetic: true,
            synthetic_note: standin.note.clone(),
            unit: op.value.unit.clone(),
            current: current.value,
            proposed,
            frames,
            predicted_response: predicted,
            readback,
            matched_prediction: readback == proposed,
            change,
            risk: op.risk.clone(),
            rollback: op.rollback.clone(),
            banner: REHEARSED_BANNER,
            real_car_frames_allowed: false,
            real_car_refusal: real_car_refusal(op),
        }),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::twin::Twin;

    fn cat() -> Catalogue {
        Catalogue::from_json(
            &std::fs::read_to_string(
                std::path::Path::new(env!("CARGO_MANIFEST_DIR"))
                    .join("../../../knowledge/catalogue/convenience.v1.json"),
            )
            .unwrap(),
        )
        .unwrap()
    }

    fn state() -> TwinState {
        TwinState::new(Twin::placeholder())
    }

    #[test]
    fn the_blink_request_runs_end_to_end_on_the_twin() {
        let mut s = state();
        let Outcome::Plan { plan } = rehearse(
            "Make the indicator blink five times instead of three",
            &cat(),
            &mut s,
        ) else {
            panic!("expected a plan");
        };
        assert_eq!((plan.current, plan.proposed, plan.readback), (3, 5, 5));
        assert!(plan.matched_prediction && plan.synthetic);
        assert_eq!(
            plan.banner,
            "Rehearsed on the twin. Nothing was sent to the car."
        );
        assert_eq!(plan.frames[1].payload_hex, "042EDEAD05AAAAAA");
        assert_eq!(plan.predicted_response.payload_hex, "036EDEADAAAAAAAA");
        assert!(
            plan.frames.iter().all(|f| f.can_id.is_none()),
            "no CAN ID is invented"
        );
        assert!(!plan.real_car_frames_allowed);
        assert!(plan.real_car_refusal.starts_with("Refused"));
        // The twin changed, and rolls back.
        assert_eq!(s.adaptation("SYN", "SYN-01").unwrap().value, 5);
        s.rollback_last().unwrap();
        assert_eq!(s.twin, Twin::placeholder());
    }

    #[test]
    fn a_request_with_no_match_makes_no_plan_and_changes_nothing() {
        for text in [
            "unlock all doors when I walk away",
            "turn the headlights on",
            "disable the speed limiter",
            "",
            "blink",
        ] {
            let mut s = state();
            let out = rehearse(text, &cat(), &mut s);
            assert!(matches!(out, Outcome::NoMatch { .. }), "{text:?} matched");
            assert_eq!(s.twin, Twin::placeholder());
            assert!(s.journal.is_empty());
        }
        let Outcome::NoMatch { message } = rehearse("open the sunroof", &cat(), &mut state())
        else {
            panic!()
        };
        assert_eq!(message, "Maya has no operation for that yet.");
    }

    #[test]
    fn a_match_without_a_value_or_out_of_range_makes_no_plan() {
        let mut s = state();
        assert!(matches!(
            rehearse("change the indicator blink count", &cat(), &mut s),
            Outcome::NeedsValue { .. }
        ));
        assert!(matches!(
            rehearse("make the indicator blink 9 times", &cat(), &mut s),
            Outcome::OutOfRange { .. }
        ));
        assert!(matches!(
            rehearse("make the indicator blink zero times", &cat(), &mut s),
            Outcome::OutOfRange { .. }
        ));
        assert_eq!(s.twin, Twin::placeholder());
    }

    #[test]
    fn old_values_in_the_request_are_not_the_proposed_value() {
        assert_eq!(
            requested_value("blink five times instead of three"),
            Some(5)
        );
        assert_eq!(requested_value("from 3 to 4 blinks"), Some(4));
        assert_eq!(requested_value("blink 2 times"), Some(2));
        assert_eq!(requested_value("blink more"), None);
    }

    #[test]
    fn the_unverified_entry_has_no_addressing_and_no_frames_for_a_real_car() {
        let c = cat();
        let op = &c.operations[0];
        assert_eq!(op.verification, "unverified");
        assert!(op.target.is_none() && op.needs_source.is_some());
        assert!(real_car_refusal(op).contains("cited source"));
    }

    #[test]
    fn the_catalogue_refuses_an_unverified_entry_with_addressing() {
        let bad = r#"{"schema_version":1,"operations":[{"id":"x","title":"x","verification":"unverified",
          "needs_source":"n","keywords":[["a"]],"value":{"unit":"u","min":1,"max":2},
          "target":{"controller":"09","channel":"c","encoding":"e","source":"s"},"standin":null,
          "risk":"r","rollback":"b"}]}"#;
        assert!(Catalogue::from_json(bad).is_err());
        let no_note = bad
            .replace(r#""needs_source":"n""#, r#""needs_source":null"#)
            .replace(
                r#""target":{"controller":"09","channel":"c","encoding":"e","source":"s"}"#,
                r#""target":null"#,
            );
        assert!(Catalogue::from_json(&no_note).is_err());
    }
}
