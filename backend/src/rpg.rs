use crate::ApiError;
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, BTreeSet};

pub const RULE_VERSION: &str = "p0.d16.v1";
pub const WEEKLY_SELF_REPORT_XP_CAP: i64 = 30;

pub const SKILL_DOMAINS: [&str; 10] = [
    "CASHFLOW_AWARENESS",
    "BUDGET_ALLOCATION",
    "EMERGENCY_SHIELD",
    "DEBT_STEWARDSHIP",
    "BILL_PUNCTUALITY",
    "RECONCILIATION_CARE",
    "GOAL_PLANNING",
    "ASSET_STEWARDSHIP",
    "INCOME_STABILITY",
    "EMOTIONAL_RESILIENCE",
];

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum EvidenceKind {
    LedgerBacked,
    LearningPractice,
    SelfReport,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum QuestStatus {
    Suggested,
    Accepted,
    InProgress,
    EvidenceReview,
    Completed,
    Reflection,
    Skipped,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RewardEvent {
    pub id: String,
    pub grant_key: String,
    pub rule_version: String,
    pub evidence_source_id: String,
    pub action_type: String,
    pub window_key: String,
    pub evidence_kind: EvidenceKind,
    pub xp_delta: i64,
    pub reverses_event_id: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CosmeticUnlock {
    pub id: String,
    pub origin: String, // EARNED_XP | INDEPENDENT_PURCHASE
    pub required_level: i64,
    pub equipped: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RpgEngine {
    pub owner_scope_id: String,
    pub total_valid_xp: i64,
    pub level: i64,
    pub events: Vec<RewardEvent>,
    pub grant_keys: BTreeSet<String>,
    pub self_report_by_week: BTreeMap<String, i64>,
    pub rhythm_weeks: i64,
    pub grace_used_weeks: BTreeSet<String>,
    pub active_days_by_week: BTreeMap<String, BTreeSet<String>>,
    pub skill_points: BTreeMap<String, i64>,
    pub quests: BTreeMap<String, QuestStatus>,
    pub cosmetics: BTreeMap<String, CosmeticUnlock>,
    pub ui_notices: Vec<String>,
}

/// D16 prototype XP threshold formula (`OD-05d A` P0 baseline): level n->n+1 needs `100 + 25*(n-1)`.
pub fn level_for_xp(xp: i64) -> i64 {
    let mut rem = xp.max(0);
    let mut lvl = 1;
    loop {
        let req = 100 + 25 * (lvl - 1);
        if rem < req {
            return lvl;
        }
        rem -= req;
        lvl += 1;
    }
}

pub fn mastery_tier(points: i64) -> &'static str {
    match points {
        0..=49 => "EXPLORER",
        50..=149 => "PRACTITIONER",
        150..=299 => "BUILDER",
        300..=499 => "GUARDIAN",
        _ => "MASTER",
    }
}

impl RpgEngine {
    pub fn new(scope_id: &str) -> Self {
        let mut skill_points = BTreeMap::new();
        for d in SKILL_DOMAINS {
            skill_points.insert(d.to_string(), 0);
        }
        Self {
            owner_scope_id: scope_id.to_string(),
            total_valid_xp: 0,
            level: 1,
            events: Vec::new(),
            grant_keys: BTreeSet::new(),
            self_report_by_week: BTreeMap::new(),
            rhythm_weeks: 0,
            grace_used_weeks: BTreeSet::new(),
            active_days_by_week: BTreeMap::new(),
            skill_points,
            quests: BTreeMap::new(),
            cosmetics: BTreeMap::new(),
            ui_notices: Vec::new(),
        }
    }

    pub fn grant_xp(
        &mut self,
        evidence_source_id: &str,
        action_type: &str,
        window_key: &str,
        evidence_kind: EvidenceKind,
        amount: i64,
        net_liability_delta_minor: i64,
    ) -> Result<Option<String>, ApiError> {
        if amount <= 0 {
            return Ok(None);
        }
        // Anti-farming guards (`FND-16`)
        if action_type == "BORROW" || action_type == "WEALTH_SIZE" || action_type == "RAW_DRAFT" || action_type == "TRANSFER_CHURN" {
            return Ok(None);
        }
        if action_type == "SHIELD_GROWTH" && net_liability_delta_minor > 0 {
            // Blocks borrow-to-Vault farming!
            return Ok(None);
        }
        if action_type == "DEBT_RECOVERY" && net_liability_delta_minor >= 0 {
            // Blocks refinancing churn with no real aggregate debt reduction!
            return Ok(None);
        }

        let grant_key = format!(
            "{}:{}:{}:{}:{}",
            self.owner_scope_id, RULE_VERSION, evidence_source_id, action_type, window_key
        );
        if self.grant_keys.contains(&grant_key) {
            return Ok(None); // Strictly idempotent
        }

        let mut granted = amount;
        if evidence_kind == EvidenceKind::SelfReport {
            let used = self.self_report_by_week.get(window_key).copied().unwrap_or(0);
            let avail = (WEEKLY_SELF_REPORT_XP_CAP - used).max(0);
            granted = granted.min(avail);
            if granted == 0 {
                return Ok(None);
            }
            self.self_report_by_week.insert(window_key.to_string(), used + granted);
        }

        let ev_id = format!("rw_{}", self.events.len() + 1);
        self.grant_keys.insert(grant_key.clone());
        self.events.push(RewardEvent {
            id: ev_id.clone(),
            grant_key,
            rule_version: RULE_VERSION.to_string(),
            evidence_source_id: evidence_source_id.to_string(),
            action_type: action_type.to_string(),
            window_key: window_key.to_string(),
            evidence_kind,
            xp_delta: granted,
            reverses_event_id: None,
        });
        self.total_valid_xp += granted;
        self.level = level_for_xp(self.total_valid_xp);
        Ok(Some(ev_id))
    }

    /// Append-only invalid XP reversal bounded by `revoked <= granted` (`D43` / `OD-05d Option A`).
    /// Never erases paid/independent items; unequips invalid earned items gracefully to free defaults.
    pub fn revoke_invalid_reward(&mut self, event_id: &str) -> Result<i64, ApiError> {
        let orig = self
            .events
            .iter()
            .find(|e| e.id == event_id)
            .ok_or_else(|| ApiError::bad_request("unknown reward event"))?
            .clone();
        if orig.xp_delta <= 0 {
            return Err(ApiError::bad_request("cannot reverse a negative event"));
        }
        let already_revoked: i64 = self
            .events
            .iter()
            .filter(|e| e.reverses_event_id.as_deref() == Some(event_id))
            .map(|e| -e.xp_delta)
            .sum();
        if already_revoked >= orig.xp_delta {
            return Ok(0); // Idempotent / bounded
        }
        let rev_amt = orig.xp_delta - already_revoked;
        let rev_id = format!("rw_rev_{}", self.events.len() + 1);
        self.events.push(RewardEvent {
            id: rev_id,
            grant_key: format!("REV:{}", orig.grant_key),
            rule_version: RULE_VERSION.to_string(),
            evidence_source_id: orig.evidence_source_id,
            action_type: orig.action_type,
            window_key: orig.window_key,
            evidence_kind: orig.evidence_kind,
            xp_delta: -rev_amt,
            reverses_event_id: Some(event_id.to_string()),
        });
        self.total_valid_xp = (self.total_valid_xp - rev_amt).max(0);
        // OD-05d Option A: deterministic level recomputation
        self.level = level_for_xp(self.total_valid_xp);
        for item in self.cosmetics.values_mut() {
            if item.origin == "EARNED_XP" && item.required_level > self.level && item.equipped {
                item.equipped = false;
                self.ui_notices.push(format!(
                    "Item '{}' kembali ke default gratis setelah koreksi XP historis.",
                    item.id
                ));
            }
        }
        Ok(rev_amt)
    }

    /// `OD-05b Option A` Life Rhythm: >=3 active days in week increments `rhythm_score_weeks`;
    /// 1 missed week uses grace without resetting total XP or punishing hardship.
    pub fn record_meaningful_day(&mut self, week_key: &str, day_yyyy_mm_dd: &str) {
        let entry = self
            .active_days_by_week
            .entry(week_key.to_string())
            .or_default();
        let prev_met = entry.len() >= 3;
        entry.insert(day_yyyy_mm_dd.to_string());
        if !prev_met && entry.len() >= 3 {
            self.rhythm_weeks += 1;
        }
    }

    pub fn close_week_with_hardship_or_grace(&mut self, week_key: &str, missed: bool) {
        if missed && self.active_days_by_week.get(week_key).map(|s| s.len()).unwrap_or(0) < 3 {
            self.grace_used_weeks.insert(week_key.to_string());
            // Hardship/missed week NEVER reduces valid XP or level!
        }
    }

    pub fn advance_quest(&mut self, quest_id: &str, next: QuestStatus) {
        self.quests.insert(quest_id.to_string(), next);
    }

    pub fn add_skill_mastery(&mut self, domain_id: &str, delta: i64) -> Result<&'static str, ApiError> {
        let cur = self
            .skill_points
            .get_mut(domain_id)
            .ok_or_else(|| ApiError::bad_request("unknown skill domain"))?;
        *cur += delta.max(0);
        Ok(mastery_tier(*cur))
    }
}
