use crate::{checked_add_i64, checked_sub_i64, ApiError};
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, BTreeSet};

pub const DEFICIT_ID: &str = "@UNFUNDED_DEFICIT";
pub const UNALLOCATED_ID: &str = "UNALLOCATED";
pub const UNCLASSIFIED_REVIEW_ID: &str = "UNCLASSIFIED_REVIEW";

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum AccountClass {
    OnBudgetLiquid,
    Restricted,
    OffBudget,
    Liability,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum AccountSubtype {
    Bank,
    Ewallet,
    Cash,
    CreditCard,
    Paylater,
    Loan,
    Overdraft,
    RestrictedCash,
    Asset,
    Receivable,
    IssuerCredit,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum PocketType {
    Operational,
    Bills,
    Vault,
    Investment,
    Unallocated,
    Goal,
    CcPaymentReserve,
    OverdraftReserve,
    UnclassifiedReview,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum CycleType {
    AnchorPayday,
    FixedHorizon,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum CycleStatus {
    Draft,
    Active,
    DueToday,
    Overtime,
    Closed,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum ValuationStatus {
    Known,
    Unknown,
    Stale,
    Retired,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum Direction {
    Debit,
    Credit,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct LedgerLeg {
    pub ref_type: String,
    pub ref_id: String,
    pub direction: Direction,
    pub amount_minor: i64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PocketDelta {
    pub target_id: String,
    pub delta_minor: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AccountState {
    pub id: String,
    pub class: AccountClass,
    pub subtype: AccountSubtype,
    pub currency: String,
    pub balance_minor: i64,          // for liability: principal
    pub accrued_interest_minor: i64, // F40 / F01c split
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PocketState {
    pub id: String,
    pub kind: PocketType,
    pub pool_group: String,
    pub linked_account_id: Option<String>,
    pub balance_minor: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AssetState {
    pub id: String,
    pub asset_type: String,
    pub remaining_cost_minor: i64,
    pub initial_qty_units: i64,
    pub remaining_qty_units: i64,
    pub valuation_minor: Option<i64>,
    pub valuation_status: ValuationStatus,
    pub latest_valuation_at: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ReceivableState {
    pub id: String,
    pub source_pocket_id: String,
    pub principal_minor: i64,
    pub remaining_minor: i64,
    pub written_off_minor: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CommitmentState {
    pub id: String,
    pub title: String,
    pub amount_minor: i64,
    pub paid_minor: i64,
    pub funded_minor: i64,
    pub due_date: String,
}

impl CommitmentState {
    pub fn settlement_status(&self) -> &'static str {
        if self.paid_minor == 0 {
            "UNPAID"
        } else if self.paid_minor < self.amount_minor {
            "PARTIAL"
        } else {
            "PAID"
        }
    }
    pub fn funding_status(&self) -> &'static str {
        if self.funded_minor == 0 {
            "UNFUNDED"
        } else if self.funded_minor < self.amount_minor {
            "PARTIALLY_FUNDED"
        } else {
            "FUNDED"
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct GoalState {
    pub id: String,
    pub title: String,
    pub pocket_id: String,
    pub target_minor: i64,
    pub status: String, // ACTIVE, PAUSED, COMPLETED, CANCELLED
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct RecoveryEventRecord {
    pub subtype: String, // OPERATIONAL_HP_DEPLETED | LIQUIDITY_ALLOCATION_DEFICIT
    pub pool_id: Option<String>,
    pub amount_minor: i64,
    pub status: String, // OPEN | RESOLVED
    pub trigger_tx_ids: Vec<String>,
    pub recovery_tx_ids: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PendingHold {
    pub id: String,
    pub pool_id: String,
    pub amount_minor: i64,
    pub active: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CycleState {
    pub id: String,
    pub cycle_type: CycleType,
    pub status: CycleStatus,
    pub start_date: String,
    pub target_end_date: String,
    pub disciplined_quota_minor: Option<i64>,
    pub carry_forward_minor: i64,
    pub committed_ledger_version: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PostedTx {
    pub tx_id: String,
    pub cycle_id: String,
    pub tx_type: String,
    pub idempotency_key: String,
    pub payload_hash: String,
    pub effective_at: String,
    pub recorded_at: String,
    pub ledger_version: i64,
    pub prior_cycle_tag: Option<String>,
    pub dr_cr: Vec<LedgerLeg>,
    pub pocket_deltas: Vec<PocketDelta>,
    pub refundable_remaining_minor: i64,
    pub unreclassified_minor: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ScopeLedger {
    pub owner_scope_id: String,
    pub base_currency: String,
    pub timezone_iana: String,
    pub pending_timezone: Option<String>,
    pub default_friction_pocket_id: String,
    pub payday_deficit_recovery_opt_in: bool,
    pub ledger_version: i64,
    pub feed_sequence: i64,
    pub accounts: BTreeMap<String, AccountState>,
    pub pockets: BTreeMap<String, PocketState>,
    pub unfunded_deficit_minor: i64,
    pub assets: BTreeMap<String, AssetState>,
    pub receivables: BTreeMap<String, ReceivableState>,
    pub issuer_credits: BTreeMap<String, i64>,
    pub commitments: BTreeMap<String, CommitmentState>,
    pub goals: BTreeMap<String, GoalState>,
    pub pending_holds: Vec<PendingHold>,
    pub recovery_events: Vec<RecoveryEventRecord>,
    pub inbox_needs_reconciliation: Vec<String>,
    pub pending_corrections: Vec<String>,
    pub active_cycle: CycleState,
    pub closed_cycles: Vec<CycleState>,
    pub transactions: BTreeMap<String, PostedTx>,
    pub idempotency_index: BTreeMap<String, (String, String, u16)>, // key -> (payload_hash, tx_id, http_status)
    pub opening_cash_committed: bool,
    pub xp_ineligible_tx_ids: BTreeSet<String>,
}

impl ScopeLedger {
    pub fn new(scope_id: &str, start_date: &str, end_date: &str, cycle_type: CycleType) -> Self {
        let mut pockets = BTreeMap::new();
        for (id, kind) in [
            ("OPERATIONAL", PocketType::Operational),
            ("BILLS", PocketType::Bills),
            ("VAULT", PocketType::Vault),
            ("INVESTMENT", PocketType::Investment),
            (UNALLOCATED_ID, PocketType::Unallocated),
            (UNCLASSIFIED_REVIEW_ID, PocketType::UnclassifiedReview),
        ] {
            pockets.insert(
                id.to_string(),
                PocketState {
                    id: id.to_string(),
                    kind,
                    pool_group: "DEFAULT".to_string(),
                    linked_account_id: None,
                    balance_minor: 0,
                },
            );
        }
        Self {
            owner_scope_id: scope_id.to_string(),
            base_currency: "IDR".to_string(),
            timezone_iana: "Asia/Jakarta".to_string(),
            pending_timezone: None,
            default_friction_pocket_id: "OPERATIONAL".to_string(),
            payday_deficit_recovery_opt_in: false,
            ledger_version: 0,
            feed_sequence: 0,
            accounts: BTreeMap::new(),
            pockets,
            unfunded_deficit_minor: 0,
            assets: BTreeMap::new(),
            receivables: BTreeMap::new(),
            issuer_credits: BTreeMap::new(),
            commitments: BTreeMap::new(),
            goals: BTreeMap::new(),
            pending_holds: Vec::new(),
            recovery_events: Vec::new(),
            inbox_needs_reconciliation: Vec::new(),
            pending_corrections: Vec::new(),
            active_cycle: CycleState {
                id: "cyc_1".to_string(),
                cycle_type,
                status: CycleStatus::Active,
                start_date: start_date.to_string(),
                target_end_date: end_date.to_string(),
                disciplined_quota_minor: None,
                carry_forward_minor: 0,
                committed_ledger_version: 0,
            },
            closed_cycles: Vec::new(),
            transactions: BTreeMap::new(),
            idempotency_index: BTreeMap::new(),
            opening_cash_committed: false,
            xp_ineligible_tx_ids: BTreeSet::new(),
        }
    }

    pub fn add_account(&mut self, id: &str, class: AccountClass, subtype: AccountSubtype) {
        self.accounts.insert(
            id.to_string(),
            AccountState {
                id: id.to_string(),
                class,
                subtype,
                currency: self.base_currency.clone(),
                balance_minor: 0,
                accrued_interest_minor: 0,
            },
        );
        if subtype == AccountSubtype::CreditCard {
            let reserve_id = format!("CC_RESERVE:{id}");
            self.pockets.entry(reserve_id.clone()).or_insert(PocketState {
                id: reserve_id,
                kind: PocketType::CcPaymentReserve,
                pool_group: "RESERVE".to_string(),
                linked_account_id: Some(id.to_string()),
                balance_minor: 0,
            });
        }
    }

    pub fn add_pocket(&mut self, id: &str, kind: PocketType, pool_group: &str) {
        self.pockets.insert(
            id.to_string(),
            PocketState {
                id: id.to_string(),
                kind,
                pool_group: pool_group.to_string(),
                linked_account_id: None,
                balance_minor: 0,
            },
        );
    }

    pub fn liquid_total(&self) -> Result<i64, ApiError> {
        let mut sum: i128 = 0;
        for a in self.accounts.values() {
            if a.class == AccountClass::OnBudgetLiquid {
                sum += a.balance_minor as i128;
            }
        }
        i64::try_from(sum).map_err(|_| ApiError::unprocessable("ERR_OVERFLOW_I64", "liquid overflow"))
    }

    pub fn total_pockets_nominal(&self) -> Result<i64, ApiError> {
        let mut sum: i128 = 0;
        for p in self.pockets.values() {
            sum += p.balance_minor as i128;
        }
        i64::try_from(sum).map_err(|_| ApiError::unprocessable("ERR_OVERFLOW_I64", "pocket overflow"))
    }

    pub fn unfunded_cc_debt(&self) -> i64 {
        let mut total: i128 = 0;
        for acc in self.accounts.values() {
            if acc.subtype == AccountSubtype::CreditCard {
                let r_id = format!("CC_RESERVE:{}", acc.id);
                let r_c = self.pockets.get(&r_id).map(|p| p.balance_minor).unwrap_or(0);
                let gap = (acc.balance_minor as i128) - (r_c as i128);
                if gap > 0 {
                    total += gap;
                }
            }
        }
        total as i64
    }

    pub fn net_worth(&self) -> (Option<i64>, bool) {
        let l = self.liquid_total().unwrap_or(0) as i128;
        let mut assets_val: i128 = 0;
        let mut complete = true;
        for ast in self.assets.values() {
            if ast.remaining_qty_units == 0 {
                continue;
            }
            match ast.valuation_minor {
                Some(v) => assets_val += v as i128,
                None => complete = false,
            }
        }
        let rec: i128 = self.receivables.values().map(|r| r.remaining_minor as i128).sum();
        let ic: i128 = self.issuer_credits.values().map(|&v| v as i128).sum();
        let liab: i128 = self
            .accounts
            .values()
            .filter(|a| a.class == AccountClass::Liability)
            .map(|a| (a.balance_minor as i128) + (a.accrued_interest_minor as i128))
            .sum();
        let nw = i64::try_from(l + assets_val + rec + ic - liab).ok();
        (nw, complete)
    }

    /// Liquid Shield (`Vault` inside `L`) vs Illiquid Emergency Reserve (off-budget valuations)
    pub fn shield_breakdown(&self) -> (i64, i64) {
        let liquid_shield = self
            .pockets
            .values()
            .filter(|p| p.kind == PocketType::Vault)
            .map(|p| p.balance_minor)
            .sum();
        let illiquid_reserve = self
            .assets
            .values()
            .filter(|a| a.remaining_qty_units > 0 && a.valuation_status == ValuationStatus::Known)
            .filter_map(|a| a.valuation_minor)
            .sum();
        (liquid_shield, illiquid_reserve)
    }

    /// `CP02` conservative effective capacity per pool: max(0, max(0, P_i + D) - holds_i) <= P_i
    pub fn effective_pool_hp(&self, pool_group: &str) -> i64 {
        let p_i: i128 = self
            .pockets
            .values()
            .filter(|p| p.kind == PocketType::Operational && p.pool_group == pool_group)
            .map(|p| p.balance_minor as i128)
            .sum();
        let holds: i128 = self
            .pending_holds
            .iter()
            .filter(|h| h.active && h.pool_id == pool_group)
            .map(|h| h.amount_minor as i128)
            .sum();
        let after_d = (p_i + self.unfunded_deficit_minor as i128).max(0);
        let cap = (after_d - holds).max(0).min(p_i.max(0));
        cap as i64
    }

    /// Timeline & Survival Horizon (`OD-05` / `FND-15` vs legacy `engine.py:148`).
    pub fn cycle_horizon(&self, as_of_yyyy_mm_dd: &str) -> Result<(CycleStatus, i64, i64, i64), ApiError> {
        let as_of = parse_yyyymmdd(as_of_yyyy_mm_dd)?;
        let end = parse_yyyymmdd(&self.active_cycle.target_end_date)?;
        let diff = days_between(as_of, end); // positive if as_of < end
        let hp = self.effective_pool_hp("DEFAULT");
        match self.active_cycle.cycle_type {
            CycleType::AnchorPayday => {
                if as_of == end {
                    Ok((CycleStatus::DueToday, 0, hp, 1))
                } else if as_of > end {
                    let ot = days_between(end, as_of);
                    Ok((CycleStatus::Overtime, ot, hp, 1))
                } else {
                    Ok((CycleStatus::Active, 0, hp / diff.max(1), diff.max(1)))
                }
            }
            CycleType::FixedHorizon => {
                if as_of > end {
                    let ot = days_between(end, as_of);
                    Ok((CycleStatus::Overtime, ot, hp, 0))
                } else {
                    let rem_days = diff + 1; // Explicit WP0 inclusive delta vs engine.py:148
                    Ok((CycleStatus::Active, 0, hp / rem_days.max(1), rem_days))
                }
            }
        }
    }

    pub fn assert_invariants(&self) -> Result<(), ApiError> {
        let l = self.liquid_total()? as i128;
        let p = self.total_pockets_nominal()? as i128;
        let d = self.unfunded_deficit_minor as i128;
        if l != p + d {
            return Err(ApiError::unprocessable(
                "INVARIANT_LIQUIDITY",
                format!("L ({l}) != P ({p}) + D ({d})"),
            ));
        }
        if d > 0 {
            return Err(ApiError::unprocessable("INVARIANT_DEFICIT", "D > 0 forbidden"));
        }
        for pk in self.pockets.values() {
            if pk.balance_minor < 0 {
                return Err(ApiError::unprocessable(
                    "INVARIANT_NEGATIVE_POCKET",
                    format!("Pocket {} < 0 ({})", pk.id, pk.balance_minor),
                ));
            }
        }
        if let Some(df) = self.pockets.get(&self.default_friction_pocket_id) {
            if matches!(
                df.kind,
                PocketType::Vault | PocketType::Bills | PocketType::CcPaymentReserve | PocketType::OverdraftReserve
            ) {
                return Err(ApiError::unprocessable(
                    "UNSAFE_FRICTION_POCKET",
                    "Default friction pocket cannot be Vault/Bills/Reserve",
                ));
            }
        }
        Ok(())
    }

    fn verify_and_record(
        &mut self,
        idem_key: &str,
        payload_hash: &str,
        tx_type: &str,
        effective_at: &str,
        dr_cr: Vec<LedgerLeg>,
        pocket_deltas: Vec<PocketDelta>,
        prior_cycle_tag: Option<String>,
        refundable_remaining_minor: i64,
        unreclassified_minor: i64,
    ) -> Result<(u16, String), ApiError> {
        // Check double-entry Dr == Cr via checked i128
        let mut dr_sum: i128 = 0;
        let mut cr_sum: i128 = 0;
        let mut liquid_delta: i128 = 0;
        for leg in &dr_cr {
            if leg.amount_minor <= 0 {
                return Err(ApiError::bad_request("journal leg amount must be > 0"));
            }
            match leg.direction {
                Direction::Debit => dr_sum += leg.amount_minor as i128,
                Direction::Credit => cr_sum += leg.amount_minor as i128,
            }
            if leg.ref_type == "FINANCIAL_ACCOUNT" {
                if let Some(acc) = self.accounts.get(&leg.ref_id) {
                    if acc.class == AccountClass::OnBudgetLiquid {
                        match leg.direction {
                            Direction::Debit => liquid_delta += leg.amount_minor as i128,
                            Direction::Credit => liquid_delta -= leg.amount_minor as i128,
                        }
                    }
                }
            }
        }
        if dr_sum != cr_sum {
            return Err(ApiError::unprocessable("UNBALANCED_JOURNAL", "Dr != Cr"));
        }
        let pocket_sum: i128 = pocket_deltas.iter().map(|d| d.delta_minor as i128).sum();
        if pocket_sum != liquid_delta {
            return Err(ApiError::unprocessable(
                "UNBALANCED_ALLOCATION",
                format!("pocket sum {pocket_sum} != liquid delta {liquid_delta}"),
            ));
        }

        self.assert_invariants()?;
        self.ledger_version += 1;
        self.feed_sequence += 1;
        let tx_id = format!("tx_{}", self.ledger_version);
        let posted = PostedTx {
            tx_id: tx_id.clone(),
            cycle_id: self.active_cycle.id.clone(),
            tx_type: tx_type.to_string(),
            idempotency_key: idem_key.to_string(),
            payload_hash: payload_hash.to_string(),
            effective_at: effective_at.to_string(),
            recorded_at: effective_at.to_string(),
            ledger_version: self.ledger_version,
            prior_cycle_tag,
            dr_cr,
            pocket_deltas,
            refundable_remaining_minor,
            unreclassified_minor,
        };
        self.transactions.insert(tx_id.clone(), posted);
        self.idempotency_index
            .insert(idem_key.to_string(), (payload_hash.to_string(), tx_id.clone(), 201));
        self.sync_recovery_events(&tx_id);
        Ok((201, tx_id))
    }

    fn sync_recovery_events(&mut self, tx_id: &str) {
        if self.effective_pool_hp("DEFAULT") == 0 {
            let exists_open = self
                .recovery_events
                .iter_mut()
                .find(|r| r.subtype == "OPERATIONAL_HP_DEPLETED" && r.status == "OPEN");
            if exists_open.is_none() {
                self.recovery_events.push(RecoveryEventRecord {
                    subtype: "OPERATIONAL_HP_DEPLETED".to_string(),
                    pool_id: Some("DEFAULT".to_string()),
                    amount_minor: 0,
                    status: "OPEN".to_string(),
                    trigger_tx_ids: vec![tx_id.to_string()],
                    recovery_tx_ids: Vec::new(),
                });
            }
        }
        let def_mag = (-self.unfunded_deficit_minor).max(0);
        if let Some(ev) = self
            .recovery_events
            .iter_mut()
            .find(|r| r.subtype == "LIQUIDITY_ALLOCATION_DEFICIT" && r.status == "OPEN")
        {
            ev.amount_minor = def_mag;
            if def_mag == 0 {
                ev.status = "RESOLVED".to_string();
                ev.recovery_tx_ids.push(tx_id.to_string());
            } else {
                ev.trigger_tx_ids.push(tx_id.to_string());
            }
        } else if def_mag > 0 {
            self.recovery_events.push(RecoveryEventRecord {
                subtype: "LIQUIDITY_ALLOCATION_DEFICIT".to_string(),
                pool_id: None,
                amount_minor: def_mag,
                status: "OPEN".to_string(),
                trigger_tx_ids: vec![tx_id.to_string()],
                recovery_tx_ids: Vec::new(),
            });
        }
    }

    fn check_idempotency(&self, key: &str, payload_hash: &str) -> Result<Option<(u16, String)>, ApiError> {
        if key.trim().is_empty() {
            return Err(ApiError::bad_request("idempotency_key required"));
        }
        if let Some((h, tx_id, code)) = self.idempotency_index.get(key) {
            if h != payload_hash {
                return Err(ApiError::conflict(
                    "IDEMPOTENCY_PAYLOAD_MISMATCH",
                    "same key with different canonical payload",
                ));
            }
            return Ok(Some((*code, tx_id.clone())));
        }
        Ok(None)
    }

    fn apply_pocket(&mut self, target_id: &str, delta: i64, deltas: &mut Vec<PocketDelta>) -> Result<(), ApiError> {
        if delta == 0 {
            return Ok(());
        }
        if target_id == DEFICIT_ID {
            self.unfunded_deficit_minor = checked_add_i64(self.unfunded_deficit_minor, delta)?;
        } else {
            let pk = self
                .pockets
                .get_mut(target_id)
                .ok_or_else(|| ApiError::bad_request(format!("unknown pocket {target_id}")))?;
            pk.balance_minor = checked_add_i64(pk.balance_minor, delta)?;
            if pk.balance_minor < 0 {
                return Err(ApiError::unprocessable("INSUFFICIENT_POCKET", target_id));
            }
        }
        deltas.push(PocketDelta {
            target_id: target_id.to_string(),
            delta_minor: delta,
        });
        Ok(())
    }

    fn ensure_source_spendable(&self, pocket_id: &str, amount: i64, approved: bool) -> Result<(), ApiError> {
        let pk = self
            .pockets
            .get(pocket_id)
            .ok_or_else(|| ApiError::bad_request("unknown source pocket"))?;
        if pk.kind == PocketType::UnclassifiedReview {
            return Err(ApiError::unprocessable("UNCLASSIFIED_HOLD", "cannot spend UNCLASSIFIED_REVIEW hold"));
        }
        if pk.kind == PocketType::CcPaymentReserve || pk.kind == PocketType::OverdraftReserve {
            return Err(ApiError::unprocessable("RESERVE_RESTRICTED", "reserve restricted to debt settlement"));
        }
        if matches!(pk.kind, PocketType::Vault | PocketType::Bills) && !approved {
            return Err(ApiError::unprocessable("PROTECTED_CONSENT_REQUIRED", "Vault/Bills require explicit consent"));
        }
        if pk.balance_minor < amount {
            return Err(ApiError::unprocessable("INSUFFICIENT_POCKET", pocket_id));
        }
        Ok(())
    }

    pub fn post_opening_cash(&mut self, idem: &str, hash: &str, acc_id: &str, amount: i64, ts: &str) -> Result<(u16, String), ApiError> {
        if let Some(hit) = self.check_idempotency(idem, hash)? {
            return Ok(hit);
        }
        if amount <= 0 {
            return Err(ApiError::bad_request("opening cash > 0"));
        }
        if self.opening_cash_committed {
            return Err(ApiError::conflict("DUPLICATE_OPENING", "opening cash already committed once"));
        }
        let acc = self.accounts.get_mut(acc_id).ok_or_else(|| ApiError::bad_request("unknown account"))?;
        if acc.class != AccountClass::OnBudgetLiquid {
            return Err(ApiError::bad_request("not eligible liquid account"));
        }
        acc.balance_minor = checked_add_i64(acc.balance_minor, amount)?;
        self.opening_cash_committed = true;
        let mut pd = Vec::new();
        self.apply_pocket(UNALLOCATED_ID, amount, &mut pd)?;
        self.verify_and_record(
            idem,
            hash,
            "OPENING_CASH",
            ts,
            vec![
                LedgerLeg { ref_type: "FINANCIAL_ACCOUNT".into(), ref_id: acc_id.into(), direction: Direction::Debit, amount_minor: amount },
                LedgerLeg { ref_type: "EQUITY".into(), ref_id: "Equity:Opening".into(), direction: Direction::Credit, amount_minor: amount },
            ],
            pd,
            None,
            0,
            0,
        )
    }

    pub fn post_income(&mut self, idem: &str, hash: &str, acc_id: &str, amount: i64, ts: &str, confirmed_recovery_minor: i64) -> Result<(u16, String), ApiError> {
        if let Some(hit) = self.check_idempotency(idem, hash)? {
            return Ok(hit);
        }
        if amount <= 0 || confirmed_recovery_minor < 0 {
            return Err(ApiError::bad_request("invalid income amounts"));
        }
        let max_rec = (-self.unfunded_deficit_minor).max(0);
        if confirmed_recovery_minor > max_rec || confirmed_recovery_minor > amount {
            return Err(ApiError::unprocessable("INVALID_RECOVERY", "recovery exceeds deficit or payday income"));
        }
        let acc_class = self.accounts.get(acc_id).ok_or_else(|| ApiError::bad_request("unknown account"))?.class;
        if acc_class != AccountClass::OnBudgetLiquid {
            return Err(ApiError::bad_request("income account must be liquid"));
        }
        let mut dr_cr = Vec::new();
        let mut pd = Vec::new();
        // F16b OD-01 A: check overdraft balance on this liquid account if linked overdraft account exists
        let od_id = format!("OVERDRAFT:{acc_id}");
        let od_bal = self.accounts.get(&od_id).map(|a| a.balance_minor).unwrap_or(0);
        let od_sweep = od_bal.min(amount);
        if od_sweep > 0 {
            if let Some(od) = self.accounts.get_mut(&od_id) {
                od.balance_minor -= od_sweep;
            }
            let acc_mut = self.accounts.get_mut(acc_id).unwrap();
            acc_mut.balance_minor = checked_add_i64(acc_mut.balance_minor, amount - od_sweep)?;
            dr_cr.push(LedgerLeg { ref_type: "FINANCIAL_ACCOUNT".into(), ref_id: od_id.clone(), direction: Direction::Debit, amount_minor: od_sweep });
            if amount - od_sweep > 0 {
                dr_cr.push(LedgerLeg { ref_type: "FINANCIAL_ACCOUNT".into(), ref_id: acc_id.into(), direction: Direction::Debit, amount_minor: amount - od_sweep });
            }
            dr_cr.push(LedgerLeg { ref_type: "INCOME".into(), ref_id: "Income:Salary".into(), direction: Direction::Credit, amount_minor: amount });
            let od_res_id = format!("OVERDRAFT_RESERVE:{acc_id}");
            let res_consumed = self.pockets.get(&od_res_id).map(|p| p.balance_minor).unwrap_or(0).min(od_sweep);
            if res_consumed > 0 {
                self.apply_pocket(&od_res_id, -res_consumed, &mut pd)?;
            }
            self.apply_pocket(UNALLOCATED_ID, amount - (od_sweep - res_consumed), &mut pd)?;
        } else {
            let acc_mut = self.accounts.get_mut(acc_id).unwrap();
            acc_mut.balance_minor = checked_add_i64(acc_mut.balance_minor, amount)?;
            dr_cr.push(LedgerLeg { ref_type: "FINANCIAL_ACCOUNT".into(), ref_id: acc_id.into(), direction: Direction::Debit, amount_minor: amount });
            dr_cr.push(LedgerLeg { ref_type: "INCOME".into(), ref_id: "Income:Salary".into(), direction: Direction::Credit, amount_minor: amount });
            // OD-04c A: recovery only when user confirms explicit amount (not silent scope boolean)
            if confirmed_recovery_minor > 0 {
                self.apply_pocket(DEFICIT_ID, confirmed_recovery_minor, &mut pd)?;
            }
            if amount - confirmed_recovery_minor > 0 {
                self.apply_pocket(UNALLOCATED_ID, amount - confirmed_recovery_minor, &mut pd)?;
            }
        }
        self.verify_and_record(idem, hash, "INCOME", ts, dr_cr, pd, None, 0, 0)
    }

    /// Reality-first cash expense (F03, F04, F17) + Overdraft OD-01 A (F16)
    pub fn post_expense(&mut self, idem: &str, hash: &str, acc_id: &str, pocket_id: &str, amount: i64, ts: &str, allow_overdraft: bool, category: &str) -> Result<(u16, String), ApiError> {
        if let Some(hit) = self.check_idempotency(idem, hash)? {
            return Ok(hit);
        }
        if amount <= 0 {
            return Err(ApiError::bad_request("expense > 0"));
        }
        let acc_bal = {
            let acc = self.accounts.get(acc_id).ok_or_else(|| ApiError::bad_request("unknown account"))?;
            if acc.class != AccountClass::OnBudgetLiquid {
                return Err(ApiError::bad_request("expense account must be liquid"));
            }
            acc.balance_minor
        };
        let pk_kind = self.pockets.get(pocket_id).ok_or_else(|| ApiError::bad_request("unknown pocket"))?.kind;
        if matches!(pk_kind, PocketType::Vault | PocketType::Bills | PocketType::UnclassifiedReview | PocketType::CcPaymentReserve | PocketType::OverdraftReserve) {
            return Err(ApiError::unprocessable("PROTECTED_CONSENT_REQUIRED", "never silently debit Vault/Bills/Reserves"));
        }

        if amount > acc_bal {
            if !allow_overdraft {
                // F17: persist durable inbox NEEDS_RECONCILIATION, HTTP 202, zero negative physical cash
                self.feed_sequence += 1;
                let obs_id = format!("obs_{}", self.feed_sequence);
                self.inbox_needs_reconciliation.push(obs_id.clone());
                self.idempotency_index.insert(idem.to_string(), (hash.to_string(), obs_id.clone(), 202));
                return Ok((202, obs_id));
            }
            // F16 (OD-01 Option A): Capped Overdraft Reserve
            let cash_part = acc_bal.max(0);
            let od_part = checked_sub_i64(amount, cash_part)?;
            let od_acc_id = format!("OVERDRAFT:{acc_id}");
            if !self.accounts.contains_key(&od_acc_id) {
                self.add_account(&od_acc_id, AccountClass::Liability, AccountSubtype::Overdraft);
            }
            let od_res_id = format!("OVERDRAFT_RESERVE:{acc_id}");
            if !self.pockets.contains_key(&od_res_id) {
                self.pockets.insert(od_res_id.clone(), PocketState {
                    id: od_res_id.clone(),
                    kind: PocketType::OverdraftReserve,
                    pool_group: "RESERVE".into(),
                    linked_account_id: Some(acc_id.into()),
                    balance_minor: 0,
                });
            }
            self.accounts.get_mut(acc_id).unwrap().balance_minor -= cash_part;
            self.accounts.get_mut(&od_acc_id).unwrap().balance_minor += od_part;

            let mut pd = Vec::new();
            let avail_pk = self.pockets.get(pocket_id).unwrap().balance_minor;
            let cap_cash = cash_part.min(avail_pk);
            if cap_cash > 0 {
                self.apply_pocket(pocket_id, -cap_cash, &mut pd)?;
            }
            if cash_part - cap_cash > 0 {
                self.apply_pocket(DEFICIT_ID, -(cash_part - cap_cash), &mut pd)?;
            }
            let rem_pk = self.pockets.get(pocket_id).unwrap().balance_minor;
            let reserve_od = od_part.min(rem_pk);
            if reserve_od > 0 {
                self.apply_pocket(pocket_id, -reserve_od, &mut pd)?;
                self.apply_pocket(&od_res_id, reserve_od, &mut pd)?;
            }
            return self.verify_and_record(
                idem, hash, "OVERDRAFT_EXPENSE", ts,
                vec![
                    LedgerLeg { ref_type: "EXPENSE".into(), ref_id: category.into(), direction: Direction::Debit, amount_minor: amount },
                    LedgerLeg { ref_type: "FINANCIAL_ACCOUNT".into(), ref_id: acc_id.into(), direction: Direction::Credit, amount_minor: cash_part },
                    LedgerLeg { ref_type: "FINANCIAL_ACCOUNT".into(), ref_id: od_acc_id, direction: Direction::Credit, amount_minor: od_part },
                ],
                pd, None, amount, 0,
            );
        }

        // Standard F03 / F04
        self.accounts.get_mut(acc_id).unwrap().balance_minor -= amount;
        let pk_avail = self.pockets.get(pocket_id).unwrap().balance_minor;
        let funded = amount.min(pk_avail);
        let shortfall = amount - funded;
        let mut pd = Vec::new();
        if funded > 0 {
            self.apply_pocket(pocket_id, -funded, &mut pd)?;
        }
        if shortfall > 0 {
            self.apply_pocket(DEFICIT_ID, -shortfall, &mut pd)?;
        }
        self.verify_and_record(
            idem, hash, "EXPENSE", ts,
            vec![
                LedgerLeg { ref_type: "EXPENSE".into(), ref_id: category.into(), direction: Direction::Debit, amount_minor: amount },
                LedgerLeg { ref_type: "FINANCIAL_ACCOUNT".into(), ref_id: acc_id.into(), direction: Direction::Credit, amount_minor: amount },
            ],
            pd, None, amount, 0,
        )
    }

    pub fn post_reallocate(&mut self, idem: &str, hash: &str, src: &str, dst: &str, amount: i64, approved: bool, ts: &str) -> Result<(u16, String), ApiError> {
        if let Some(hit) = self.check_idempotency(idem, hash)? {
            return Ok(hit);
        }
        if src == dst || amount <= 0 {
            return Err(ApiError::bad_request("invalid reallocation"));
        }
        if !self.pockets.contains_key(dst) {
            return Err(ApiError::bad_request("unknown destination pocket"));
        }
        let src_pk = self.pockets.get(src).ok_or_else(|| ApiError::bad_request("unknown source pocket"))?.clone();
        if src_pk.kind == PocketType::CcPaymentReserve {
            if !approved {
                return Err(ApiError::unprocessable("PROTECTED_CONSENT_REQUIRED", "R_c release requires explicit consent"));
            }
            let cc_id = src_pk.linked_account_id.as_deref().unwrap_or("");
            let cc_principal = self.accounts.get(cc_id).map(|a| a.balance_minor).unwrap_or(0);
            // OD-04b A: release <= max(R_c - C_c_principal, 0)
            let max_releasable = (src_pk.balance_minor - cc_principal).max(0);
            if amount > max_releasable {
                return Err(ApiError::unprocessable("RC_RELEASE_CAP_EXCEEDED", format!("max releasable is {max_releasable}")));
            }
        } else {
            self.ensure_source_spendable(src, amount, approved)?;
        }
        let mut pd = Vec::new();
        self.apply_pocket(src, -amount, &mut pd)?;
        self.apply_pocket(dst, amount, &mut pd)?;
        self.verify_and_record(idem, hash, "REALLOCATE", ts, vec![], pd, None, 0, 0)
    }

    pub fn post_recover_deficit(&mut self, idem: &str, hash: &str, src: &str, amount: i64, approved: bool, ts: &str) -> Result<(u16, String), ApiError> {
        if let Some(hit) = self.check_idempotency(idem, hash)? {
            return Ok(hit);
        }
        if !approved || amount <= 0 {
            return Err(ApiError::unprocessable("CONSENT_REQUIRED", "explicit recovery approval required"));
        }
        let max_def = (-self.unfunded_deficit_minor).max(0);
        if amount > max_def {
            return Err(ApiError::unprocessable("RECOVERY_EXCEEDS_DEFICIT", "cannot recover above active deficit"));
        }
        self.ensure_source_spendable(src, amount, true)?;
        let mut pd = Vec::new();
        self.apply_pocket(src, -amount, &mut pd)?;
        self.apply_pocket(DEFICIT_ID, amount, &mut pd)?;
        self.verify_and_record(idem, hash, "RECOVER_DEFICIT", ts, vec![], pd, None, 0, 0)
    }

    pub fn post_cc_charge(&mut self, idem: &str, hash: &str, card_id: &str, pocket_id: &str, amount: i64, ts: &str, category: &str) -> Result<(u16, String), ApiError> {
        if let Some(hit) = self.check_idempotency(idem, hash)? {
            return Ok(hit);
        }
        if amount <= 0 {
            return Err(ApiError::bad_request("charge > 0"));
        }
        if self.accounts.get(card_id).map(|a| a.subtype) != Some(AccountSubtype::CreditCard) {
            return Err(ApiError::bad_request("not a credit card"));
        }
        let pk_kind = self.pockets.get(pocket_id).ok_or_else(|| ApiError::bad_request("unknown pocket"))?.kind;
        if !matches!(pk_kind, PocketType::Operational | PocketType::Unallocated | PocketType::Goal) {
            return Err(ApiError::unprocessable("INVALID_CC_SOURCE_POCKET", "CC charge source ineligible"));
        }
        // F27c: consume IssuerCredit_c first before creating new liability & R_c reserve
        let ic = self.issuer_credits.get(card_id).copied().unwrap_or(0);
        let offset = ic.min(amount);
        let new_liability = amount - offset;
        if offset > 0 {
            self.issuer_credits.insert(card_id.to_string(), ic - offset);
        }
        self.accounts.get_mut(card_id).unwrap().balance_minor = checked_add_i64(
            self.accounts.get(card_id).unwrap().balance_minor,
            new_liability,
        )?;
        let res_id = format!("CC_RESERVE:{card_id}");
        let pk_avail = self.pockets.get(pocket_id).unwrap().balance_minor;
        let to_reserve = new_liability.min(pk_avail);
        let mut pd = Vec::new();
        if to_reserve > 0 {
            self.apply_pocket(pocket_id, -to_reserve, &mut pd)?;
            self.apply_pocket(&res_id, to_reserve, &mut pd)?;
        }
        let mut dr_cr = vec![LedgerLeg { ref_type: "EXPENSE".into(), ref_id: category.into(), direction: Direction::Debit, amount_minor: amount }];
        if offset > 0 {
            dr_cr.push(LedgerLeg { ref_type: "FINANCIAL_ACCOUNT".into(), ref_id: format!("IssuerCredit:{card_id}"), direction: Direction::Credit, amount_minor: offset });
        }
        if new_liability > 0 {
            dr_cr.push(LedgerLeg { ref_type: "FINANCIAL_ACCOUNT".into(), ref_id: card_id.into(), direction: Direction::Credit, amount_minor: new_liability });
        }
        self.verify_and_record(idem, hash, "CC_CHARGE", ts, dr_cr, pd, None, amount, 0)
    }

    pub fn post_cc_settlement(&mut self, idem: &str, hash: &str, cash_acc: &str, card_id: &str, amount: i64, ts: &str) -> Result<(u16, String), ApiError> {
        if let Some(hit) = self.check_idempotency(idem, hash)? {
            return Ok(hit);
        }
        if amount <= 0 {
            return Err(ApiError::bad_request("settlement > 0"));
        }
        let cash_avail = self.accounts.get(cash_acc).ok_or_else(|| ApiError::bad_request("unknown liquid account"))?.balance_minor;
        if cash_avail < amount {
            return Err(ApiError::unprocessable("INSUFFICIENT_CASH", "settlement exceeds cash"));
        }
        let cc_principal = self.accounts.get(card_id).ok_or_else(|| ApiError::bad_request("unknown card"))?.balance_minor;
        self.accounts.get_mut(cash_acc).unwrap().balance_minor -= amount;
        let principal_paid = amount.min(cc_principal);
        let overpay_excess = amount - principal_paid;
        self.accounts.get_mut(card_id).unwrap().balance_minor -= principal_paid;
        if overpay_excess > 0 {
            let cur_ic = self.issuer_credits.get(card_id).copied().unwrap_or(0);
            self.issuer_credits.insert(card_id.to_string(), cur_ic + overpay_excess);
        }
        let res_id = format!("CC_RESERVE:{card_id}");
        let res_avail = self.pockets.get(&res_id).map(|p| p.balance_minor).unwrap_or(0);
        let res_used = principal_paid.min(res_avail);
        let shortfall = amount - res_used;
        let mut pd = Vec::new();
        if res_used > 0 {
            self.apply_pocket(&res_id, -res_used, &mut pd)?;
        }
        if shortfall > 0 {
            self.apply_pocket(DEFICIT_ID, -shortfall, &mut pd)?;
        }
        let mut dr_cr = Vec::new();
        if principal_paid > 0 {
            dr_cr.push(LedgerLeg { ref_type: "FINANCIAL_ACCOUNT".into(), ref_id: card_id.into(), direction: Direction::Debit, amount_minor: principal_paid });
        }
        if overpay_excess > 0 {
            dr_cr.push(LedgerLeg { ref_type: "FINANCIAL_ACCOUNT".into(), ref_id: format!("IssuerCredit:{card_id}"), direction: Direction::Debit, amount_minor: overpay_excess });
        }
        dr_cr.push(LedgerLeg { ref_type: "FINANCIAL_ACCOUNT".into(), ref_id: cash_acc.into(), direction: Direction::Credit, amount_minor: amount });
        self.verify_and_record(idem, hash, "CC_SETTLEMENT", ts, dr_cr, pd, None, 0, 0)
    }

    /// F34 deterministic split order: cash legs FIRST, CC reserve SECOND
    pub fn post_split_cash_cc(&mut self, idem: &str, hash: &str, cash_acc: &str, card_id: &str, pocket_id: &str, cash_part: i64, cc_part: i64, ts: &str) -> Result<(u16, String), ApiError> {
        if let Some(hit) = self.check_idempotency(idem, hash)? {
            return Ok(hit);
        }
        if cash_part <= 0 || cc_part <= 0 {
            return Err(ApiError::bad_request("split legs > 0"));
        }
        let cash_avail = self.accounts.get(cash_acc).ok_or_else(|| ApiError::bad_request("unknown cash"))?.balance_minor;
        if cash_avail < cash_part {
            return Err(ApiError::unprocessable("INSUFFICIENT_CASH", "split cash exceeds account"));
        }
        self.accounts.get_mut(cash_acc).unwrap().balance_minor -= cash_part;
        self.accounts.get_mut(card_id).ok_or_else(|| ApiError::bad_request("unknown card"))?.balance_minor += cc_part;
        let mut pd = Vec::new();
        // Step 1: cash leg FIRST
        let p_avail_1 = self.pockets.get(pocket_id).ok_or_else(|| ApiError::bad_request("unknown pocket"))?.balance_minor;
        let fund_cash = cash_part.min(p_avail_1);
        if fund_cash > 0 {
            self.apply_pocket(pocket_id, -fund_cash, &mut pd)?;
        }
        if cash_part - fund_cash > 0 {
            self.apply_pocket(DEFICIT_ID, -(cash_part - fund_cash), &mut pd)?;
        }
        // Step 2: CC reserve SECOND
        let p_avail_2 = self.pockets.get(pocket_id).unwrap().balance_minor;
        let fund_cc = cc_part.min(p_avail_2);
        if fund_cc > 0 {
            let res_id = format!("CC_RESERVE:{card_id}");
            self.apply_pocket(pocket_id, -fund_cc, &mut pd)?;
            self.apply_pocket(&res_id, fund_cc, &mut pd)?;
        }
        let total = checked_add_i64(cash_part, cc_part)?;
        self.verify_and_record(
            idem, hash, "SPLIT_CASH_CC", ts,
            vec![
                LedgerLeg { ref_type: "EXPENSE".into(), ref_id: "Expense:Split".into(), direction: Direction::Debit, amount_minor: total },
                LedgerLeg { ref_type: "FINANCIAL_ACCOUNT".into(), ref_id: cash_acc.into(), direction: Direction::Credit, amount_minor: cash_part },
                LedgerLeg { ref_type: "FINANCIAL_ACCOUNT".into(), ref_id: card_id.into(), direction: Direction::Credit, amount_minor: cc_part },
            ],
            pd, None, total, 0,
        )
    }

    /// Model A asset purchase, valuation (`UNKNOWN` allowed), and partial/full net-proceeds disposal (`F18`–`F20`)
    pub fn post_asset_purchase(&mut self, idem: &str, hash: &str, acc_id: &str, pocket_id: &str, asset_id: &str, asset_type: &str, qty_units: i64, cost: i64, fee: i64, ts: &str) -> Result<(u16, String), ApiError> {
        if let Some(hit) = self.check_idempotency(idem, hash)? {
            return Ok(hit);
        }
        if cost <= 0 || fee < 0 || qty_units <= 0 {
            return Err(ApiError::bad_request("invalid asset purchase args"));
        }
        self.ensure_source_spendable(pocket_id, cost + fee, false)?;
        if self.accounts.get(acc_id).ok_or_else(|| ApiError::bad_request("unknown acc"))?.balance_minor < cost + fee {
            return Err(ApiError::unprocessable("INSUFFICIENT_CASH", "not enough cash"));
        }
        self.accounts.get_mut(acc_id).unwrap().balance_minor -= cost + fee;
        self.assets.insert(asset_id.to_string(), AssetState {
            id: asset_id.to_string(),
            asset_type: asset_type.to_string(),
            remaining_cost_minor: cost,
            initial_qty_units: qty_units,
            remaining_qty_units: qty_units,
            valuation_minor: Some(cost),
            valuation_status: ValuationStatus::Known,
            latest_valuation_at: ts.to_string(),
        });
        let mut pd = Vec::new();
        self.apply_pocket(pocket_id, -(cost + fee), &mut pd)?;
        let mut dr_cr = vec![
            LedgerLeg { ref_type: "FINANCIAL_ACCOUNT".into(), ref_id: format!("H:{asset_id}"), direction: Direction::Debit, amount_minor: cost },
        ];
        if fee > 0 {
            dr_cr.push(LedgerLeg { ref_type: "EXPENSE".into(), ref_id: "Expense:TransactionFee".into(), direction: Direction::Debit, amount_minor: fee });
        }
        dr_cr.push(LedgerLeg { ref_type: "FINANCIAL_ACCOUNT".into(), ref_id: acc_id.into(), direction: Direction::Credit, amount_minor: cost + fee });
        self.verify_and_record(idem, hash, "ASSET_PURCHASE", ts, dr_cr, pd, None, 0, 0)
    }

    pub fn update_asset_valuation(&mut self, asset_id: &str, val_minor: Option<i64>, ts: &str) -> Result<(), ApiError> {
        let ast = self.assets.get_mut(asset_id).ok_or_else(|| ApiError::bad_request("unknown asset"))?;
        if ts < ast.latest_valuation_at.as_str() {
            return Err(ApiError::unprocessable("STALE_VALUATION", "cannot predate latest valuation"));
        }
        ast.valuation_minor = val_minor;
        ast.valuation_status = if val_minor.is_some() { ValuationStatus::Known } else { ValuationStatus::Unknown };
        ast.latest_valuation_at = ts.to_string();
        self.feed_sequence += 1;
        Ok(())
    }

    pub fn post_asset_disposal(&mut self, idem: &str, hash: &str, acc_id: &str, asset_id: &str, sell_qty: i64, gross_proceeds: i64, fee: i64, ts: &str) -> Result<(u16, String), ApiError> {
        if let Some(hit) = self.check_idempotency(idem, hash)? {
            return Ok(hit);
        }
        if sell_qty <= 0 || gross_proceeds <= 0 || fee < 0 || gross_proceeds <= fee {
            return Err(ApiError::bad_request("invalid disposal amounts"));
        }
        let ast = self.assets.get_mut(asset_id).ok_or_else(|| ApiError::bad_request("unknown asset"))?;
        if sell_qty > ast.remaining_qty_units {
            return Err(ApiError::unprocessable("SELL_EXCEEDS_QTY", "sell_qty > remaining"));
        }
        // CP04 exact rational floor on partial lot, exact remainder on final unit
        let alloc_cost = if sell_qty == ast.remaining_qty_units {
            ast.remaining_cost_minor
        } else {
            ((ast.remaining_cost_minor as i128 * sell_qty as i128) / ast.remaining_qty_units as i128) as i64
        };
        ast.remaining_qty_units -= sell_qty;
        ast.remaining_cost_minor -= alloc_cost;
        if ast.remaining_qty_units == 0 {
            ast.valuation_minor = Some(0);
            ast.valuation_status = ValuationStatus::Retired;
        } else if let Some(v) = ast.valuation_minor {
            ast.valuation_minor = Some(((v as i128 * ast.remaining_qty_units as i128) / (ast.remaining_qty_units + sell_qty) as i128) as i64);
            ast.valuation_status = ValuationStatus::Stale;
        }
        let net_cash = gross_proceeds - fee;
        self.accounts.get_mut(acc_id).ok_or_else(|| ApiError::bad_request("unknown acc"))?.balance_minor += net_cash;
        let mut pd = Vec::new();
        self.apply_pocket(UNALLOCATED_ID, net_cash, &mut pd)?;
        let mut dr_cr = vec![LedgerLeg { ref_type: "FINANCIAL_ACCOUNT".into(), ref_id: acc_id.into(), direction: Direction::Debit, amount_minor: net_cash }];
        if fee > 0 {
            dr_cr.push(LedgerLeg { ref_type: "EXPENSE".into(), ref_id: "Expense:DispFee".into(), direction: Direction::Debit, amount_minor: fee });
        }
        let gain_or_loss = gross_proceeds - alloc_cost;
        if gain_or_loss < 0 {
            dr_cr.push(LedgerLeg { ref_type: "EXPENSE".into(), ref_id: "Expense:RealizedLoss".into(), direction: Direction::Debit, amount_minor: -gain_or_loss });
        } else if gain_or_loss > 0 {
            dr_cr.push(LedgerLeg { ref_type: "INCOME".into(), ref_id: "Income:RealizedGain".into(), direction: Direction::Credit, amount_minor: gain_or_loss });
        }
        dr_cr.push(LedgerLeg { ref_type: "FINANCIAL_ACCOUNT".into(), ref_id: format!("H:{asset_id}"), direction: Direction::Credit, amount_minor: alloc_cost });
        self.verify_and_record(idem, hash, "ASSET_DISPOSAL", ts, dr_cr, pd, None, 0, 0)
    }

    /// Positive unexplained reconciliation F29 (OD-03 Option A -> non-spendable UNCLASSIFIED_REVIEW hold)
    pub fn post_reconcile_positive(&mut self, idem: &str, hash: &str, acc_id: &str, delta: i64, ts: &str) -> Result<(u16, String), ApiError> {
        if let Some(hit) = self.check_idempotency(idem, hash)? {
            return Ok(hit);
        }
        if delta <= 0 {
            return Err(ApiError::bad_request("positive delta required"));
        }
        self.accounts.get_mut(acc_id).ok_or_else(|| ApiError::bad_request("unknown account"))?.balance_minor += delta;
        let mut pd = Vec::new();
        self.apply_pocket(UNCLASSIFIED_REVIEW_ID, delta, &mut pd)?;
        let tx = self.verify_and_record(
            idem, hash, "RECON_GAIN", ts,
            vec![
                LedgerLeg { ref_type: "FINANCIAL_ACCOUNT".into(), ref_id: acc_id.into(), direction: Direction::Debit, amount_minor: delta },
                LedgerLeg { ref_type: "INCOME".into(), ref_id: "Income:ReconciliationGain".into(), direction: Direction::Credit, amount_minor: delta },
            ],
            pd, None, 0, delta,
        )?;
        self.xp_ineligible_tx_ids.insert(tx.1.clone());
        Ok(tx)
    }

    /// Reclassify bounded F29/F28 adjustment (rejects excess above unreclassified_minor)
    pub fn reclassify_positive_to_income(&mut self, source_tx_id: &str, amount: i64, ts: &str) -> Result<String, ApiError> {
        let src = self.transactions.get(source_tx_id).ok_or_else(|| ApiError::bad_request("missing recon tx"))?.clone();
        if amount <= 0 || amount > src.unreclassified_minor {
            return Err(ApiError::unprocessable("RECLASS_EXCEEDS_REMAINING", "exceeds unreclassified_minor"));
        }
        let is_prior = src.cycle_id != self.active_cycle.id;
        self.transactions.get_mut(source_tx_id).unwrap().unreclassified_minor -= amount;
        let mut pd = Vec::new();
        self.apply_pocket(UNCLASSIFIED_REVIEW_ID, -amount, &mut pd)?;
        self.apply_pocket(UNALLOCATED_ID, amount, &mut pd)?;
        let key = format!("reclass_{source_tx_id}_{}", self.ledger_version + 1);
        let (_, tx_id) = self.verify_and_record(
            &key, &key, "RECLASS_RECON", ts,
            vec![
                LedgerLeg { ref_type: "INCOME".into(), ref_id: "Income:ReconciliationGain".into(), direction: Direction::Debit, amount_minor: amount },
                LedgerLeg { ref_type: "INCOME".into(), ref_id: "Income:Confirmed".into(), direction: Direction::Credit, amount_minor: amount },
            ],
            pd,
            if is_prior { Some("PriorCycleReclassification".into()) } else { None },
            0, 0,
        )?;
        Ok(tx_id)
    }

    /// Active reversal check OD-02 Option A: if Vault/Bills blocked and Unallocated < shortfall, parks PENDING_CORRECTION
    pub fn attempt_active_income_reduction(&mut self, income_tx_id: &str, reduction: i64, ts: &str) -> Result<Result<String, String>, ApiError> {
        let orig = self.transactions.get(income_tx_id).ok_or_else(|| ApiError::bad_request("unknown tx"))?.clone();
        if orig.cycle_id != self.active_cycle.id {
            return Err(ApiError::unprocessable("CLOSED_CYCLE", "use F31 PriorCycleAdjustment for closed cycles"));
        }
        let unalloc_avail = self.pockets.get(UNALLOCATED_ID).map(|p| p.balance_minor).unwrap_or(0);
        if unalloc_avail < reduction {
            let corr_id = format!("PENDING_CORRECTION:{income_tx_id}:{reduction}");
            self.pending_corrections.push(corr_id.clone());
            return Ok(Err(corr_id));
        }
        let acc_id = orig.dr_cr.iter().find(|l| l.direction == Direction::Debit).map(|l| l.ref_id.clone()).unwrap_or_default();
        self.accounts.get_mut(&acc_id).unwrap().balance_minor -= reduction;
        let mut pd = Vec::new();
        self.apply_pocket(UNALLOCATED_ID, -reduction, &mut pd)?;
        let key = format!("rev_{income_tx_id}_{}", self.ledger_version + 1);
        let (_, tx_id) = self.verify_and_record(
            &key, &key, "ACTIVE_CORRECTION", ts,
            vec![
                LedgerLeg { ref_type: "INCOME".into(), ref_id: "Income:Salary".into(), direction: Direction::Debit, amount_minor: reduction },
                LedgerLeg { ref_type: "FINANCIAL_ACCOUNT".into(), ref_id: acc_id, direction: Direction::Credit, amount_minor: reduction },
            ],
            pd, None, 0, 0,
        )?;
        Ok(Ok(tx_id))
    }

    /// F38 Immutable cycle close & OD-05c A Disciplined quota carry-forward reset (cash intact)
    pub fn close_and_open_cycle(&mut self, next_id: &str, start_date: &str, end_date: &str, next_type: CycleType) -> Result<(), ApiError> {
        self.active_cycle.status = CycleStatus::Closed;
        self.active_cycle.carry_forward_minor = 0; // OD-05c A resets quota carry-forward ONLY
        self.active_cycle.committed_ledger_version = self.ledger_version;
        let closed = self.active_cycle.clone();
        self.closed_cycles.push(closed);
        self.active_cycle = CycleState {
            id: next_id.to_string(),
            cycle_type: next_type,
            status: CycleStatus::Active,
            start_date: start_date.to_string(),
            target_end_date: end_date.to_string(),
            disciplined_quota_minor: None,
            carry_forward_minor: 0,
            committed_ledger_version: self.ledger_version,
        };
        if let Some(new_tz) = self.pending_timezone.take() {
            self.timezone_iana = new_tz;
        }
        self.feed_sequence += 1;
        Ok(())
    }

    /// W2-08 CSV lossless export isolating PriorCycleAdjustment & Liquid Shield vs Illiquid Reserve
    pub fn export_csv_summary(&self) -> String {
        let (nw, complete) = self.net_worth();
        let (liq_shield, illiq_res) = self.shield_breakdown();
        let mut out = String::from("kind,id,amount_minor,status_or_tag\n");
        out.push_str(&format!("SUMMARY,LIQUID_TOTAL,{},OK\n", self.liquid_total().unwrap_or(0)));
        out.push_str(&format!("SUMMARY,UNFUNDED_DEFICIT,{},OK\n", self.unfunded_deficit_minor));
        out.push_str(&format!("SUMMARY,UNFUNDED_CC_DEBT,{},OK\n", self.unfunded_cc_debt()));
        out.push_str(&format!("SUMMARY,LIQUID_SHIELD,{},OK\n", liq_shield));
        out.push_str(&format!("SUMMARY,ILLIQUID_RESERVE,{},OK\n", illiq_res));
        out.push_str(&format!("SUMMARY,NET_WORTH,{},{}\n", nw.unwrap_or(0), if complete { "COMPLETE" } else { "INCOMPLETE_UNKNOWN" }));
        for tx in self.transactions.values() {
            let amt: i64 = tx.dr_cr.iter().filter(|l| l.direction == Direction::Debit).map(|l| l.amount_minor).sum();
            out.push_str(&format!("TX,{},{},{}\n", tx.tx_id, amt, tx.prior_cycle_tag.as_deref().unwrap_or(&tx.tx_type)));
        }
        out
    }
}

/// Howard Hinnant civil-from-days / days-from-civil pure calendar math (DST 23h/25h safe!)
pub fn parse_yyyymmdd(s: &str) -> Result<i64, ApiError> {
    let parts: Vec<&str> = s.split('-').collect();
    if parts.len() != 3 {
        return Err(ApiError::bad_request("invalid YYYY-MM-DD date"));
    }
    let y: i64 = parts[0].parse().map_err(|_| ApiError::bad_request("bad year"))?;
    let m: i64 = parts[1].parse().map_err(|_| ApiError::bad_request("bad month"))?;
    let d: i64 = parts[2].parse().map_err(|_| ApiError::bad_request("bad day"))?;
    if !(1..=12).contains(&m) || !(1..=31).contains(&d) {
        return Err(ApiError::bad_request("invalid date range"));
    }
    let y_adj = if m <= 2 { y - 1 } else { y };
    let era = if y_adj >= 0 { y_adj } else { y_adj - 399 } / 400;
    let yoe = y_adj - era * 400;
    let doy = (153 * (m + if m > 2 { -3 } else { 9 }) + 2) / 5 + d - 1;
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    Ok(era * 146097 + doe - 719468)
}

pub fn days_between(from_epoch_days: i64, to_epoch_days: i64) -> i64 {
    to_epoch_days - from_epoch_days
}
