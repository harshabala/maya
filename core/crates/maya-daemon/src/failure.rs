//! `failure.watch`: what Maya makes of the ways this car is known to fail (ADR-021).
//!
//! Read-only and deterministic. The three signals it watches must be asked for from the car,
//! which Maya does not do, so they have trips only in the synthetic demo or when the caller
//! supplies them. The coolant tank is what the owner wrote down.

use crate::insight::{parse_trips, state, working_json, DEMO_LABEL};
use maya_insight::failure::{
    drive, tank, time_left, watch, Course, Failure, Tank, TankCheck, Watch,
};
use serde_json::{json, Value};

/// Scores of the drills, made once and checked by a test, so nobody waits for them.
const DRILLS: &str = include_str!("drills.json");
const MAX_CHECKS: usize = 2_000;

fn key(failure: Failure) -> &'static str {
    match failure {
        Failure::GearboxPressure => "gearbox_pressure",
        Failure::ClutchWear => "clutch_wear",
        Failure::TimingChain => "timing_chain",
    }
}

fn demo_unit(failure: Failure) -> &'static str {
    match failure {
        Failure::GearboxPressure => "s",
        Failure::ClutchWear => "mm",
        Failure::TimingChain => "degrees",
    }
}

/// One failure well under way, and two that are not happening.
fn demo() -> (Vec<Watch>, Vec<TankCheck>) {
    let leak = Course {
        failure: Failure::GearboxPressure,
        onset: 120,
        life: 180,
        power: 1.4,
    };
    let checks = [71.0, 68.0, 70.0, 69.0, 72.0, 66.0, 70.0, 49.0]
        .into_iter()
        .zip(0u32..)
        .map(|(level, i)| TankCheck {
            day: i * 30,
            level,
            topped_up: false,
        })
        .collect();
    (watch(&drive(7, 240, 1.0, &[leak])), checks)
}

fn parse_checks(v: &Value) -> Result<Vec<TankCheck>, String> {
    let rows = v.as_array().ok_or("tank must be an array")?;
    if rows.len() > MAX_CHECKS {
        return Err(format!("at most {MAX_CHECKS} tank checks"));
    }
    let mut checks = rows
        .iter()
        .map(|row| {
            let day = row.get("day").and_then(Value::as_u64);
            let level = row.get("level").and_then(Value::as_f64);
            match (day.and_then(|d| u32::try_from(d).ok()), level) {
                (Some(day), Some(level)) if (0.0..=100.0).contains(&level) => Ok(TankCheck {
                    day,
                    level,
                    topped_up: row.get("topped_up").and_then(Value::as_bool) == Some(true),
                }),
                _ => Err("each tank check needs a day and a level from 0 to 100".to_string()),
            }
        })
        .collect::<Result<Vec<_>, _>>()?;
    checks.sort_by_key(|c| c.day);
    Ok(checks)
}

fn watch_json(w: &Watch, synthetic: bool) -> Value {
    // Where a real part gives up is not known, so only the made-up car has a time left.
    let left = synthetic
        .then(|| time_left(w, w.failure.synthetic_limit()))
        .flatten();
    let state = state(&w.trace, w.drift.as_ref());
    let unit = synthetic.then(|| demo_unit(w.failure));
    json!({
        "key": key(w.failure),
        "state": state,
        "trace": working_json(&w.trace, state, None, unit),
        "trips_left": left.map(|l| json!({ "low": l.low, "high": l.high })),
    })
}

/// `params`: `{ "demo": true }`, or any of `{ "trips": [...], "tank": [{ "day", "level", "topped_up" }] }`.
pub fn find(params: &Value) -> Result<Value, String> {
    let synthetic = params.get("demo").and_then(Value::as_bool).unwrap_or(false);
    let (watches, checks) = if synthetic {
        demo()
    } else {
        (
            match params.get("trips") {
                Some(t) => watch(&parse_trips(t)?),
                None => Vec::new(),
            },
            match params.get("tank") {
                Some(t) => parse_checks(t)?,
                None => Vec::new(),
            },
        )
    };
    let drills: Value = serde_json::from_str(DRILLS).map_err(|e| e.to_string())?;
    Ok(json!({
        "synthetic": synthetic,
        "source_label": if synthetic { DEMO_LABEL } else { "Trips and tank checks supplied by the caller." },
        "watches": watches.iter().map(|w| watch_json(w, synthetic)).collect::<Vec<_>>(),
        "tank": {
            "state": (!checks.is_empty()).then(|| match tank(&checks) {
                Tank::Learning => "learning",
                Tank::Steady => "steady",
                Tank::LookAgain => "watch",
                Tank::Losing => "confirmed",
            }),
            "checks": checks.iter().map(|c| json!({
                "day": c.day, "level": c.level, "topped_up": c.topped_up,
            })).collect::<Vec<_>>(),
        },
        "drills": drills,
    }))
}

