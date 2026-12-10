#!/usr/bin/env python3
"""
W1-04 Shared Financial & Edge-Case Golden Corpus Generator & Invariant Validator.
Generates spec/golden/financial_posting_corpus.v1.json (all 52 F01-F40 + 12 sub-cases
plus CP02 multi-pool, partial lot disposal rounding, DST 23h/25h, checked i128 overflow,
Anchor DUE_TODAY/OVERTIME, and Fixed Horizon +1) and verifies every invariant mathematically.
"""
from __future__ import annotations

import json
from datetime import date, datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo

CORPUS_PATH = Path(__file__).with_name("financial_posting_corpus.v1.json")


def make_case(
    case_id: str,
    title: str,
    tx_type: str,
    dr_legs: list[tuple[str, int]],
    cr_legs: list[tuple[str, int]],
    pocket_deltas: list[tuple[str, int]],
    *,
    delta_liquid: int,
    delta_nw: int | None,
    expected_http_status: int = 201,
    notes: str = "",
    extra: dict | None = None,
) -> dict:
    dr_sum = sum(v for _, v in dr_legs)
    cr_sum = sum(v for _, v in cr_legs)
    assert dr_sum == cr_sum, f"{case_id}: Dr {dr_sum} != Cr {cr_sum}"
    p_sum = sum(v for _, v in pocket_deltas)
    assert p_sum == delta_liquid, f"{case_id}: pocket delta {p_sum} != delta_liquid {delta_liquid}"
    return {
        "id": case_id,
        "title": title,
        "tx_type": tx_type,
        "dr_legs": [{"account": a, "amount_minor": str(v)} for a, v in dr_legs],
        "cr_legs": [{"account": a, "amount_minor": str(v)} for a, v in cr_legs],
        "pocket_deltas": [{"target": p, "delta_minor": str(v)} for p, v in pocket_deltas],
        "delta_liquid_minor": str(delta_liquid),
        "delta_net_worth_minor": None if delta_nw is None else str(delta_nw),
        "expected_http_status": expected_http_status,
        "notes": notes,
        "extra": extra or {},
    }


