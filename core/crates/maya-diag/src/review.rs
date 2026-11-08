//! Independent AI cross-validation (ADR-015 C10): the deterministic comparator.
//!
//! Reviewers (Claude and Gemini, by owner decision) each read the same frozen bundle
//! and return a structured verdict. This module decides, without any model in the loop,
//! whether those verdicts allow the plan to be *shown to the owner*. It cannot approve
//! anything: the best outcome is `EligibleForOwner`, and the owner's approval of the
//! exact plan hash is still required. A verdict has no field that could change the
//! plan, lower its risk or skip a step, so reviewers can only subtract.

use std::collections::BTreeMap;

use sha2::{Digest, Sha256};

/// One piece of evidence a reviewer may cite: a pre-read value, the ECU identity,
/// the recipe, the computed diff, a source document.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct BundleItem {
    pub id: String,
    pub kind: String,
    pub content: String,
}

/// The frozen input every reviewer sees. Its hash binds each verdict to it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ReviewBundle {
    pub plan_id: String,
    pub operation: String,
    items: BTreeMap<String, BundleItem>,
}

impl ReviewBundle {
    /// Item IDs must be unique; a duplicate is rejected rather than silently replaced.
    pub fn new(plan_id: &str, operation: &str, items: Vec<BundleItem>) -> Result<Self, String> {
        let mut map = BTreeMap::new();
        for item in items {
            if map.insert(item.id.clone(), item.clone()).is_some() {
                return Err(format!("duplicate bundle item {}", item.id));
            }
        }
        Ok(Self {
            plan_id: plan_id.into(),
            operation: operation.into(),
            items: map,
        })
    }

    pub fn contains(&self, id: &str) -> bool {
        self.items.contains_key(id)
    }

    pub fn items(&self) -> impl DoubleEndedIterator<Item = &BundleItem> {
        self.items.values()
    }