#[cfg(test)]
mod tests {
    use super::*;
    use maya_insight::failure::{drill, healthy, tank_drill, tank_healthy, Healthy, Score, Start};

    #[test]
    fn the_demo_shows_a_failure_under_way_beside_quiet_ones() {
        let v = find(&json!({"demo": true})).unwrap();
        assert_eq!(v["synthetic"], true);
        assert!(v["source_label"].as_str().unwrap().starts_with("Demo data"));
        let w = v["watches"].as_array().unwrap();
        let states: Vec<&str> = w.iter().map(|w| w["state"].as_str().unwrap()).collect();
        assert_eq!(states, ["confirmed", "steady", "steady"]);
        // The made-up breakdown is on trip 300 and the demo stops at trip 240.
        assert!(w[0]["trips_left"]["low"].as_u64().unwrap() <= 60);
        assert!(w[0]["trips_left"]["high"].as_u64().unwrap() >= 60);
        assert!(w[1]["trips_left"].is_null());
        assert_eq!(v["tank"]["state"], "watch");
    }

    #[test]
    fn supplied_trips_never_get_a_made_up_time_left() {
        let course = Course {
            failure: Failure::ClutchWear,
            onset: 60,
            life: 160,
            power: 1.0,
        };
        let trips: Vec<Value> = drive(1, 200, 1.0, &[course])
            .iter()
            .map(|t| json!({"id": t.id, "metrics": t.metrics}))
            .collect();
        let v = find(&json!({ "trips": trips })).unwrap();
        let clutch = &v["watches"][1];
        assert_eq!(clutch["state"], "confirmed");
        assert!(clutch["trips_left"].is_null());
        assert!(clutch["trace"]["unit"].is_null());
    }

    #[test]
    fn with_nothing_to_go_on_it_says_nothing() {
        let v = find(&json!({})).unwrap();
        assert!(v["watches"].as_array().unwrap().is_empty());
        assert!(v["tank"]["state"].is_null());
        for bad in [
            json!({"tank": 1}),
            json!({"tank": [{"day": 1, "level": 140}]}),
        ] {
            assert!(find(&bad).is_err());
        }
    }

    fn score_json(s: &Score) -> Value {
        json!({ "runs": s.runs, "caught": s.caught, "notice": s.notice, "notice_poor": s.notice_poor })
    }

    fn healthy_json(h: &Healthy) -> Value {
        json!({ "cars": h.cars, "alarmed": h.alarmed })
    }

    fn run_drills() -> Value {
        let score = |start| -> Value {
            Failure::ALL
                .iter()
                .map(|f| (key(*f).to_string(), score_json(&drill(*f, 200, 1.0, start))))
                .collect::<serde_json::Map<_, _>>()
                .into()
        };
        json!({
            "failures": score(Start::Later),
            "already_worn": score(Start::Already),
            "healthy": healthy_json(&healthy(400, 1.0)),
            "tank": score_json(&tank_drill(400, 30)),
            "tank_healthy": healthy_json(&tank_healthy(400, 30)),
        })
    }

    /// Fails if a change makes Maya slower to notice, blinder or jumpier, or if the shown
    /// scores are out of date. `MAYA_WRITE_DRILLS=1` writes them again.
    #[test]
    fn the_shown_scores_are_what_the_drills_give() {
        let now = run_drills();
        if std::env::var_os("MAYA_WRITE_DRILLS").is_some() {
            let path = concat!(env!("CARGO_MANIFEST_DIR"), "/src/drills.json");
            let text = serde_json::to_string_pretty(&now).unwrap() + "\n";
            std::fs::write(path, text).unwrap();
            return;
        }
        fn close(at: &str, a: &Value, b: &Value) {
            match (a, b) {
                (Value::Object(a), Value::Object(b)) => {
                    assert!(a.keys().eq(b.keys()), "{at}");
                    for (k, v) in a {
                        close(&format!("{at}.{k}"), v, &b[k]);
                    }
                }
                // Rounding differs a little between machines, which can tip a run or two.
                _ => {
                    let (a, b) = (a.as_f64().unwrap(), b.as_f64().unwrap());
                    assert!((a - b).abs() <= 2.0, "{at}: {a} shown, {b} now");
                }
            }
        }
        close("drills", &serde_json::from_str(DRILLS).unwrap(), &now);
    }
}