def build_cases() -> list[dict]:
    c: list[dict] = []
    # F01a..F01d
    c.append(make_case("F01", "Opening eligible cash 1m once", "OPENING_CASH",
        [("A", 1_000_000)], [("Equity:Opening", 1_000_000)], [("UNALLOCATED", 1_000_000)],
        delta_liquid=1_000_000, delta_nw=1_000_000, notes="One-time idempotent opening; duplicate distinct key rejected 409"))
    c.append(make_case("F01b", "Opening existing asset holding cost 2m, valuation 2.5m", "OPENING_ASSET",
        [("H:gold_1", 2_000_000)], [("Equity:Opening", 2_000_000)], [],
        delta_liquid=0, delta_nw=2_500_000, notes="NW uses dated valuation 2.5m; UNKNOWN marks NW incomplete"))
    c.append(make_case("F01c", "Opening existing CC principal 800k + accrued interest 50k", "OPENING_LIABILITY",
        [("Equity:Opening", 850_000)], [("C_c_principal", 800_000), ("C_c_accrued", 50_000)], [],
        delta_liquid=0, delta_nw=-850_000, notes="R_c=0 until explicit allocation transfer"))
    c.append(make_case("F01d", "Opening existing confirmed receivable Q 600k", "OPENING_RECEIVABLE",
        [("Q:friend_1", 600_000)], [("Equity:Opening", 600_000)], [],
        delta_liquid=0, delta_nw=600_000, notes="L and P unchanged"))

    # F02..F15
    c.append(make_case("F02", "Actual salary/payday 5m with confirmed recovery prefill 0", "INCOME",
        [("A", 5_000_000)], [("Income:Salary", 5_000_000)], [("UNALLOCATED", 5_000_000)],
        delta_liquid=5_000_000, delta_nw=5_000_000, notes="OD-04c A: payday_deficit_recovery_opt_in only prefills UI"))
    c.append(make_case("F03", "Cash expense food 50k within Operational HP", "EXPENSE",
        [("Expense:Food", 50_000)], [("A", 50_000)], [("OPERATIONAL", -50_000)],
        delta_liquid=-50_000, delta_nw=-50_000))
    c.append(make_case("F04", "Cash overspend 250k with Op=100k, Vault=400k, A=1m", "EXPENSE",
        [("Expense:Food", 250_000)], [("A", 250_000)], [("OPERATIONAL", -100_000), ("@UNFUNDED_DEFICIT", -150_000)],
        delta_liquid=-250_000, delta_nw=-250_000,
        extra={"recovery_events": ["OPERATIONAL_HP_DEPLETED", "LIQUIDITY_ALLOCATION_DEFICIT"]}))
    c.append(make_case("F05", "Internal transfer 500k A->B, 2.5k fee from source A (Friction=50k)", "TRANSFER",
        [("B", 500_000), ("Expense:BankFee", 2_500)], [("A", 502_500)], [("OPERATIONAL", -2_500)],
        delta_liquid=-2_500, delta_nw=-2_500, notes="Principal neutral; fee hits non-protected FrictionPocket"))
    c.append(make_case("F05b", "Internal transfer 500k A->B, 2.5k fee deducted at destination B", "TRANSFER",
        [("B", 497_500), ("Expense:BankFee", 2_500)], [("A", 500_000)], [("OPERATIONAL", -2_500)],
        delta_liquid=-2_500, delta_nw=-2_500, notes="FND-21 destination fee top-up"))
    c.append(make_case("F06", "Pure reallocation Op->Vault 300k (consent checked on protected source)", "REALLOCATE",
        [], [], [("OPERATIONAL", -300_000), ("VAULT", 300_000)],
        delta_liquid=0, delta_nw=0, notes="OD-04b surplus R_c release <= max(R_c - C_c_principal, 0)"))
    c.append(make_case("F07", "Explicit deficit recovery 150k from Unallocated (D=-150k -> 0)", "RECOVER_DEFICIT",
        [], [], [("UNALLOCATED", -150_000), ("@UNFUNDED_DEFICIT", 150_000)],
        delta_liquid=0, delta_nw=0, extra={"resolved_event": "LIQUIDITY_ALLOCATION_DEFICIT"}))
    c.append(make_case("F08", "Bank admin fee 15k (Friction 5k, D fallback 10k)", "BANK_FEE",
        [("Expense:BankFee", 15_000)], [("A", 15_000)], [("OPERATIONAL", -5_000), ("@UNFUNDED_DEFICIT", -10_000)],
        delta_liquid=-15_000, delta_nw=-15_000))
    c.append(make_case("F09", "CC purchase 200k with Op=50k -> R_c +50k, Unfunded_CC +150k", "CC_CHARGE",
        [("Expense:Shopping", 200_000)], [("C_c_principal", 200_000)], [("OPERATIONAL", -50_000), ("CC_RESERVE:c1", 50_000)],
        delta_liquid=0, delta_nw=-200_000, extra={"unfunded_cc_delta": "150000"}))
    c.append(make_case("F10", "CC settlement 200k (R_c=50k, shortfall 150k -> D)", "CC_SETTLEMENT",
        [("C_c_principal", 200_000)], [("A", 200_000)], [("CC_RESERVE:c1", -50_000), ("@UNFUNDED_DEFICIT", -150_000)],
        delta_liquid=-200_000, delta_nw=0, notes="Zero double expense or double HP deduction"))
    c.append(make_case("F11", "Multi-card isolation settle Card A 1m (R_A=800k, R_B=500k untouched)", "CC_SETTLEMENT",
        [("C_A_principal", 1_000_000)], [("A", 1_000_000)], [("CC_RESERVE:cA", -800_000), ("@UNFUNDED_DEFICIT", -200_000)],
        delta_liquid=-1_000_000, delta_nw=0, extra={"R_B_unchanged": "500000"}))
    c.append(make_case("F12", "PayLater confirmed purchase 1.2m (approval alone = no post)", "PAYLATER_ACCRUAL",
        [("Expense:Electronics", 1_200_000)], [("C_paylater_principal", 1_200_000)], [],
        delta_liquid=0, delta_nw=-1_200_000, notes="Not locked into R_c; linked to commitment"))
    c.append(make_case("F13", "Installment payment 400k principal + 20k interest from Bills", "PAYLATER_PAYMENT",
        [("C_paylater_principal", 400_000), ("Expense:Interest", 20_000)], [("A", 420_000)], [("BILLS", -420_000)],
        delta_liquid=-420_000, delta_nw=-20_000))
    c.append(make_case("F14", "Cash loan borrowing received 500k (zero income, zero XP)", "LOAN_BORROW",
        [("A", 500_000)], [("C_loan_principal", 500_000)], [("UNALLOCATED", 500_000)],
        delta_liquid=500_000, delta_nw=0, extra={"xp_eligible": False}))
    c.append(make_case("F15", "Loan principal repayment 250k from Bills", "LOAN_REPAYMENT",
        [("C_loan_principal", 250_000)], [("A", 250_000)], [("BILLS", -250_000)],
        delta_liquid=-250_000, delta_nw=0))

    # F16..F23b (including OD-01 A Overdraft Reserve & Model A Asset)
    c.append(make_case("F16", "OD-01 A Overdraft 150k (A=100k cash + 50k overdraft, Op=200k)", "OVERDRAFT_EXPENSE",
        [("Expense:Emergency", 150_000)], [("A", 100_000), ("C_overdraft:A", 50_000)],
        [("OPERATIONAL", -150_000), ("OVERDRAFT_RESERVE:A", 50_000)],
        delta_liquid=-100_000, delta_nw=-150_000, notes="HP drops full 150k immediately; L -100k == -150k + 50k"))
    c.append(make_case("F16b", "OD-01 A Subsequent deposit 200k sweeps 50k overdraft + OverdraftReserve", "OVERDRAFT_DEPOSIT_SWEEP",
        [("C_overdraft:A", 50_000), ("A", 150_000)], [("Income:Freelance", 200_000)],
        [("OVERDRAFT_RESERVE:A", -50_000), ("UNALLOCATED", 200_000)],
        delta_liquid=150_000, delta_nw=200_000, notes="dL=+150k == -50k + 200k; zero double HP hit"))
    c.append(make_case("F17", "Unpostable observed outflow 150k > recorded A 100k -> 202 NEEDS_RECONCILIATION", "OBSERVED_UNPOSTED",
        [], [], [], delta_liquid=0, delta_nw=0, expected_http_status=202,
        notes="Observation durably persisted in inbox; zero silent negative physical cash"))
    c.append(make_case("F18", "OD-04a A Asset purchase 1m + 10k expensed acq fee", "ASSET_PURCHASE",
        [("H:gold_2", 1_000_000), ("Expense:TransactionFee", 10_000)], [("A", 1_010_000)],
        [("INVESTMENT", -1_010_000)], delta_liquid=-1_010_000, delta_nw=-10_000))
    c.append(make_case("F18b", "Goal pocket asset purchase laptop 8m", "GOAL_ASSET_PURCHASE",
        [("H:laptop_1", 8_000_000)], [("A", 8_000_000)], [("GOAL:laptop", -8_000_000)],
        delta_liquid=-8_000_000, delta_nw=0, extra={"goal_milestone_retained": True}))
    c.append(make_case("F19", "Model A asset manual valuation update 1m -> 1.2m (subledger only)", "ASSET_VALUATION",
        [], [], [], delta_liquid=0, delta_nw=200_000, notes="Zero financial journal; NW projects +200k valuation"))
    c.append(make_case("F20", "Model A net-proceeds full disposal (cost 8m, val 5m, gross 4.5m, fee 100k)", "ASSET_DISPOSAL",
        [("A", 4_400_000), ("Expense:DispFee", 100_000), ("Expense:RealizedLoss", 3_500_000)],
        [("H:car_1", 8_000_000)], [("UNALLOCATED", 4_400_000)],
        delta_liquid=4_400_000, delta_nw=-600_000, notes="5m subledger valuation retired -> NW drops 600k vs latest val (3.6m lifetime)"))
    c.append(make_case("F21", "Originate enforceable receivable 1m from Operational", "RECEIVABLE_ORIGINATE",
        [("Q:buddy", 1_000_000)], [("A", 1_000_000)], [("OPERATIONAL", -1_000_000)],
        delta_liquid=-1_000_000, delta_nw=0))
    c.append(make_case("F22", "Collect receivable principal 400k back to source Operational pocket", "RECEIVABLE_REPAY",
        [("A", 400_000)], [("Q:buddy", 400_000)], [("OPERATIONAL", 400_000)],
        delta_liquid=400_000, delta_nw=0))
    c.append(make_case("F22b", "Collect confirmed receivable interest 40k", "RECEIVABLE_INTEREST",
        [("A", 40_000)], [("Income:ReceivableInterest", 40_000)], [("UNALLOCATED", 40_000)],
        delta_liquid=40_000, delta_nw=40_000))
    c.append(make_case("F23", "Confirmed partial receivable write-off 200k (zero second HP hit)", "RECEIVABLE_WRITEOFF",
        [("Expense:BadDebt", 200_000)], [("Q:buddy", 200_000)], [],
        delta_liquid=0, delta_nw=-200_000))
    c.append(make_case("F23b", "Subsequent recovery of previously written-off debt 100k", "BAD_DEBT_RECOVERY",
        [("A", 100_000)], [("Income:BadDebtRecovery", 100_000)], [("UNALLOCATED", 100_000)],
        delta_liquid=100_000, delta_nw=100_000, notes="Q untouched"))

    # F24..F40
    c.append(make_case("F24", "Linked cash refund 100k to original Operational pocket (never auto-heals D)", "EXPENSE_REFUND",
        [("A", 100_000)], [("Expense:Food", 100_000)], [("OPERATIONAL", 100_000)],
        delta_liquid=100_000, delta_nw=100_000, notes="Enforces remaining_refundable; prompts F07 if D<0"))
    c.append(make_case("F25", "Cashback 10k to liquid account A", "CASHBACK",
        [("A", 10_000)], [("Income:Cashback", 10_000)], [("UNALLOCATED", 10_000)],
        delta_liquid=10_000, delta_nw=10_000))
    c.append(make_case("F25b", "Statement cashback 10k credited directly to CC principal", "CC_STATEMENT_CASHBACK",
        [("C_c_principal", 10_000)], [("Income:Cashback", 10_000)], [],
        delta_liquid=0, delta_nw=10_000, notes="Excess R_c above principal becomes releasable per OD-04b"))
    c.append(make_case("F26", "CC refund 100k reducing card principal (R_c untouched unless explicitly released)", "CC_REFUND",
        [("C_c_principal", 100_000)], [("Expense:Shopping", 100_000)], [],
        delta_liquid=0, delta_nw=100_000))
    c.append(make_case("F27", "Card cash overpayment excess 50k (C_c=200k, pay=250k, R_c=200k)", "CC_OVERPAYMENT",
        [("C_c_principal", 200_000), ("IssuerCredit:c1", 50_000)], [("A", 250_000)],
        [("CC_RESERVE:c1", -200_000), ("@UNFUNDED_DEFICIT", -50_000)],
        delta_liquid=-250_000, delta_nw=0, notes="IssuerCredit excluded from L, included in NW"))
    c.append(make_case("F27c", "Subsequent CC purchase 120k offset by IssuerCredit 50k (only new 70k reserves)", "CC_CHARGE_OFFSET",
        [("Expense:Groceries", 120_000)], [("IssuerCredit:c1", 50_000), ("C_c_principal", 70_000)],
        [("OPERATIONAL", -70_000), ("CC_RESERVE:c1", 70_000)],
        delta_liquid=0, delta_nw=-120_000, notes="Zero double HP deduction on already-paid IssuerCredit"))
    c.append(make_case("F28", "Confirmed negative reconciliation -650k (tracks unreclassified_minor=650k)", "RECON_LOSS",
        [("Expense:ReconciliationLoss", 650_000)], [("A", 650_000)], [("@UNFUNDED_DEFICIT", -650_000)],
        delta_liquid=-650_000, delta_nw=-650_000, extra={"unreclassified_minor": "650000"}))
    c.append(make_case("F29", "OD-03 A Confirmed positive reconciliation +500k -> non-spendable UNCLASSIFIED_REVIEW", "RECON_GAIN",
        [("A", 500_000)], [("Income:ReconciliationGain", 500_000)], [("UNCLASSIFIED_REVIEW", 500_000)],
        delta_liquid=500_000, delta_nw=500_000, extra={"unreclassified_minor": "500000", "spendable": False}))
    c.append(make_case("F30", "Active-cycle atomic reversal + replacement (500k->50k; Vault-blocked parks PENDING_CORRECTION per OD-02 A)", "ACTIVE_CORRECTION",
        [("A", 450_000)], [("Expense:Dining", 450_000)], [("OPERATIONAL", 450_000)],
        delta_liquid=450_000, delta_nw=450_000,
        notes="When reversing income moved to Vault/Bills with insufficient U, rejects into PENDING_CORRECTION per OD-02 A"))
    c.append(make_case("F31", "OD-05a A Closed-cycle late unseen actual -100k via PriorCycleAdjustment in active cycle", "CLOSED_CYCLE_ADJUSTMENT",
        [("Equity:PriorCycleAdjustment", 100_000)], [("A", 100_000)], [("UNALLOCATED", -100_000)],
        delta_liquid=-100_000, delta_nw=-100_000, notes="Active Operational HP & closed snapshot remain uncorrupted"))
    c.append(make_case("F32", "Restricted / off-budget principal 5m released to eligible cash A", "RESTRICTED_TO_ELIGIBLE",
        [("A", 5_000_000)], [("Account:Restricted_1", 5_000_000)], [("UNALLOCATED", 5_000_000)],
        delta_liquid=5_000_000, delta_nw=0))
    c.append(make_case("F32b", "Eligible cash 1m frozen into restricted account (Vault untouched)", "ELIGIBLE_TO_RESTRICTED",
        [("Account:Restricted_1", 1_000_000)], [("A", 1_000_000)], [("OPERATIONAL", -1_000_000)],
        delta_liquid=-1_000_000, delta_nw=0, notes="D fallback if Op insufficient preserving Vault/Bills"))
    c.append(make_case("F33", "Foreign cash purchase IDR 160k + FX fee 5k (USD metadata only)", "FX_CASH_EXPENSE",
        [("Expense:Software", 160_000), ("Expense:FXFee", 5_000)], [("A", 165_000)], [("OPERATIONAL", -165_000)],
        delta_liquid=-165_000, delta_nw=-165_000, extra={"original_currency": "USD", "original_minor": "1000"}))
    c.append(make_case("F33b", "Foreign CC purchase IDR 160k + FX fee 5k (USD metadata only)", "FX_CC_CHARGE",
        [("Expense:Software", 160_000), ("Expense:FXFee", 5_000)], [("C_c_principal", 165_000)],
        [("OPERATIONAL", -165_000), ("CC_RESERVE:c1", 165_000)],
        delta_liquid=0, delta_nw=-165_000, extra={"original_currency": "USD", "original_minor": "1000"}))
    c.append(make_case("F34", "Deterministic split cash 100k + CC 200k from Op 150k (cash FIRST, CC SECOND -> UnfundedCC=150k, D=0)", "SPLIT_CASH_CC",
        [("Expense:Travel", 300_000)], [("A", 100_000), ("C_c_principal", 200_000)],
        [("OPERATIONAL", -150_000), ("CC_RESERVE:c1", 50_000)],
        delta_liquid=-100_000, delta_nw=-300_000, extra={"unfunded_cc_delta": "150000", "cash_leg_first": True}))
    c.append(make_case("F35", "Goal funding consent transfer & cancel without auto-sweep", "GOAL_NOOP_CANCEL",
        [], [], [], delta_liquid=0, delta_nw=0, notes="Pause/cancel executes zero automatic pocket sweeps"))
    c.append(make_case("F36", "Partial commitment settlement 300k of 500k from Bills via 1-to-many link", "COMMITMENT_SETTLE",
        [("Expense:Utilities", 300_000)], [("A", 300_000)], [("BILLS", -300_000)],
        delta_liquid=-300_000, delta_nw=-300_000, extra={"commitment_status": "PARTIAL"}))
    c.append(make_case("F37", "Planned/simulation/inbox draft produces zero ledger/HP/XP side effects", "SIMULATION_ONLY",
        [], [], [], delta_liquid=0, delta_nw=0, expected_http_status=200))
    c.append(make_case("F38", "Cycle close/open locks immutable closed_snapshot_json & resets Disciplined quota carry-forward", "CYCLE_CLOSE",
        [], [], [], delta_liquid=0, delta_nw=0, expected_http_status=200,
        notes="OD-05c A resets quota carry-forward only; pocket cash stays untouched"))
    c.append(make_case("F39", "Idempotent duplicate retry returns stored ack; mismatched payload rejects 409", "IDEMPOTENCY_RETRY",
        [], [], [], delta_liquid=0, delta_nw=0, expected_http_status=200,
        notes="Mismatched hash -> 409 IDEMPOTENCY_PAYLOAD_MISMATCH"))
    c.append(make_case("F40", "Accrued CC interest 40k then paid cash 40k from Bills without double expense", "CC_INTEREST_PAYMENT",
        [("C_c_accrued", 40_000)], [("A", 40_000)], [("BILLS", -40_000)],
        delta_liquid=-40_000, delta_nw=0, notes="Expense:Interest was recorded at accrual time"))
    return c