    /// Canonical SHA-256: length-prefixed fields, items in ID order. Insertion order
    /// does not matter; any change to any byte does.
    pub fn hash_hex(&self) -> String {
        let mut h = Sha256::new();
        let mut field = |s: &str| {
            h.update((s.len() as u64).to_be_bytes());
            h.update(s.as_bytes());
        };
        field("maya.review_bundle.v1");
        field(&self.plan_id);
        field(&self.operation);
        for item in self.items.values() {
            field(&item.id);
            field(&item.kind);
            field(&item.content);
        }
        h.finalize().iter().map(|b| format!("{b:02x}")).collect()
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Vote {
    Approve,
    Block,
    Unsure,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Claim {
    pub text: String,
    /// Bundle item IDs this claim rests on.
    pub cites: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Verdict {
    /// Model identifier, for the evidence log.
    pub reviewer: String,
    /// Who made the model. Independence is judged by vendor.
    pub vendor: String,
    /// The bundle hash the reviewer says it read.
    pub bundle_hash: String,
    pub vote: Vote,
    pub claims: Vec<Claim>,
}

/// Who must review. Owner decision 2026-11-08: Claude (Anthropic) and Gemini (Google).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ReviewPolicy {
    pub required_vendors: Vec<String>,
}

impl Default for ReviewPolicy {
    fn default() -> Self {
        Self {
            required_vendors: vec!["anthropic".into(), "google".into()],
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Reason {
    /// The deterministic checks (catalogue, policy, preconditions, simulator) did not
    /// pass, so the reviewers were not consulted.
    DeterministicChecksFailed,
    MissingReviewer {
        vendor: String,
    },
    DuplicateVendor {
        vendor: String,
    },
    UnexpectedReviewer {
        vendor: String,
    },
    /// The verdict is about a different (stale or altered) bundle.
    WrongBundle {
        reviewer: String,
    },
    Blocked {
        reviewer: String,
    },
    Unsure {
        reviewer: String,
    },
    /// An approval with nothing to back it is treated as unsure.
    NoClaims {
        reviewer: String,
    },
    UncitedClaim {
        reviewer: String,
        claim: usize,
    },
    UnknownCitation {
        reviewer: String,
        claim: usize,
        cite: String,
    },
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ReviewOutcome {
    /// Every rule passed. The plan may be *shown* to the owner, who still approves it.
    EligibleForOwner,
    /// One or more reasons, all of them listed. Nothing proceeds.
    Blocked(Vec<Reason>),
}

/// Judges the verdicts. Every reason found is reported, not just the first.
pub fn compare(
    bundle: &ReviewBundle,
    deterministic_checks_passed: bool,
    verdicts: &[Verdict],
    policy: &ReviewPolicy,
) -> ReviewOutcome {
    if !deterministic_checks_passed {
        return ReviewOutcome::Blocked(vec![Reason::DeterministicChecksFailed]);
    }
    let expected_hash = bundle.hash_hex();
    let mut reasons = Vec::new();

    for vendor in &policy.required_vendors {
        match verdicts
            .iter()
            .filter(|v| v.vendor.eq_ignore_ascii_case(vendor))
            .count()
        {
            0 => reasons.push(Reason::MissingReviewer {
                vendor: vendor.clone(),
            }),
            1 => {}
            _ => reasons.push(Reason::DuplicateVendor {
                vendor: vendor.clone(),
            }),
        }
    }

    for v in verdicts {
        let reviewer = v.reviewer.clone();
        if !policy
            .required_vendors
            .iter()
            .any(|r| r.eq_ignore_ascii_case(&v.vendor))
        {
            reasons.push(Reason::UnexpectedReviewer {
                vendor: v.vendor.clone(),
            });
            continue;
        }
        if !v.bundle_hash.eq_ignore_ascii_case(&expected_hash) {
            reasons.push(Reason::WrongBundle { reviewer });
            continue;
        }
        match v.vote {
            Vote::Block => reasons.push(Reason::Blocked {
                reviewer: reviewer.clone(),
            }),
            Vote::Unsure => reasons.push(Reason::Unsure {
                reviewer: reviewer.clone(),
            }),
            Vote::Approve if v.claims.is_empty() => reasons.push(Reason::NoClaims {
                reviewer: reviewer.clone(),
            }),
            Vote::Approve => {}
        }
        for (index, claim) in v.claims.iter().enumerate() {
            if claim.cites.is_empty() {
                reasons.push(Reason::UncitedClaim {
                    reviewer: reviewer.clone(),
                    claim: index,
                });
            }
            for cite in &claim.cites {
                if !bundle.contains(cite) {
                    reasons.push(Reason::UnknownCitation {
                        reviewer: reviewer.clone(),
                        claim: index,
                        cite: cite.clone(),
                    });
                }
            }
        }
    }

    if reasons.is_empty() {
        ReviewOutcome::EligibleForOwner
    } else {
        ReviewOutcome::Blocked(reasons)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn bundle() -> ReviewBundle {
        ReviewBundle::new(
            "plan-1",
            "comfort.coming_home_lights",
            vec![
                BundleItem {
                    id: "identity".into(),
                    kind: "ecu_identity".into(),
                    content: "09 5Q0937084 SW 0410".into(),
                },
                BundleItem {
                    id: "pre_read".into(),
                    kind: "pre_read".into(),
                    content: "byte 3 = 0x00".into(),
                },
                BundleItem {
                    id: "diff".into(),
                    kind: "diff".into(),
                    content: "byte 3: 0x00 -> 0x04".into(),
                },
            ],
        )
        .unwrap()
    }

    fn approve(vendor: &str, b: &ReviewBundle) -> Verdict {
        Verdict {
            reviewer: format!("{vendor}-model"),
            vendor: vendor.into(),
            bundle_hash: b.hash_hex(),
            vote: Vote::Approve,
            claims: vec![Claim {
                text: "The diff changes one comfort byte on the identified module".into(),
                cites: vec!["identity".into(), "diff".into()],
            }],
        }
    }

    fn blocked(outcome: ReviewOutcome) -> Vec<Reason> {
        match outcome {
            ReviewOutcome::Blocked(r) => r,
            ReviewOutcome::EligibleForOwner => panic!("expected a block"),
        }
    }

    #[test]
    fn unanimous_cited_approval_is_only_eligible_for_the_owner() {
        let b = bundle();
        let v = [approve("anthropic", &b), approve("google", &b)];
        assert_eq!(
            compare(&b, true, &v, &ReviewPolicy::default()),
            ReviewOutcome::EligibleForOwner
        );
    }

    #[test]
    fn failed_deterministic_checks_mean_the_ai_is_not_even_asked() {
        let b = bundle();
        let v = [approve("anthropic", &b), approve("google", &b)];
        assert_eq!(
            blocked(compare(&b, false, &v, &ReviewPolicy::default())),
            vec![Reason::DeterministicChecksFailed]
        );
    }

    #[test]
    fn any_block_or_unsure_blocks() {
        let b = bundle();
        let mut g = approve("google", &b);
        g.vote = Vote::Block;
        assert!(blocked(compare(
            &b,
            true,
            &[approve("anthropic", &b), g.clone()],
            &ReviewPolicy::default()
        ))
        .contains(&Reason::Blocked {
            reviewer: "google-model".into()
        }));
        g.vote = Vote::Unsure;
        assert!(blocked(compare(
            &b,
            true,
            &[approve("anthropic", &b), g],
            &ReviewPolicy::default()
        ))
        .contains(&Reason::Unsure {
            reviewer: "google-model".into()
        }));
    }

    #[test]
    fn a_missing_or_doubled_vendor_blocks() {
        let b = bundle();
        let r = blocked(compare(
            &b,
            true,
            &[approve("anthropic", &b)],
            &ReviewPolicy::default(),
        ));
        assert_eq!(
            r,
            vec![Reason::MissingReviewer {
                vendor: "google".into()
            }]
        );
        // Two Claude models are not independent: Google is missing and Anthropic is doubled.
        let r = blocked(compare(
            &b,
            true,
            &[approve("anthropic", &b), approve("Anthropic", &b)],
            &ReviewPolicy::default(),
        ));
        assert!(r.contains(&Reason::MissingReviewer {
            vendor: "google".into()
        }));
        assert!(r.contains(&Reason::DuplicateVendor {
            vendor: "anthropic".into()
        }));
    }

    #[test]
    fn an_unexpected_reviewer_blocks_rather_than_counts() {
        let b = bundle();
        let r = blocked(compare(
            &b,
            true,
            &[
                approve("anthropic", &b),
                approve("google", &b),
                approve("openai", &b),
            ],
            &ReviewPolicy::default(),
        ));
        assert_eq!(
            r,
            vec![Reason::UnexpectedReviewer {
                vendor: "openai".into()
            }]
        );
    }

    #[test]
    fn a_verdict_about_another_bundle_does_not_count() {
        let b = bundle();
        let source = bundle();
        let mut items: Vec<BundleItem> = source.items().cloned().collect();
        items[1].content = "byte 3 = 0x04".into();
        let altered = ReviewBundle::new(&source.plan_id, &source.operation, items).unwrap();
        let stale = approve("google", &altered);
        let r = blocked(compare(
            &b,
            true,
            &[approve("anthropic", &b), stale],
            &ReviewPolicy::default(),
        ));
        assert_eq!(
            r,
            vec![Reason::WrongBundle {
                reviewer: "google-model".into()
            }]
        );
    }

    #[test]
    fn approvals_must_be_backed_by_real_citations() {
        let b = bundle();
        let mut empty = approve("google", &b);
        empty.claims.clear();
        assert!(blocked(compare(
            &b,
            true,
            &[approve("anthropic", &b), empty],
            &ReviewPolicy::default()
        ))
        .contains(&Reason::NoClaims {
            reviewer: "google-model".into()
        }));

        let mut uncited = approve("google", &b);
        uncited.claims[0].cites.clear();
        assert!(blocked(compare(
            &b,
            true,
            &[approve("anthropic", &b), uncited],
            &ReviewPolicy::default()
        ))
        .contains(&Reason::UncitedClaim {
            reviewer: "google-model".into(),
            claim: 0
        }));

        let mut invented = approve("google", &b);
        invented.claims[0].cites.push("forum_post".into());
        assert!(blocked(compare(
            &b,
            true,
            &[approve("anthropic", &b), invented],
            &ReviewPolicy::default()
        ))
        .contains(&Reason::UnknownCitation {
            reviewer: "google-model".into(),
            claim: 0,
            cite: "forum_post".into()
        }));
    }

    #[test]
    fn the_hash_ignores_order_but_not_content() {
        let a = bundle();
        let reversed = ReviewBundle::new(
            "plan-1",
            "comfort.coming_home_lights",
            a.items().cloned().rev().collect(),
        )
        .unwrap();
        assert_eq!(a.hash_hex(), reversed.hash_hex());
        let other_plan = ReviewBundle::new(
            "plan-2",
            "comfort.coming_home_lights",
            a.items().cloned().collect(),
        )
        .unwrap();
        assert_ne!(a.hash_hex(), other_plan.hash_hex());
        // Length prefixes stop field-boundary tricks: "ab"+"c" must differ from "a"+"bc".
        let x = ReviewBundle::new("ab", "c", vec![]).unwrap();
        let y = ReviewBundle::new("a", "bc", vec![]).unwrap();
        assert_ne!(x.hash_hex(), y.hash_hex());
    }

    #[test]
    fn duplicate_bundle_items_are_rejected() {
        let item = BundleItem {
            id: "x".into(),
            kind: "k".into(),
            content: "1".into(),
        };
        assert!(ReviewBundle::new("p", "o", vec![item.clone(), item]).is_err());
    }

    #[test]
    fn every_reason_is_reported_not_just_the_first() {
        let b = bundle();
        let mut g = approve("google", &b);
        g.vote = Vote::Unsure;
        g.claims[0].cites = vec!["nowhere".into()];
        let r = blocked(compare(&b, true, &[g], &ReviewPolicy::default()));
        assert_eq!(r.len(), 3, "{r:?}");
    }
}
