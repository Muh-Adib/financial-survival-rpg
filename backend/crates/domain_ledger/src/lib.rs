use serde::{Deserialize, Serialize};
use thiserror::Error;
use uuid::Uuid;

#[derive(Debug, Error, PartialEq, Eq)]
pub enum DomainError {
    #[error("invalid amount: {0}")]
    InvalidAmount(String),
    #[error("arithmetic overflow")]
    ArithmeticOverflow,
    #[error("float or boolean rejected for monetary amount")]
    FloatOrBoolRejected,
    #[error("unsupported currency for P0: {0}")]
    UnsupportedCurrency(String),
    #[error("invalid asset quantity: {0}")]
    InvalidAssetQuantity(String),
    #[error("unbalanced journal: debit={debit} credit={credit}")]
    UnbalancedJournal { debit: i128, credit: i128 },
    #[error("postings must not be empty")]
    EmptyPostings,
    #[error("pocket conservation mismatch: pocket={pocket_delta} deficit={deficit_delta} liquid={liquid_delta}")]
    PocketConservationMismatch {
        pocket_delta: i128,
        deficit_delta: i128,
        liquid_delta: i128,
    },
    #[error("negative pocket balance for {pocket_id}: {resulting}")]
    NegativePocketBalance { pocket_id: Uuid, resulting: i128 },
    #[error("unfunded deficit must remain <= 0, got {resulting}")]
    PositiveUnfundedDeficit { resulting: i128 },
    #[error("protected pocket {pocket_id} ({pocket_type:?}) requires explicit consent")]
    ProtectedPocketConsentRequired {
        pocket_id: Uuid,
        pocket_type: PocketType,
    },
    #[error("cross-scope reference: expected {expected}, actual {actual}")]
    CrossScopeReference { expected: Uuid, actual: Uuid },
    #[error("invalid posting account reference: {0}")]
    InvalidPostingAccountRef(String),
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum OwnerType {
    User,
    Party,
}

impl OwnerType {
    pub fn as_str(&self) -> &'static str {
        match self {
            Self::User => "USER",
            Self::Party => "PARTY",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum AccountClass {
    OnBudgetLiquid,
    Restricted,
    OffBudget,
    Liability,
    Receivable,
    IssuerCredit,
}

impl AccountClass {
    pub fn as_str(&self) -> &'static str {
        match self {
            Self::OnBudgetLiquid => "ON_BUDGET_LIQUID",
            Self::Restricted => "RESTRICTED",
            Self::OffBudget => "OFF_BUDGET",
            Self::Liability => "LIABILITY",
            Self::Receivable => "RECEIVABLE",
            Self::IssuerCredit => "ISSUER_CREDIT",
        }
    }

    pub fn from_db_str(s: &str) -> Result<Self, DomainError> {
        match s {
            "ON_BUDGET_LIQUID" => Ok(Self::OnBudgetLiquid),
            "RESTRICTED" => Ok(Self::Restricted),
            "OFF_BUDGET" => Ok(Self::OffBudget),
            "LIABILITY" => Ok(Self::Liability),
            "RECEIVABLE" => Ok(Self::Receivable),
            "ISSUER_CREDIT" => Ok(Self::IssuerCredit),
            other => Err(DomainError::InvalidPostingAccountRef(format!(
                "unknown account_class: {other}"
            ))),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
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

impl PocketType {
    pub fn as_str(&self) -> &'static str {
        match self {
            Self::Operational => "OPERATIONAL",
            Self::Bills => "BILLS",
            Self::Vault => "VAULT",
            Self::Investment => "INVESTMENT",
            Self::Unallocated => "UNALLOCATED",
            Self::Goal => "GOAL",
            Self::CcPaymentReserve => "CC_PAYMENT_RESERVE",
            Self::OverdraftReserve => "OVERDRAFT_RESERVE",
            Self::UnclassifiedReview => "UNCLASSIFIED_REVIEW",
        }
    }

    pub fn from_db_str(s: &str) -> Result<Self, DomainError> {
        match s {
            "OPERATIONAL" => Ok(Self::Operational),
            "BILLS" => Ok(Self::Bills),
            "VAULT" => Ok(Self::Vault),
            "INVESTMENT" => Ok(Self::Investment),
            "UNALLOCATED" => Ok(Self::Unallocated),
            "GOAL" => Ok(Self::Goal),
            "CC_PAYMENT_RESERVE" => Ok(Self::CcPaymentReserve),
            "OVERDRAFT_RESERVE" => Ok(Self::OverdraftReserve),
            "UNCLASSIFIED_REVIEW" => Ok(Self::UnclassifiedReview),
            other => Err(DomainError::InvalidPostingAccountRef(format!(
                "unknown pocket_type: {other}"
            ))),
        }
    }

    pub fn is_protected(&self) -> bool {
        matches!(self, Self::Vault | Self::Bills)
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum CycleType {
    AnchorPayday,
    FixedHorizon,
}

impl CycleType {
    pub fn as_str(&self) -> &'static str {
        match self {
            Self::AnchorPayday => "ANCHOR_PAYDAY",
            Self::FixedHorizon => "FIXED_HORIZON",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum CycleStatus {
    Draft,
    Active,
    Overtime,
    Closed,
}

impl CycleStatus {
    pub fn as_str(&self) -> &'static str {
        match self {
            Self::Draft => "DRAFT",
            Self::Active => "ACTIVE",
            Self::Overtime => "OVERTIME",
            Self::Closed => "CLOSED",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum PostingDirection {
    Debit,
    Credit,
}

impl PostingDirection {
    pub fn as_str(&self) -> &'static str {
        match self {
            Self::Debit => "DEBIT",
            Self::Credit => "CREDIT",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "SCREAMING_SNAKE_CASE")]
pub enum AccountRefType {
    FinancialAccount,
    Expense,
    Income,
    Equity,
}

impl AccountRefType {
    pub fn as_str(&self) -> &'static str {
        match self {
            Self::FinancialAccount => "FINANCIAL_ACCOUNT",
            Self::Expense => "EXPENSE",
            Self::Income => "INCOME",
            Self::Equity => "EQUITY",
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LedgerPostingInput {
    pub owner_scope_id: Uuid,
    pub account_ref_type: AccountRefType,
    pub account_ref_id: String,
    pub financial_account_id: Option<Uuid>,
    pub account_class: Option<AccountClass>,
    pub direction: PostingDirection,
    pub amount_minor: i64,
    pub currency_code: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum PocketTarget {
    VirtualPocket {
        pocket_id: Uuid,
        pocket_type: PocketType,
        current_balance_minor: i64,
        explicit_consent: bool,
    },
    UnfundedDeficit,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PocketPostingInput {
    pub owner_scope_id: Uuid,
    pub target: PocketTarget,
    pub delta_minor: i64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ValidatedJournal {
    pub total_debit_minor: i64,
    pub total_credit_minor: i64,
    pub net_liquid_delta_minor: i64,
    pub new_unfunded_deficit_minor: i64,
}

pub fn validate_base_currency_p0(code: &str) -> Result<(), DomainError> {
    if code == "IDR" {
        Ok(())
    } else {
        Err(DomainError::UnsupportedCurrency(code.to_string()))
    }
}

fn parse_canonical_integer_str_to_i64(raw: &str) -> Result<i64, DomainError> {
    if raw.is_empty() {
        return Err(DomainError::InvalidAmount("empty string".to_string()));
    }
    let digits = raw.strip_prefix('-').unwrap_or(raw);
    if digits.is_empty() || !digits.bytes().all(|b| b.is_ascii_digit()) {
        return Err(DomainError::InvalidAmount(raw.to_string()));
    }
    if digits.len() > 1 && digits.starts_with('0') {
        return Err(DomainError::InvalidAmount(raw.to_string()));
    }
    if raw == "-0" {
        return Err(DomainError::InvalidAmount(raw.to_string()));
    }
    let val_i128: i128 = raw
        .parse()
        .map_err(|_| DomainError::InvalidAmount(raw.to_string()))?;
    i64::try_from(val_i128).map_err(|_| DomainError::ArithmeticOverflow)
}

pub fn parse_json_minor_units(value: &serde_json::Value) -> Result<i64, DomainError> {
    match value {
        serde_json::Value::Bool(_) => Err(DomainError::FloatOrBoolRejected),
        serde_json::Value::Number(num) => {
            if let Some(i) = num.as_i64() {
                Ok(i)
            } else if num.is_u64() || num.is_i64() {
                Err(DomainError::ArithmeticOverflow)
            } else {
                Err(DomainError::FloatOrBoolRejected)
            }
        }
        serde_json::Value::String(s) => parse_canonical_integer_str_to_i64(s),
        _ => Err(DomainError::InvalidAmount(value.to_string())),
    }
}

pub fn parse_pg_numeric_sum_to_i64(numeric_text: &str) -> Result<i64, DomainError> {
    let trimmed = numeric_text.trim();
    if trimmed.is_empty() {
        return Err(DomainError::InvalidAmount("empty PG numeric".to_string()));
    }
    if trimmed.contains('.') {
        return Err(DomainError::InvalidAmount(format!(
            "fractional PG numeric sum rejected: {trimmed}"
        )));
    }
    let val_i128: i128 = trimmed
        .parse()
        .map_err(|_| DomainError::InvalidAmount(trimmed.to_string()))?;
    i64::try_from(val_i128).map_err(|_| DomainError::ArithmeticOverflow)
}

pub fn checked_add_i64(a: i64, b: i64) -> Result<i64, DomainError> {
    let sum = (a as i128) + (b as i128);
    i64::try_from(sum).map_err(|_| DomainError::ArithmeticOverflow)
}

pub fn checked_sub_i64(a: i64, b: i64) -> Result<i64, DomainError> {
    let diff = (a as i128) - (b as i128);
    i64::try_from(diff).map_err(|_| DomainError::ArithmeticOverflow)
}

pub fn checked_sum_i64<I: IntoIterator<Item = i64>>(items: I) -> Result<i64, DomainError> {
    let mut acc: i128 = 0;
    for v in items {
        acc = acc
            .checked_add(v as i128)
            .ok_or(DomainError::ArithmeticOverflow)?;
    }
    i64::try_from(acc).map_err(|_| DomainError::ArithmeticOverflow)
}

pub fn validate_asset_quantity_decimal_20_8(qty: &str) -> Result<(), DomainError> {
    if qty.is_empty() || qty.starts_with('-') || qty.starts_with('+') {
        return Err(DomainError::InvalidAssetQuantity(qty.to_string()));
    }
    let mut parts = qty.split('.');
    let int_part = parts.next().unwrap_or("");
    let frac_part = parts.next();
    if parts.next().is_some() {
        return Err(DomainError::InvalidAssetQuantity(qty.to_string()));
    }
    if int_part.is_empty() || int_part.len() > 12 || !int_part.bytes().all(|b| b.is_ascii_digit()) {
        return Err(DomainError::InvalidAssetQuantity(qty.to_string()));
    }
    if int_part.len() > 1 && int_part.starts_with('0') {
        return Err(DomainError::InvalidAssetQuantity(qty.to_string()));
    }
    if let Some(frac) = frac_part {
        if frac.is_empty() || frac.len() > 8 || !frac.bytes().all(|b| b.is_ascii_digit()) {
            return Err(DomainError::InvalidAssetQuantity(qty.to_string()));
        }
    }
    let has_nonzero = int_part.bytes().any(|b| b != b'0')
        || frac_part.is_some_and(|f| f.bytes().any(|b| b != b'0'));
    if !has_nonzero {
        return Err(DomainError::InvalidAssetQuantity(
            "asset quantity must be > 0".to_string(),
        ));
    }
    Ok(())
}

pub fn validate_balanced_atomic_commit(
    owner_scope_id: Uuid,
    base_currency: &str,
    current_unfunded_deficit_minor: i64,
    ledger_lines: &[LedgerPostingInput],
    pocket_lines: &[PocketPostingInput],
) -> Result<ValidatedJournal, DomainError> {
    validate_base_currency_p0(base_currency)?;
    if current_unfunded_deficit_minor > 0 {
        return Err(DomainError::PositiveUnfundedDeficit {
            resulting: current_unfunded_deficit_minor as i128,
        });
    }
    if ledger_lines.is_empty() {
        return Err(DomainError::EmptyPostings);
    }

    let mut total_debit: i128 = 0;
    let mut total_credit: i128 = 0;
    let mut net_liquid_delta: i128 = 0;

    for line in ledger_lines {
        if line.owner_scope_id != owner_scope_id {
            return Err(DomainError::CrossScopeReference {
                expected: owner_scope_id,
                actual: line.owner_scope_id,
            });
        }
        if line.currency_code != base_currency {
            return Err(DomainError::UnsupportedCurrency(line.currency_code.clone()));
        }
        if line.amount_minor <= 0 {
            return Err(DomainError::InvalidAmount(format!(
                "posting amount must be > 0, got {}",
                line.amount_minor
            )));
        }

        match line.account_ref_type {
            AccountRefType::FinancialAccount => {
                let acc_id = line.financial_account_id.ok_or_else(|| {
                    DomainError::InvalidPostingAccountRef(
                        "FINANCIAL_ACCOUNT posting missing financial_account_id".to_string(),
                    )
                })?;
                if line.account_ref_id != acc_id.to_string() {
                    return Err(DomainError::InvalidPostingAccountRef(
                        "account_ref_id must match financial_account_id".to_string(),
                    ));
                }
                let class = line.account_class.ok_or_else(|| {
                    DomainError::InvalidPostingAccountRef(
                        "FINANCIAL_ACCOUNT posting missing account_class".to_string(),
                    )
                })?;
                if class == AccountClass::OnBudgetLiquid {
                    let signed = match line.direction {
                        PostingDirection::Debit => line.amount_minor as i128,
                        PostingDirection::Credit => -(line.amount_minor as i128),
                    };
                    net_liquid_delta = net_liquid_delta
                        .checked_add(signed)
                        .ok_or(DomainError::ArithmeticOverflow)?;
                }
            }
            AccountRefType::Expense | AccountRefType::Income | AccountRefType::Equity => {
                if line.financial_account_id.is_some() {
                    return Err(DomainError::InvalidPostingAccountRef(
                        "nominal posting must not specify financial_account_id".to_string(),
                    ));
                }
            }
        }

        match line.direction {
            PostingDirection::Debit => {
                total_debit = total_debit
                    .checked_add(line.amount_minor as i128)
                    .ok_or(DomainError::ArithmeticOverflow)?;
            }
            PostingDirection::Credit => {
                total_credit = total_credit
                    .checked_add(line.amount_minor as i128)
                    .ok_or(DomainError::ArithmeticOverflow)?;
            }
        }
    }

    if total_debit != total_credit {
        return Err(DomainError::UnbalancedJournal {
            debit: total_debit,
            credit: total_credit,
        });
    }

    let mut pocket_delta_sum: i128 = 0;
    let mut deficit_delta_sum: i128 = 0;
    let mut per_pocket_deltas: std::collections::BTreeMap<Uuid, (i64, i128)> =
        std::collections::BTreeMap::new();

    for pline in pocket_lines {
        if pline.owner_scope_id != owner_scope_id {
            return Err(DomainError::CrossScopeReference {
                expected: owner_scope_id,
                actual: pline.owner_scope_id,
            });
        }
        if pline.delta_minor == 0 {
            return Err(DomainError::InvalidAmount(
                "pocket delta_minor must be non-zero".to_string(),
            ));
        }

        match pline.target {
            PocketTarget::VirtualPocket {
                pocket_id,
                pocket_type,
                current_balance_minor,
                explicit_consent,
            } => {
                if pline.delta_minor < 0 && pocket_type.is_protected() && !explicit_consent {
                    return Err(DomainError::ProtectedPocketConsentRequired {
                        pocket_id,
                        pocket_type,
                    });
                }
                let entry = per_pocket_deltas
                    .entry(pocket_id)
                    .or_insert((current_balance_minor, 0));
                entry.1 = entry
                    .1
                    .checked_add(pline.delta_minor as i128)
                    .ok_or(DomainError::ArithmeticOverflow)?;
                pocket_delta_sum = pocket_delta_sum
                    .checked_add(pline.delta_minor as i128)
                    .ok_or(DomainError::ArithmeticOverflow)?;
            }
            PocketTarget::UnfundedDeficit => {
                deficit_delta_sum = deficit_delta_sum
                    .checked_add(pline.delta_minor as i128)
                    .ok_or(DomainError::ArithmeticOverflow)?;
            }
        }
    }

    for (pocket_id, (current_balance, delta_sum)) in per_pocket_deltas {
        let resulting = (current_balance as i128)
            .checked_add(delta_sum)
            .ok_or(DomainError::ArithmeticOverflow)?;
        if resulting < 0 {
            return Err(DomainError::NegativePocketBalance {
                pocket_id,
                resulting,
            });
        }
        if i64::try_from(resulting).is_err() {
            return Err(DomainError::ArithmeticOverflow);
        }
    }

    let combined_alloc_delta = pocket_delta_sum
        .checked_add(deficit_delta_sum)
        .ok_or(DomainError::ArithmeticOverflow)?;
    if combined_alloc_delta != net_liquid_delta {
        return Err(DomainError::PocketConservationMismatch {
            pocket_delta: pocket_delta_sum,
            deficit_delta: deficit_delta_sum,
            liquid_delta: net_liquid_delta,
        });
    }

    let new_deficit = (current_unfunded_deficit_minor as i128)
        .checked_add(deficit_delta_sum)
        .ok_or(DomainError::ArithmeticOverflow)?;
    if new_deficit > 0 {
        return Err(DomainError::PositiveUnfundedDeficit {
            resulting: new_deficit,
        });
    }

    Ok(ValidatedJournal {
        total_debit_minor: i64::try_from(total_debit)
            .map_err(|_| DomainError::ArithmeticOverflow)?,
        total_credit_minor: i64::try_from(total_credit)
            .map_err(|_| DomainError::ArithmeticOverflow)?,
        net_liquid_delta_minor: i64::try_from(net_liquid_delta)
            .map_err(|_| DomainError::ArithmeticOverflow)?,
        new_unfunded_deficit_minor: i64::try_from(new_deficit)
            .map_err(|_| DomainError::ArithmeticOverflow)?,
    })
}