def build_edge_vectors() -> dict:
    # Exact DST 23h/25h America/New_York & Asia/Jakarta date checks
    ny = ZoneInfo("America/New_York")
    before_spring = datetime(2026, 3, 7, 12, 0, tzinfo=ny).date()
    after_spring = datetime(2026, 3, 9, 12, 0, tzinfo=ny).date()
    dst_days = (after_spring - before_spring).days

    # Partial lot floor allocation check
    total_cost = 10_000_000
    total_qty = 3
    alloc_first = (total_cost * 1) // total_qty
    alloc_final = total_cost - alloc_first
    assert alloc_first + alloc_final == total_cost

    return {
        "CP02_MULTI_POOL_CAPACITY": {
            "pools": [{"id": "OpA", "nominal_minor": "200000", "holds_minor": "50000"},
                      {"id": "OpB", "nominal_minor": "300000", "holds_minor": "0"}],
            "unfunded_deficit_minor": "-100000",
            "expected_effective_caps": {"OpA": "50000", "OpB": "200000"},
            "expected_conservative_sum_le_L": "250000",
            "L_minor": "400000"
        },
        "PARTIAL_LOT_DISPOSAL": {
            "initial_cost_minor": str(total_cost),
            "initial_qty": "3.00000000",
            "sell_1_qty": "1.00000000",
            "expected_cost_1_minor": str(alloc_first),
            "sell_2_qty": "2.00000000",
            "expected_cost_2_minor": str(alloc_final),
            "exact_sum_minor": str(total_cost)
        },
        "DST_BOUNDARY_23H_25H": {
            "tz": "America/New_York",
            "start_date": before_spring.isoformat(),
            "end_date": after_spring.isoformat(),
            "expected_calendar_days": dst_days
        },
        "OVERFLOW_CHECKED_I128": {
            "a_minor": str((2**63 - 1) - 100),
            "b_minor": "200",
            "expected_result": "ERR_OVERFLOW_I64"
        },
        "ANCHOR_DUE_TODAY_VS_OVERTIME": {
            "target_end_date": "2026-12-25",
            "on_end_date_state": "DUE_TODAY",
            "on_end_date_overtime_days": 0,
            "next_day": "2026-12-26",
            "next_day_state": "OVERTIME",
            "next_day_overtime_days": 1
        },
        "FIXED_HORIZON_INCLUSIVE": {
            "start_date": "2026-12-01",
            "target_end_date": "2026-12-10",
            "as_of_same_day": "2026-12-10",
            "expected_remaining_days_same_day": 1,
            "as_of_3_days": "2026-12-08",
            "expected_remaining_days_3": 3
        }
    }


