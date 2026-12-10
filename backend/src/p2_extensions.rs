use crate::{checked_add_i64, ApiError};
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum PartyRole {
    Leader,
    Member,
    Child,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum CrossScopeMode {
    Gift,
    LoanReceivable,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PartyMember {
    pub scope_id: String,
    pub role: PartyRole,
    pub approval_limit_minor: i64,
    pub consent_active: bool,
}

/// `W10-01` Shared Party scope governance
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PartyScope {
    pub party_id: String,
    pub members: BTreeMap<String, PartyMember>,
}

impl PartyScope {
    pub fn authorize_spend(&self, member_scope_id: &str, amount_minor: i64, leader_countersigned: bool) -> Result<(), ApiError> {
        let m = self.members.get(member_scope_id).ok_or_else(|| ApiError::forbidden("not a party member"))?;
        if !m.consent_active {
            return Err(ApiError::forbidden("member consent inactive"));
        }
        if m.role == PartyRole::Child && amount_minor > m.approval_limit_minor && !leader_countersigned {
            return Err(ApiError::unprocessable("PARTY_LIMIT_APPROVAL_REQUIRED", "child spend exceeds approval limit"));
        }
        Ok(())
    }

    pub fn validate_cross_scope_transfer(mode: CrossScopeMode, sender_consent: bool, receiver_consent: bool) -> Result<&'static str, ApiError> {
        if !sender_consent || !receiver_consent {
            return Err(ApiError::forbidden("cross-scope family transfer requires mutual consent"));
        }
        Ok(match mode {
            CrossScopeMode::Gift => "CROSS_SCOPE_EQUITY_GIFT",
            CrossScopeMode::LoanReceivable => "CROSS_SCOPE_RECEIVABLE_LIABILITY_PAIR",
        })
    }
}

/// `W10-02` Multi-currency FX lot accounting (realized vs dated unrealized subledger)
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FxLot {
    pub id: String,
    pub currency: String,
    pub remaining_foreign_minor: i64,
    pub remaining_base_idr_cost: i64,
}

impl FxLot {
    pub fn sell_fifo(&mut self, sell_foreign: i64, proceeds_idr: i64) -> Result<(i64, i64), ApiError> {
        if sell_foreign <= 0 || sell_foreign > self.remaining_foreign_minor {
            return Err(ApiError::unprocessable("FX_SELL_EXCEEDS_LOT", "insufficient FX balance"));
        }
        let cost = if sell_foreign == self.remaining_foreign_minor {
            self.remaining_base_idr_cost
        } else {
            ((self.remaining_base_idr_cost as i128 * sell_foreign as i128) / self.remaining_foreign_minor as i128) as i64
        };
        self.remaining_foreign_minor -= sell_foreign;
        self.remaining_base_idr_cost -= cost;
        let realized_pnl = proceeds_idr - cost;
        Ok((cost, realized_pnl))
    }
}

/// `W10-03` Deterministic non-P2W cosmetic crafting (no RNG loot boxes, no spendable IAP coin)
pub fn craft_deterministic_badge(milestone_tokens: &BTreeMap<String, i64>, recipe: &[(&str, i64)]) -> Result<String, ApiError> {
    for (req_token, qty) in recipe {
        let have = milestone_tokens.get(*req_token).copied().unwrap_or(0);
        if have < *qty {
            return Err(ApiError::unprocessable("CRAFT_MATERIALS_MISSING", format!("needs {qty} of {req_token}")));
        }
    }
    let _check = checked_add_i64(recipe.len() as i64, 1)?;
    Ok("CRAFTED_DETERMINISTIC_COZY_BANNER".to_string())
}