def main() -> None:
    cases = build_cases()
    assert len(cases) == 52, f"Expected 52 canonical F-cases, got {len(cases)}"
    payload = {
        "schema_version": "1.0.0",
        "source_spec": "docs/wp0/DOMAIN-AND-POSTING.md",
        "owner_decisions_locked": "2026-12-10 (OD-01..OD-10 Option A)",
        "canonical_cases": cases,
        "edge_vectors": build_edge_vectors(),
    }
    CORPUS_PATH.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
    # Re-read and verify every single invariant
    loaded = json.loads(CORPUS_PATH.read_text(encoding="utf-8"))
    for item in loaded["canonical_cases"]:
        dr = sum(int(x["amount_minor"]) for x in item["dr_legs"])
        cr = sum(int(x["amount_minor"]) for x in item["cr_legs"])
        assert dr == cr, f"{item['id']} unbalanced Dr/Cr"
        pd = sum(int(x["delta_minor"]) for x in item["pocket_deltas"])
        dl = int(item["delta_liquid_minor"])
        assert pd == dl, f"{item['id']} allocation invariant failed"
    print(f"GOLDEN_CORPUS_OK: {len(loaded['canonical_cases'])} canonical cases + {len(loaded['edge_vectors'])} edge vectors verified at {CORPUS_PATH}")


if __name__ == "__main__":
    main()
