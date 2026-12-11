#!/usr/bin/env python3
"""Spec-only validator for W1-04 Shared Golden Corpus candidate.

Verifies:
1. Lossless JSON wire safety: zero bare JSON integers outside JS safe integer
   range [-9007199254740991, 9007199254740991], canonical decimal strings for
   large/precision amounts, i64 bounds via checked integers, and rejection of
   malformed decimal strings, floats, bools, and i64 overflow/underflow.
2. Exact 1:1 parity and semantic verification of all 33 B06 vectors against
   docs/wp0/w0_01_b06_vectors.v1.json.
3. Strict typed account mapping tying balanced Dr == Cr journals directly to
   state deltas (L, eligible_accounts, Restricted, Receivables, IssuerCredit,
   C_total, per-card balances, and Model A H cost/valuation).
4. Mandatory full pocket_deltas dictionary equality (no omitted pockets, no
   phantom deltas, sum(dP) + dD == dL).
5. Per-rule executable semantic verification across all 55 canonical matrix
   codes (F01..F40 + 15 subcases), reporting declared label coverage separately
   from executable semantic coverage.
6. Isolated adversarial mutation self-tests confirming exact failure reasons
   for unbalanced journals, balanced wrong amounts, phantom nominal offsets,
   wrong accounts, omitted pocket changes, wrong card, isolated silent Vault
   debit, B06 tampering, and unsafe raw JSON integer literals.

IMPORTANT: Spec-only self-check; NOT runtime verification of Rust/Flutter/TS code.
"""

from __future__ import annotations

import copy
import json
import re
import sys
from datetime import date, datetime
from pathlib import Path
from zoneinfo import ZoneInfo

REPO_ROOT = Path(__file__).resolve().parents[2]
B06_VECTORS_JSON = REPO_ROOT / "docs/wp0/w0_01_b06_vectors.v1.json"
CORPUS_JSON = REPO_ROOT / "docs/plans/w1_04_golden_corpus_candidate.v1.json"

I64_MAX = 2**63 - 1
I64_MIN = -(2**63)
JS_MAX_SAFE_INT = 2**53 - 1
JS_MIN_SAFE_INT = -JS_MAX_SAFE_INT
CANONICAL_DECIMAL_RE = re.compile(r"^(0|-?[1-9][0-9]*)$")

REQUIRED_MATRIX_CODES = {
    "F01", "F01b", "F01c", "F01d",
    "F02", "F03", "F04", "F05", "F05b", "F06", "F07", "F08",
    "F09", "F10", "F11", "F12", "F13", "F14", "F15",
    "F16", "F16b", "F16c", "F17",
    "F18", "F18b", "F19", "F20", "F21", "F22", "F22b", "F23", "F23b",
    "F24", "F25", "F25b", "F26", "F26b", "F27", "F27c",
    "F28", "F29", "F30", "F31", "F32", "F32b", "F32c",
    "F33", "F33b", "F34", "F35", "F36", "F37", "F38", "F39", "F40",
}

# Strict typed chart of accounts for W1-04 posting vectors
ELIGIBLE_ACCOUNTS = {"A", "B"}
RESTRICTED_ACCOUNTS = {"Account:Restricted"}
OFF_BUDGET_COST_ACCOUNTS = {"H"}
RECEIVABLE_ACCOUNTS = {"Q"}
ISSUER_CREDIT_ACCOUNTS = {"IssuerCredit_c"}
LIABILITY_ACCOUNTS: dict[str, tuple[str, str]] = {
    "C_A_principal": ("C_A", "principal"),
    "C_B_principal": ("C_B", "principal"),
    "C_c_principal": ("C_c", "principal"),
    "C_c_accrued": ("C_c", "accrued"),
    "C_loan_principal": ("C_loan", "principal"),
    "C_pl_principal": ("C_pl", "principal"),
    "C_overdraft": ("C_od", "principal"),
}
EXPENSE_ACCOUNTS = {
    "Expense:Food", "Expense:General", "Expense:Retail", "Expense:Supplies",
    "Expense:Rent", "Expense:Fee", "Expense:BankFee", "Expense:AcqFee",
    "Expense:DispFee", "Expense:FXFee", "Expense:Interest", "Expense:BadDebt",
    "Expense:RealizedLoss", "Expense:ReconciliationLoss",
}
INCOME_ACCOUNTS = {
    "Income:Salary", "Income:Cashback", "Income:ReceivableInterest",
    "Income:BadDebtRecovery", "Income:RealizedGain", "Income:ReconciliationGain",
}
EQUITY_ACCOUNTS = {
    "Equity:Opening", "Equity:PriorCycleAdjustment", "Equity:PriorUnvaluedRealization",
}
ALL_TYPED_ACCOUNTS = (
    ELIGIBLE_ACCOUNTS
    | RESTRICTED_ACCOUNTS
    | OFF_BUDGET_COST_ACCOUNTS
    | RECEIVABLE_ACCOUNTS
    | ISSUER_CREDIT_ACCOUNTS
    | set(LIABILITY_ACCOUNTS)
    | EXPENSE_ACCOUNTS
    | INCOME_ACCOUNTS
    | EQUITY_ACCOUNTS
)


def _parse_canonical_decimal_str(val: object, label: str, *, check_i64: bool = True) -> int:
    assert type(val) is str, f"{label}: expected canonical decimal str, got {type(val).__name__}"
    assert CANONICAL_DECIMAL_RE.fullmatch(val), f"{label}: malformed canonical decimal string {val!r}"
    parsed = int(val)
    if check_i64:
        assert I64_MIN <= parsed <= I64_MAX, f"{label}: out of i64 range ({parsed})"
    return parsed


def _check_int_bounds(val: object, label: str) -> int:
    if type(val) is int:
        assert JS_MIN_SAFE_INT <= val <= JS_MAX_SAFE_INT, (
            f"{label}: bare integer {val} outside JS safe integer range must use canonical decimal string"
        )
        assert I64_MIN <= val <= I64_MAX, f"{label}: out of i64 range ({val})"
        return val
    if type(val) is str:
        return _parse_canonical_decimal_str(val, label, check_i64=True)
    raise AssertionError(f"{label}: must be exact int or canonical decimal str, got {type(val).__name__}")


def load_corpus_lossless(raw_text: str) -> dict:
    def _checked_json_int(tok: str) -> int:
        val = int(tok)
        if val < JS_MIN_SAFE_INT or val > JS_MAX_SAFE_INT:
            raise AssertionError(
                f"unsafe_json_integer_outside_js_safe_range: bare JSON integer {tok} requires canonical decimal string"
            )
        return val

    return json.loads(raw_text, parse_int=_checked_json_int)


def _parse_pockets(state: dict, label: str) -> dict[str, int]:
    return {k: _check_int_bounds(v, f"{label}.pockets[{k}]") for k, v in state["pockets"].items()}


def _parse_journal_side(side: dict, label: str) -> dict[str, int]:
    out: dict[str, int] = {}
    for acct, raw_amt in side.items():
        assert acct in ALL_TYPED_ACCOUNTS, f"{label}: untyped/unknown account {acct!r}"
        amt = _check_int_bounds(raw_amt, f"{label}[{acct}]")
        assert amt > 0, f"{label}[{acct}]: journal line must be > 0, got {amt}"
        out[acct] = amt
    return out


def _compute_nw(state: dict, label: str) -> int:
    l_val = _check_int_bounds(state["L"], f"{label}.L")
    rest = _check_int_bounds(state.get("Restricted", 0), f"{label}.Restricted")
    off = _check_int_bounds(state.get("OffBudget_known", 0), f"{label}.OffBudget_known")
    recv = _check_int_bounds(state.get("Receivables", 0), f"{label}.Receivables")
    ic = _check_int_bounds(state.get("IssuerCredit", 0), f"{label}.IssuerCredit")
    liab = _check_int_bounds(state.get("C_total", state.get("Liabilities", 0)), f"{label}.C_total")
    return l_val + rest + off + recv + ic - liab


def _assert_state_invariants(state: dict, label: str) -> None:
    l_val = _check_int_bounds(state["L"], f"{label}.L")
    assert l_val >= 0, f"{label}: physical liquidity L={l_val} < 0"
    pockets = _parse_pockets(state, label)
    for pname, pval in pockets.items():
        assert pval >= 0, f"{label}: pocket {pname}={pval} < 0"
    d_val = _check_int_bounds(state["D"], f"{label}.D")
    assert d_val <= 0, f"{label}: deficit D={d_val} > 0"
    p_sum = sum(pockets.values())
    assert p_sum + d_val == l_val, f"{label}: L={l_val} != P({p_sum}) + D({d_val})"
    if "eligible_accounts" in state:
        elig_sum = sum(
            _check_int_bounds(v, f"{label}.elig[{k}]") for k, v in state["eligible_accounts"].items()
        )
        assert elig_sum == l_val, f"{label}: sum(eligible_accounts)={elig_sum} != L={l_val}"
    if "cards" in state:
        cards = {k: _check_int_bounds(v, f"{label}.cards[{k}]") for k, v in state["cards"].items()}
        assert all(v >= 0 for v in cards.values()), f"{label}: negative card balance in {cards}"
        c_total = _check_int_bounds(state["C_total"], f"{label}.C_total")
        assert sum(cards.values()) == c_total, f"{label}: sum(cards)={sum(cards.values())} != C_total={c_total}"
    if "nw_known" in state:
        nw_val = _check_int_bounds(state["nw_known"], f"{label}.nw_known")
        computed_nw = _compute_nw(state, label)
        assert nw_val == computed_nw, f"{label}: nw_known={nw_val} != computed={computed_nw}"
    if "unknown_positions" in state and "nw_incomplete" in state:
        assert state["nw_incomplete"] == (state["unknown_positions"] > 0), (
            f"{label}: nw_incomplete={state['nw_incomplete']} vs unknown_positions={state['unknown_positions']}"
        )


def _net_dr(dr: dict[str, int], cr: dict[str, int], accts: set[str]) -> int:
    return sum(dr.get(a, 0) for a in accts) - sum(cr.get(a, 0) for a in accts)


def _verify_journal_and_state_deltas(
    pre: dict, post: dict, journal: dict | None, rule: str, label: str
) -> tuple[dict[str, int], dict[str, int]] | None:
    pre_l = _check_int_bounds(pre["L"], f"{label}.pre.L")
    post_l = _check_int_bounds(post["L"], f"{label}.post.L")
    dl = post_l - pre_l
    d_rest = _check_int_bounds(post.get("Restricted", 0), f"{label}.post.Rest") - _check_int_bounds(
        pre.get("Restricted", 0), f"{label}.pre.Rest"
    )
    d_recv = _check_int_bounds(post.get("Receivables", 0), f"{label}.post.Recv") - _check_int_bounds(
        pre.get("Receivables", 0), f"{label}.pre.Recv"
    )
    d_ic = _check_int_bounds(post.get("IssuerCredit", 0), f"{label}.post.IC") - _check_int_bounds(
        pre.get("IssuerCredit", 0), f"{label}.pre.IC"
    )
    d_c = _check_int_bounds(post.get("C_total", 0), f"{label}.post.C") - _check_int_bounds(
        pre.get("C_total", 0), f"{label}.pre.C"
    )
    d_off = _check_int_bounds(post.get("OffBudget_known", 0), f"{label}.post.Off") - _check_int_bounds(
        pre.get("OffBudget_known", 0), f"{label}.pre.Off"
    )

    if journal is None:
        assert dl == 0, f"{label}: none journal requires dL=0, got {dl}"
        assert d_rest == 0, f"{label}: none journal requires dRestricted=0, got {d_rest}"
        assert d_recv == 0, f"{label}: none journal requires dReceivables=0, got {d_recv}"
        assert d_ic == 0, f"{label}: none journal requires dIssuerCredit=0, got {d_ic}"
        assert d_c == 0, f"{label}: none journal requires dC_total=0, got {d_c}"
        if not rule.startswith("F19_"):
            assert d_off == 0, f"{label}: non-F19 none journal must keep OffBudget_known unchanged"
        return None

    dr = _parse_journal_side(journal["dr"], f"{label}.dr")
    cr = _parse_journal_side(journal["cr"], f"{label}.cr")
    assert dr and cr, f"{label}: non-empty dr and cr required"
    dr_sum = sum(dr.values())
    cr_sum = sum(cr.values())
    assert dr_sum == cr_sum and dr_sum > 0, f"{label}: unbalanced Dr={dr_sum} Cr={cr_sum}"

    # Tie typed balance-sheet accounts strictly to state deltas
    elig_dr = _net_dr(dr, cr, ELIGIBLE_ACCOUNTS)
    assert elig_dr == dl, f"{label}: ELIGIBLE_CASH delta mismatch (journal net_dr={elig_dr} != dL={dl})"
    if "eligible_accounts" in pre or "eligible_accounts" in post:
        assert "eligible_accounts" in pre and "eligible_accounts" in post, (
            f"{label}: eligible_accounts must appear in both pre and post"
        )
        touched_elig = (set(dr) | set(cr)) & ELIGIBLE_ACCOUNTS
        for acc in set(pre["eligible_accounts"]) | set(post["eligible_accounts"]) | touched_elig:
            pre_a = _check_int_bounds(pre["eligible_accounts"].get(acc, 0), f"{label}.pre.elig[{acc}]")
            post_a = _check_int_bounds(post["eligible_accounts"].get(acc, 0), f"{label}.post.elig[{acc}]")
            j_delta = dr.get(acc, 0) - cr.get(acc, 0)
            assert post_a - pre_a == j_delta, (
                f"{label}: eligible account {acc} delta {post_a - pre_a} != journal {j_delta}"
            )

    rest_dr = _net_dr(dr, cr, RESTRICTED_ACCOUNTS)
    assert rest_dr == d_rest, f"{label}: RESTRICTED delta mismatch ({rest_dr} != {d_rest})"

    recv_dr = _net_dr(dr, cr, RECEIVABLE_ACCOUNTS)
    assert recv_dr == d_recv, f"{label}: RECEIVABLE delta mismatch ({recv_dr} != {d_recv})"

    ic_dr = _net_dr(dr, cr, ISSUER_CREDIT_ACCOUNTS)
    assert ic_dr == d_ic, f"{label}: ISSUER_CREDIT delta mismatch ({ic_dr} != {d_ic})"

    liab_cr = sum(cr.get(a, 0) for a in LIABILITY_ACCOUNTS) - sum(dr.get(a, 0) for a in LIABILITY_ACCOUNTS)
    assert liab_cr == d_c, f"{label}: LIABILITY delta mismatch (journal net_cr={liab_cr} != dC_total={d_c})"

    if "cards" in pre or "cards" in post:
        assert "cards" in pre and "cards" in post, f"{label}: cards must appear in both pre and post"
        touched_cards = {LIABILITY_ACCOUNTS[a][0] for a in (set(dr) | set(cr)) if a in LIABILITY_ACCOUNTS}
        for cid in set(pre["cards"]) | set(post["cards"]) | touched_cards:
            pre_card = _check_int_bounds(pre["cards"].get(cid, 0), f"{label}.pre.cards[{cid}]")
            post_card = _check_int_bounds(post["cards"].get(cid, 0), f"{label}.post.cards[{cid}]")
            card_accts = {a for a, (c_name, _) in LIABILITY_ACCOUNTS.items() if c_name == cid}
            c_cr = sum(cr.get(a, 0) for a in card_accts) - sum(dr.get(a, 0) for a in card_accts)
            assert post_card - pre_card == c_cr, (
                f"{label}: cards[{cid}] delta {post_card - pre_card} != journal net_cr {c_cr}"
            )

    h_dr = _net_dr(dr, cr, OFF_BUDGET_COST_ACCOUNTS)
    if h_dr != 0 or ("H" in dr) or ("H" in cr):
        assert rule.startswith(("F01b_", "F18_", "F18b_", "F20_")), (
            f"{label}: off-budget holding account H touched by non-asset rule {rule}"
        )
    else:
        assert d_off == 0, f"{label}: OffBudget_known changed ({d_off}) without asset journal or valuation rule"

    return dr, cr


def _verify_pocket_deltas(pre: dict, post: dict, step: dict, dl: int, label: str) -> dict[str, int]:
    assert "pocket_deltas" in step, f"{label}: mandatory pocket_deltas field missing"
    raw_pd = step["pocket_deltas"]
    assert type(raw_pd) is dict, f"{label}: pocket_deltas must be dict"
    declared_pd: dict[str, int] = {}
    for k, v in raw_pd.items():
        amt = _check_int_bounds(v, f"{label}.pocket_deltas[{k}]")
        assert amt != 0, f"{label}: pocket_deltas[{k}] must be non-zero"
        declared_pd[k] = amt

    pre_p = _parse_pockets(pre, f"{label}.pre")
    post_p = _parse_pockets(post, f"{label}.post")
    actual_pd: dict[str, int] = {}
    for k in sorted(set(pre_p) | set(post_p)):
        diff = post_p.get(k, 0) - pre_p.get(k, 0)
        if diff != 0:
            actual_pd[k] = diff
    dd = _check_int_bounds(post["D"], f"{label}.post.D") - _check_int_bounds(pre["D"], f"{label}.pre.D")
    if dd != 0:
        actual_pd["@UNFUNDED_DEFICIT"] = dd

    assert declared_pd == actual_pd, (
        f"{label}: full pocket_deltas mismatch (declared={declared_pd} != actual={actual_pd})"
    )
    pd_sum = sum(declared_pd.values())
    assert pd_sum == dl, f"{label}: sum(pocket_deltas)={pd_sum} != dL={dl}"
    return declared_pd


def _ev_int(ev: dict, key: str, label: str) -> int:
    return _check_int_bounds(ev[key], f"{label}.event[{key}]")


def _single_expense_line(dr: dict[str, int], label: str) -> int:
    exp_items = [(k, v) for k, v in dr.items() if k in EXPENSE_ACCOUNTS]
    assert len(exp_items) == 1 and len(dr) == 1, f"{label}: expected single Expense:* Dr line, got {dr}"
    return exp_items[0][1]


def _single_cr_expense_line(cr: dict[str, int], label: str) -> int:
    exp_items = [(k, v) for k, v in cr.items() if k in EXPENSE_ACCOUNTS]
    assert len(exp_items) == 1 and len(cr) == 1, f"{label}: expected single Expense:* Cr reversal, got {cr}"
    return exp_items[0][1]


def _verify_rule_semantics(
    rule: str,
    pre: dict,
    post: dict,
    ev: dict,
    parsed_journal: tuple[dict[str, int], dict[str, int]] | None,
    pd: dict[str, int],
    label: str,
) -> set[str]:
    pre_p = _parse_pockets(pre, f"{label}.pre")
    post_p = _parse_pockets(post, f"{label}.post")
    pre_d = _check_int_bounds(pre["D"], f"{label}.pre.D")
    post_d = _check_int_bounds(post["D"], f"{label}.post.D")

    if rule == "F01_OPENING_CASH":
        amt = _ev_int(ev, "amount", label)
        dr, cr = parsed_journal
        assert dr == {ev["account"]: amt} and cr == {"Equity:Opening": amt}, f"{label}: {rule} journal mismatch"
        assert pd == {"U": amt}, f"{label}: {rule} pocket_deltas mismatch"
        return {"F01"}

    if rule == "F01b_OPENING_ASSET_KNOWN":
        cost = _ev_int(ev, "cost", label)
        val = _ev_int(ev, "valuation", label)
        dr, cr = parsed_journal
        assert dr == {"H": cost} and cr == {"Equity:Opening": cost}, f"{label}: {rule} journal mismatch"
        assert pd == {}, f"{label}: {rule} must have empty pocket_deltas"
        assert _check_int_bounds(post["OffBudget_known"], label) - _check_int_bounds(pre["OffBudget_known"], label) == val
        return {"F01b"}

    if rule == "F01b_OPENING_ASSET_UNKNOWN_VALUATION":
        cost = _ev_int(ev, "cost", label)
        assert ev["valuation"] is None
        dr, cr = parsed_journal
        assert dr == {"H": cost} and cr == {"Equity:Opening": cost}, f"{label}: {rule} journal mismatch"
        assert pd == {}
        assert post["unknown_positions"] == pre["unknown_positions"] + 1 and post["nw_incomplete"] is True
        return {"F01b"}

    if rule == "F01c_OPENING_LIABILITY_SPLIT":
        acc = ev["account"]
        prin = _ev_int(ev, "principal", label)
        accr = _ev_int(ev, "accrued", label)
        dr, cr = parsed_journal
        assert dr == {"Equity:Opening": prin + accr}, f"{label}: {rule} dr mismatch"
        assert cr == {f"{acc}_principal": prin, f"{acc}_accrued": accr}, f"{label}: {rule} cr mismatch"
        assert pd == {}
        return {"F01c"}

    if rule == "F01d_OPENING_RECEIVABLE":
        amt = _ev_int(ev, "amount", label)
        dr, cr = parsed_journal
        assert dr == {"Q": amt} and cr == {"Equity:Opening": amt} and pd == {}, f"{label}: {rule} mismatch"
        return {"F01d"}

    if rule == "F02_PAYDAY_INCOME_OD04C":
        amt = _ev_int(ev, "amount", label)
        dr, cr = parsed_journal
        assert dr == {ev["account"]: amt} and cr == {"Income:Salary": amt} and pd == {"U": amt}
        return {"F02"}

    if rule == "F03_EXPENSE_CASH":
        amt = _ev_int(ev, "amount", label)
        dr, cr = parsed_journal
        exp_amt = _single_expense_line(dr, label)
        assert exp_amt == amt, f"{label}: {rule} dr expense {exp_amt} != {amt}"
        assert cr == {ev["account"]: amt}, f"{label}: {rule} cr {cr} != {{{ev['account']}: {amt}}}"
        assert pd == {ev["pocket"]: -amt}, f"{label}: {rule} pocket_deltas mismatch"
        return {"F03"}

    if rule == "F04_OVERSPEND_CASH":
        amt = _ev_int(ev, "amount", label)
        dr, cr = parsed_journal
        exp_amt = _single_expense_line(dr, label)
        assert exp_amt == amt and cr == {ev["account"]: amt}, f"{label}: {rule} journal mismatch"
        src = ev["pocket"]
        p_avail = pre_p.get(src, 0)
        used_p = min(p_avail, amt)
        def_add = amt - used_p
        expected_pd = {"@UNFUNDED_DEFICIT": -def_add}
        if used_p > 0:
            expected_pd[src] = -used_p
        assert pd == expected_pd, f"{label}: {rule} pocket_deltas {pd} != {expected_pd}"
        return {"F04"}

    if rule == "F05_TRANSFER_FEE_SRC":
        prin = _ev_int(ev, "principal", label)
        fee = _ev_int(ev, "fee", label)
        dr, cr = parsed_journal
        assert dr == {ev["to"]: prin, "Expense:Fee": fee} and cr == {ev["from"]: prin + fee}
        assert sum(pd.values()) == -fee
        return {"F05"}

    if rule == "F05b_TRANSFER_FEE_DST":
        gross = _ev_int(ev, "gross", label)
        fee = _ev_int(ev, "fee", label)
        dr, cr = parsed_journal
        assert dr == {ev["to"]: gross - fee, "Expense:Fee": fee} and cr == {ev["from"]: gross}
        assert sum(pd.values()) == -fee
        return {"F05b"}

    if rule == "F06_REALLOCATE":
        assert parsed_journal is None
        amt = _ev_int(ev, "amount", label)
        assert pd == {ev["source"]: -amt, ev["target"]: amt}
        return {"F06"}

    if rule == "F06_RC_SURPLUS_RELEASE":
        assert parsed_journal is None
        amt = _ev_int(ev, "amount", label)
        c_total = _check_int_bounds(pre["C_total"], label)
        assert amt <= pre_p[ev["source"]] - c_total
        assert pd == {ev["source"]: -amt, ev["target"]: amt}
        return {"F06"}

    if rule == "F07_EXPLICIT_DEFICIT_RECOVERY":
        assert parsed_journal is None and ev["consented"] is True
        amt = _ev_int(ev, "amount", label)
        assert amt <= -pre_d and pd == {ev["source"]: -amt, "@UNFUNDED_DEFICIT": amt}
        return {"F07"}

    if rule == "F08_BANK_FEE":
        amt = _ev_int(ev, "amount", label)
        dr, cr = parsed_journal
        assert dr == {"Expense:BankFee": amt} and cr == {ev["account"]: amt}
        fric = pre_p.get("Friction", 0)
        f_take = min(fric, amt)
        d_take = amt - f_take
        expected_pd = {}
        if f_take > 0:
            expected_pd["Friction"] = -f_take
        if d_take > 0:
            expected_pd["@UNFUNDED_DEFICIT"] = -d_take
        assert pd == expected_pd
        return {"F08"}

    if rule == "F09_CC_PURCHASE":
        amt = _ev_int(ev, "amount", label)
        card = ev["card"]
        src = ev["source"]
        dr, cr = parsed_journal
        assert _single_expense_line(dr, label) == amt
        assert cr == {f"{card}_principal": amt}
        move = min(pre_p[src], amt)
        assert pd == {src: -move, "R_c": move}
        return {"F09"}

    if rule == "F10_CC_SETTLEMENT":
        amt = _ev_int(ev, "amount", label)
        card = ev["card"]
        dr, cr = parsed_journal
        assert dr == {f"{card}_principal": amt} and cr == {ev["account"]: amt}
        r_take = min(pre_p["R_c"], amt)
        d_take = amt - r_take
        expected_pd = {"R_c": -r_take}
        if d_take > 0:
            expected_pd["@UNFUNDED_DEFICIT"] = -d_take
        assert pd == expected_pd
        return {"F10"}

    if rule == "F11_MULTI_CARD_ISOLATION":
        amt = _ev_int(ev, "amount", label)
        card = ev["card"]
        dr, cr = parsed_journal
        assert dr == {f"{card}_principal": amt}, f"{label}: wrong card debited {dr} != {card}_principal"
        assert cr == {ev["account"]: amt}
        target_res = card.replace("C_", "R_")
        r_take = min(pre_p[target_res], amt)
        d_take = amt - r_take
        expected_pd = {target_res: -r_take}
        if d_take > 0:
            expected_pd["@UNFUNDED_DEFICIT"] = -d_take
        assert pd == expected_pd, f"{label}: wrong card reserve pocket_deltas {pd} != {expected_pd}"
        for other_res in ("R_A", "R_B"):
            if other_res != target_res and other_res in pre_p:
                assert post_p[other_res] == pre_p[other_res], f"{label}: other card reserve {other_res} mutated"
        return {"F11"}

    if rule == "F12_PAYLATER_PURCHASE":
        amt = _ev_int(ev, "amount", label)
        acc = ev["account"]
        dr, cr = parsed_journal
        assert sum(dr.values()) == amt and (set(dr) <= (EXPENSE_ACCOUNTS | {"H"}))
        assert cr == {f"{acc}_principal": amt} and pd == {}
        return {"F12"}

    if rule == "F13_INSTALLMENT_PRINCIPAL_PLUS_INTEREST":
        prin = _ev_int(ev, "principal", label)
        intr = _ev_int(ev, "interest", label)
        liab = ev["liability"]
        dr, cr = parsed_journal
        assert dr == {f"{liab}_principal": prin, "Expense:Interest": intr}
        assert cr == {ev["account"]: prin + intr} and pd == {"Bills": -(prin + intr)}
        return {"F13"}

    if rule == "F14_LOAN_BORROWING":
        amt = _ev_int(ev, "amount", label)
        liab = ev["liability"]
        dr, cr = parsed_journal
        assert dr == {ev["account"]: amt} and cr == {f"{liab}_principal": amt} and pd == {"U": amt}
        return {"F14"}

    if rule == "F15_LOAN_REPAYMENT":
        amt = _ev_int(ev, "amount", label)
        liab = ev["liability"]
        dr, cr = parsed_journal
        assert dr == {f"{liab}_principal": amt} and cr == {ev["account"]: amt} and pd == {ev["source"]: -amt}
        return {"F15"}

    if rule == "F27c_ISSUER_CREDIT_OFFSET":
        amt = _ev_int(ev, "amount", label)
        ic = _ev_int(ev, "issuer_credit_used", label)
        card = ev["card"]
        src = ev["source"]
        new_liab = amt - ic
        dr, cr = parsed_journal
        assert _single_expense_line(dr, label) == amt
        assert cr == {"IssuerCredit_c": ic, f"{card}_principal": new_liab}
        move = min(pre_p[src], new_liab)
        assert pd == {src: -move, "R_c": move}
        return {"F27c"}

    if rule == "F33_FOREIGN_CASH_METADATA_ONLY":
        amt = _ev_int(ev, "amount", label)
        fee = _ev_int(ev, "fx_fee", label)
        assert ev["display_currency_code"] != "IDR"
        dr, cr = parsed_journal
        assert dr == {"Expense:General": amt, "Expense:FXFee": fee}
        assert cr == {ev["account"]: amt + fee} and pd == {ev["pocket"]: -(amt + fee)}
        return {"F33"}

    if rule == "F33b_FOREIGN_CC_METADATA_ONLY":
        amt = _ev_int(ev, "amount", label)
        fee = _ev_int(ev, "fx_fee", label)
        assert ev["display_currency_code"] != "IDR"
        card = ev["card"]
        src = ev["source"]
        tot = amt + fee
        dr, cr = parsed_journal
        assert dr == {"Expense:General": amt, "Expense:FXFee": fee}
        assert cr == {f"{card}_principal": tot}
        move = min(pre_p[src], tot)
        assert pd == {src: -move, "R_c": move}
        return {"F33b"}

    if rule == "F34_SPLIT_CASH_FIRST":
        cash_leg = _ev_int(ev, "cash_amount", label)
        cc_leg = _ev_int(ev, "cc_amount", label)
        card = ev["card"]
        op_pre = pre_p["Op"]
        assert op_pre >= cash_leg
        dr, cr = parsed_journal
        assert _single_expense_line(dr, label) == cash_leg + cc_leg
        assert cr == {ev["account"]: cash_leg, f"{card}_principal": cc_leg}
        op_after_cash = op_pre - cash_leg
        cc_res_add = min(op_after_cash, cc_leg)
        assert pd == {"Op": -(cash_leg + cc_res_add), "R_c": cc_res_add}
        assert post_d == pre_d
        return {"F34"}

    if rule == "F40_ACCRUAL":
        amt = _ev_int(ev, "amount", label)
        card = ev["card"]
        dr, cr = parsed_journal
        assert dr == {"Expense:Interest": amt} and cr == {f"{card}_accrued": amt} and pd == {}
        return {"F40"}

    if rule == "F40_PAYMENT":
        amt = _ev_int(ev, "amount", label)
        card = ev["card"]
        dr, cr = parsed_journal
        assert dr == {f"{card}_accrued": amt} and cr == {ev["account"]: amt} and pd == {ev["source"]: -amt}
        return {"F40"}

    if rule == "F18_ASSET_PURCHASE_OD04A":
        cost = _ev_int(ev, "cost", label)
        fee = _ev_int(ev, "acq_fee", label)
        dr, cr = parsed_journal
        assert dr == {"H": cost, "Expense:AcqFee": fee} and cr == {ev["account"]: cost + fee}
        assert pd == {ev["pocket"]: -(cost + fee)}
        assert _check_int_bounds(post["OffBudget_known"], label) - _check_int_bounds(pre["OffBudget_known"], label) == cost
        return {"F18"}

    if rule == "F18b_GOAL_ASSET_PURCHASE":
        cost = _ev_int(ev, "cost", label)
        dr, cr = parsed_journal
        assert dr == {"H": cost} and cr == {ev["account"]: cost} and pd == {ev["pocket"]: -cost}
        assert _check_int_bounds(post["OffBudget_known"], label) - _check_int_bounds(pre["OffBudget_known"], label) == cost
        return {"F18b"}

    if rule == "F19_KNOWN_VALUATION":
        val = _ev_int(ev, "valuation", label)
        assert parsed_journal is None and pd == {}
        assert _check_int_bounds(post["OffBudget_known"], label) == val
        return {"F19"}

    if rule == "F19_UNKNOWN_VALUATION":
        assert parsed_journal is None and pd == {} and ev["valuation"] is None
        assert post["unknown_positions"] == pre["unknown_positions"] + 1 and post["nw_incomplete"] is True
        return {"F19"}

    if rule == "F20_MODEL_A_FULL_DISPOSAL":
        cost = _ev_int(ev, "cost", label)
        prior_val = _ev_int(ev, "prior_val", label)
        gross = _ev_int(ev, "gross", label)
        fee = _ev_int(ev, "fee", label)
        net = gross - fee
        dr, cr = parsed_journal
        expected_dr = {"A": net, "Expense:DispFee": fee}
        expected_cr = {"H": cost}
        if gross < cost:
            expected_dr["Expense:RealizedLoss"] = cost - gross
        elif gross > cost:
            expected_cr["Income:RealizedGain"] = gross - cost
        assert dr == expected_dr and cr == expected_cr and pd == {"U": net}
        assert _check_int_bounds(post["OffBudget_known"], label) - _check_int_bounds(pre["OffBudget_known"], label) == -prior_val
        return {"F20"}

    if rule == "F20_PARTIAL_LOT":
        rem_cost = _ev_int(ev, "remaining_cost", label)
        sold_qty = _ev_int(ev, "sold_qty_num", label)
        rem_qty = _ev_int(ev, "remaining_qty_num", label)
        gross = _ev_int(ev, "gross", label)
        fee = _ev_int(ev, "fee", label)
        net = gross - fee
        expected_cost_rel = (rem_cost * sold_qty) // rem_qty
        assert _ev_int(ev, "expected_cost_released", label) == expected_cost_rel
        dr, cr = parsed_journal
        expected_dr = {"A": net, "Expense:DispFee": fee}
        expected_cr = {"H": expected_cost_rel}
        if gross < expected_cost_rel:
            expected_dr["Expense:RealizedLoss"] = expected_cost_rel - gross
        elif gross > expected_cost_rel:
            expected_cr["Income:RealizedGain"] = gross - expected_cost_rel
        assert dr == expected_dr and cr == expected_cr and pd == {"U": net}
        pre_off = _check_int_bounds(pre["OffBudget_known"], label)
        post_off = _check_int_bounds(post["OffBudget_known"], label)
        assert post_off < pre_off and (sold_qty != rem_qty or post_off == 0)
        return {"F20"}

    if rule == "F21_ORIGINATE":
        amt = _ev_int(ev, "amount", label)
        dr, cr = parsed_journal
        assert dr == {"Q": amt} and cr == {ev["account"]: amt}
        src = ev["source"]
        take = min(pre_p[src], amt)
        expected_pd = {src: -take}
        if amt > take:
            expected_pd["@UNFUNDED_DEFICIT"] = -(amt - take)
        assert pd == expected_pd
        return {"F21"}

    if rule == "F22_COLLECT_PRINCIPAL":
        amt = _ev_int(ev, "amount", label)
        dr, cr = parsed_journal
        assert dr == {ev["account"]: amt} and cr == {"Q": amt} and sum(pd.values()) == amt
        return {"F22"}

    if rule == "F22b_COLLECT_INTEREST":
        amt = _ev_int(ev, "amount", label)
        dr, cr = parsed_journal
        assert dr == {ev["account"]: amt} and cr == {"Income:ReceivableInterest": amt} and pd == {"U": amt}
        return {"F22b"}

    if rule == "F23_PARTIAL_WRITEOFF":
        amt = _ev_int(ev, "amount", label)
        dr, cr = parsed_journal
        assert dr == {"Expense:BadDebt": amt} and cr == {"Q": amt} and pd == {}
        return {"F23"}

    if rule == "F23b_BAD_DEBT_RECOVERY":
        amt = _ev_int(ev, "amount", label)
        dr, cr = parsed_journal
        assert dr == {ev["account"]: amt} and cr == {"Income:BadDebtRecovery": amt} and pd == {"U": amt}
        return {"F23b"}

    if rule == "F24_CASH_REFUND_NO_AUTO_HEAL_D":
        amt = _ev_int(ev, "amount", label)
        dr, cr = parsed_journal
        assert dr == {ev["account"]: amt} and _single_cr_expense_line(cr, label) == amt
        assert post_d == pre_d and "@UNFUNDED_DEFICIT" not in pd and sum(pd.values()) == amt
        return {"F24"}

    if rule == "F25_LIQUID_CASHBACK":
        amt = _ev_int(ev, "amount", label)
        dr, cr = parsed_journal
        assert dr == {ev["account"]: amt} and cr == {"Income:Cashback": amt} and pd == {"U": amt}
        return {"F25"}

    if rule == "F28_LOSS":
        amt = _ev_int(ev, "amount", label)
        dr, cr = parsed_journal
        assert dr == {"Expense:ReconciliationLoss": amt} and cr == {ev["account"]: amt}
        assert pd == {"@UNFUNDED_DEFICIT": -amt}
        return {"F28"}

    if rule == "F28_RECLASS":
        amt = _ev_int(ev, "amount", label)
        dr, cr = parsed_journal
        assert dr == {ev["to_account"]: amt} and cr == {"Expense:ReconciliationLoss": amt}
        assert pd == {"U": amt}
        return {"F28"}

    if rule == "F29_GAIN_QUARANTINE":
        amt = _ev_int(ev, "amount", label)
        dr, cr = parsed_journal
        assert dr == {ev["account"]: amt} and cr == {"Income:ReconciliationGain": amt}
        assert pd == {"UNCLASSIFIED_REVIEW": amt}
        return {"F29"}

    if rule == "F29_RECLASS_TO_LOAN":
        amt = _ev_int(ev, "amount", label)
        liab = ev["liability"]
        dr, cr = parsed_journal
        assert dr == {"Income:ReconciliationGain": amt} and cr == {f"{liab}_principal": amt}
        assert pd == {"UNCLASSIFIED_REVIEW": -amt, "U": amt}
        return {"F29"}

    if rule == "F29_POSITIVE_RECON_RECLASS_TRANSFER_FROM_B":
        amt = _ev_int(ev, "amount", label)
        dr, cr = parsed_journal
        assert dr == {"Income:ReconciliationGain": amt} and cr == {ev["from_account"]: amt}
        assert pd == {"UNCLASSIFIED_REVIEW": -amt}
        return {"F29"}

    if rule == "F30_ACTIVE_CYCLE_REVERSAL_REPLACEMENT":
        diff = _ev_int(ev, "recorded", label) - _ev_int(ev, "actual", label)
        dr, cr = parsed_journal
        assert dr == {"A": diff} and _single_cr_expense_line(cr, label) == diff and pd == {ev["pocket"]: diff}
        return {"F30"}

    if rule == "F31_POSITIVE_DELTA":
        delta = _ev_int(ev, "delta", label)
        dr, cr = parsed_journal
        assert dr == {ev["account"]: delta} and cr == {"Equity:PriorCycleAdjustment": delta}
        assert pd == {"U": delta} and post_d == pre_d
        return {"F31"}

    if rule == "F31_NEGATIVE_DELTA":
        amt = -_ev_int(ev, "delta", label)
        dr, cr = parsed_journal
        assert dr == {"Equity:PriorCycleAdjustment": amt} and cr == {ev["account"]: amt}
        assert pd == {ev["source"]: -amt}
        return {"F31"}

    if rule == "F35_FUND":
        amt = _ev_int(ev, "amount", label)
        assert parsed_journal is None and pd == {ev["source"]: -amt, ev["target"]: amt}
        return {"F35"}

    if rule == "F35_PAUSE":
        assert parsed_journal is None and pd == {} and post == pre
        return {"F35"}

    if rule in ("F36_PARTIAL", "F36_PAID"):
        paid = _ev_int(ev, "paid", label)
        dr, cr = parsed_journal
        assert dr == {"Expense:Rent": paid} and cr == {"A": paid} and pd == {"Bills": -paid}
        return {"F36"}

    if rule == "F37_PLANNED_FORECAST_ZERO_EFFECT":
        assert parsed_journal is None and pd == {} and post == pre
        return {"F37"}

    if rule == "F38_CYCLE_CLOSE_NO_AUTO_SWEEP":
        assert parsed_journal is None and pd == {} and post == pre
        return {"F38"}

    if rule == "F39_IDEMPOTENT_RETRY_STORED_ACK":
        assert parsed_journal is None and pd == {} and post == pre
        return {"F39"}

    raise AssertionError(f"{label}: unregistered posting rule {rule!r}")


def _verify_posting_step(pre: dict, step: dict, label: str) -> tuple[dict, set[str]]:
    _assert_state_invariants(pre, f"{label}.pre")
    post = step["post"]
    _assert_state_invariants(post, f"{label}.post")
    rule = step.get("rule", "")
    assert rule, f"{label}: missing step rule"

    pre_l = _check_int_bounds(pre["L"], f"{label}.pre.L")
    post_l = _check_int_bounds(post["L"], f"{label}.post.L")
    dl = post_l - pre_l

    parsed_journal = _verify_journal_and_state_deltas(pre, post, step.get("journal"), rule, label)
    pd = _verify_pocket_deltas(pre, post, step, dl, label)

    # Check protected Vault/Bills before specific rule equations so silent debit is isolated cleanly
    pre_p = _parse_pockets(pre, f"{label}.pre")
    post_p = _parse_pockets(post, f"{label}.post")
    if not step["event"].get("consented", False) and not rule.startswith(("F06_", "F35_")):
        for prot in ("Vault", "Bills"):
            if prot in pre_p:
                assert post_p.get(prot, 0) >= pre_p[prot], f"{label}: silent debit of protected {prot}"

    verified_codes = _verify_rule_semantics(rule, pre, post, step["event"], parsed_journal, pd, label)
    return post, verified_codes


def _verify_b06_semantics(bvec: dict) -> set[str]:
    grp = bvec["group"]
    rule = bvec["rule"]
    label = f"b06:{bvec['id']}"
    codes: set[str] = set()

    if grp == "group_1_overdraft_sweep":
        items = bvec["cases"] if "cases" in bvec else [bvec]
        for item in items:
            post = item["post"]
            assert post["L"] == max(post["A"], 0) + max(post["B"], 0) and post["L"] >= 0
            assert post["C_od"] == max(-post["A"], 0) + max(-post["B"], 0)
            assert post["Op"] >= 0 and post["Vault"] >= 0 and post["R_od"] >= 0 and post["U"] >= 0
            assert post["D"] <= 0 and post["C_od"] >= 0
            assert post["Op"] + post["Vault"] + post["R_od"] + post["U"] + post["D"] == post["L"]
            if "journal" in item:
                j = item["journal"]
                assert sum(j["dr"].values()) == sum(j["cr"].values())
        if "F16_" in rule:
            codes.add("F16")
        elif "F16b" in rule:
            codes.add("F16b")
        elif "F16c" in rule:
            codes.add("F16c")
    elif grp == "group_2_card_waterfall":
        j = bvec["journal"]
        assert sum(j["dr"].values()) == sum(j["cr"].values())
        post = bvec["post"]
        assert post["C_prin"] >= 0 and post["C_accr"] >= 0 and post["IC"] >= 0
        assert post["releasable_R_c"] == max(post["R_c"] - post["C_prin"], 0)
        for code in ("F25b", "F26b", "F26", "F27"):
            if rule.startswith(f"{code}_"):
                codes.add(code)
    elif grp == "group_3_cycle_uniqueness":
        post = bvec["post"]
        assert post.get("second_cycle_http_status", 201) in (201, 409)
        codes.add("F38")
    elif grp == "group_4_recovery_xp":
        if "cases" in bvec:
            for c in bvec["cases"]:
                post = c["post"]
                assert post["net_debt_reduction"] == 0 and post["recovery_xp_granted"] == 0
        else:
            post = bvec["post"]
            if "net_unrefunded_trigger_deficit_minor" in post and post["net_unrefunded_trigger_deficit_minor"] == 0:
                assert post["recovery_xp_granted"] == 0
            if "episode_2_xp" in post:
                assert post["episode_2_xp"] == 0
            if "cyc_2_compensating_reward_event_xp" in post:
                assert post["cyc_1_closed_snapshot_immutable"] is True and post["cyc_2_compensating_reward_event_xp"] < 0
    elif grp == "group_5_restricted_and_offbudget_nw":
        items = bvec["cases"] if "cases" in bvec else (bvec["steps"] if "steps" in bvec else [bvec])
        for item in items:
            if "journal" in item:
                j = item["journal"]
                assert sum(j["dr"].values()) == sum(j["cr"].values())
            post = item["post"]
            expected_nw = (
                post["L"] + post["Rest"] + post["OffBudget"] + post["Recv"] + post["IC"] - post["Liab"]
            )
            assert post["NW"] == expected_nw, f"{label}: B06 NW mismatch"
            assert post["nw_incomplete"] == (post["unknown_count"] > 0)
        for code in ("F32b", "F32c", "F32"):
            if rule.startswith(f"{code}_"):
                codes.add(code)
    return codes


def _verify_negative_case(vec: dict, label: str) -> set[str]:
    kind = vec["negative_kind"]
    verified: set[str] = set()
    if kind in ("REJECT_NO_MUTATION", "OBSERVED_202_NO_LEDGER"):
        pre = vec["pre"]
        _assert_state_invariants(pre, f"{label}.pre")
        assert vec["post"] == pre, f"{label}: rejected/202 operation mutated canonical state"
        assert vec["expected_status"] in (202, 400, 403, 409, 422)
        assert vec.get("expected_error"), f"{label}: missing expected_error"
        if vec["id"] == "V-F17-01":
            assert vec["expected_status"] == 202 and vec["expected_error"] == "NEEDS_RECONCILIATION"
            verified.add("F17")
    elif kind == "SAFE_INT_PRECISION_BOUNDARY":
        a = _parse_canonical_decimal_str(vec["input"]["a_str"], f"{label}.a_str")
        b = _parse_canonical_decimal_str(vec["input"]["b_str"], f"{label}.b_str")
        assert abs(a) > JS_MAX_SAFE_INT
        expected_sum = _parse_canonical_decimal_str(vec["expected_sum_str"], f"{label}.expected_sum_str")
        trap_val = _parse_canonical_decimal_str(vec["ieee754_trap_str"], f"{label}.ieee754_trap_str")
        assert a + b == expected_sum and expected_sum != trap_val
        assert vec["expected_status"] == 201
    elif kind == "I64_BOUNDARY_VALID":
        val = _parse_canonical_decimal_str(vec["input"]["value_str"], f"{label}.value_str")
        assert val in (I64_MAX, I64_MIN)
        assert vec["expected_status"] == 201
    elif kind == "I64_OVERFLOW_GUARD":
        inp = vec["input"]
        if "value_str" in inp:
            val = _parse_canonical_decimal_str(inp["value_str"], f"{label}.value_str", check_i64=False)
            assert val < I64_MIN or val > I64_MAX, f"{label}: value_str must exceed i64 bounds"
        else:
            a = _parse_canonical_decimal_str(inp["a_str"], f"{label}.a_str")
            b = _parse_canonical_decimal_str(inp["b_str"], f"{label}.b_str")
            total = a + b
            assert total < I64_MIN or total > I64_MAX, f"{label}: sum {total} did not overflow i64"
        assert vec["expected_status"] == 422 and vec["expected_error"] == "INTEGER_OVERFLOW"
    elif kind == "INVALID_TYPE_GUARD":
        raw_val = vec["input"]["amount"]
        assert type(raw_val) is not int and type(raw_val) is not str, (
            f"{label}: invalid type fixture must not be int/str"
        )
        assert vec["expected_status"] == 400 and vec["expected_error"] == "INVALID_MINOR_UNITS"
    elif kind == "MALFORMED_STRING_GUARD":
        raw_s = vec["input"]["amount_str"]
        assert type(raw_s) is str and not CANONICAL_DECIMAL_RE.fullmatch(raw_s), (
            f"{label}: malformed string fixture {raw_s!r} unexpectedly matched canonical decimal grammar"
        )
        assert vec["expected_status"] == 400 and vec["expected_error"] == "INVALID_MINOR_UNITS"
    elif kind == "TIMEZONE_CALENDAR_DAYS":
        tz = ZoneInfo(vec["input"]["timezone"])
        as_of_dt = datetime.fromisoformat(vec["input"]["as_of_iso"]).astimezone(tz)
        as_of_date = as_of_dt.date()
        end_date = date.fromisoformat(vec["input"]["target_end_date"])
        if vec["input"]["cycle_type"] == "FIXED_HORIZON":
            wp0_days = max((end_date - as_of_date).days + 1, 1)
            frozen_oracle_days = max((end_date - as_of_date).days, 1)
            assert vec["expected"]["wp0_remaining_days"] == wp0_days, f"{label}: wp0 days mismatch"
            assert vec["expected"]["frozen_python_oracle_days"] == frozen_oracle_days
        elif vec["input"]["cycle_type"] == "ANCHOR_PAYDAY":
            if as_of_date == end_date:
                derived = "DUE_TODAY"
                persisted = "ACTIVE"
            elif as_of_date > end_date:
                derived = "OVERTIME"
                persisted = "OVERTIME"
            else:
                derived = "ACTIVE"
                persisted = "ACTIVE"
            assert vec["expected"]["persisted_status"] == persisted
            assert vec["expected"]["derived_ui_status"] == derived
        else:
            raise AssertionError(f"{label}: unknown cycle_type")
    else:
        raise AssertionError(f"{label}: unknown negative_kind {kind}")
    return verified


def validate_corpus(corpus: dict, b06_source: dict) -> dict[str, int]:
    assert corpus["schema_version"] == "1.0.0"
    assert corpus["promotion_target"] == "spec/golden/financial_posting_corpus.v1.json"
    assert corpus["currency"] == "IDR"

    b06_imported = corpus["b06_reviewed_vectors"]
    assert b06_imported == b06_source["vectors"], "B06 imported vectors drifted from docs/wp0/w0_01_b06_vectors.v1.json"

    posting_vectors = corpus["posting_vectors"]
    negative_vectors = corpus["negative_and_boundary_vectors"]

    all_ids = [v["id"] for v in b06_imported] + [v["id"] for v in posting_vectors] + [v["id"] for v in negative_vectors]
    assert len(all_ids) == len(set(all_ids)), "Duplicate vector IDs detected"
    assert corpus["counts"] == {
        "b06_reviewed_vectors": len(b06_imported),
        "posting_vectors": len(posting_vectors),
        "negative_and_boundary_vectors": len(negative_vectors),
        "total_vectors": len(all_ids),
    }, "corpus.counts header mismatch"

    declared_codes: set[str] = set()
    semantically_verified_codes: set[str] = set()

    for bvec in b06_imported:
        for code in bvec.get("matrix_refs", []):
            declared_codes.add(code)
        b_codes = _verify_b06_semantics(bvec)
        declared_codes |= b_codes
        semantically_verified_codes |= b_codes

    for vec in posting_vectors:
        vid = vec["id"]
        declared_codes.update(vec["matrix_refs"])
        if "steps" in vec:
            cur = vec["pre"]
            for idx, step in enumerate(vec["steps"]):
                cur, vcodes = _verify_posting_step(cur, step, f"{vid}/step{idx+1}")
                semantically_verified_codes |= vcodes
        else:
            _, vcodes = _verify_posting_step(vec["pre"], vec, vid)
            semantically_verified_codes |= vcodes

    for nvec in negative_vectors:
        declared_codes.update(nvec.get("matrix_refs", []))
        semantically_verified_codes |= _verify_negative_case(nvec, nvec["id"])

    missing_declared = REQUIRED_MATRIX_CODES - declared_codes
    assert not missing_declared, f"Missing declared matrix coverage: {sorted(missing_declared)}"
    missing_semantic = REQUIRED_MATRIX_CODES - semantically_verified_codes
    assert not missing_semantic, f"Missing executable semantic coverage: {sorted(missing_semantic)}"

    return {
        "b06_vectors": len(b06_imported),
        "posting_vectors": len(posting_vectors),
        "negative_vectors": len(negative_vectors),
        "total_vectors": len(all_ids),
        "declared_codes": len(declared_codes),
        "semantically_verified_codes": len(semantically_verified_codes),
    }


def _expect_failure(fn, expected_substr: str, label: str) -> None:
    try:
        fn()
    except AssertionError as exc:
        assert expected_substr in str(exc), (
            f"{label}: failed for unexpected reason {str(exc)!r} (expected substring {expected_substr!r})"
        )
        return
    raise AssertionError(f"{label}: corrupted mutation unexpectedly passed")


def _run_adversarial_self_checks(corpus: dict, b06_source: dict) -> None:
    # 1. Unbalanced journal
    bad1 = copy.deepcopy(corpus)
    bad1["posting_vectors"][0]["journal"]["dr"]["A"] += 1
    _expect_failure(lambda: validate_corpus(bad1, b06_source), "unbalanced", "neg1_unbalanced")

    # 2. Balanced wrong amount leaving post state unchanged (Dr Expense +1000, Cr A +1000 on V-F03-01)
    bad2 = copy.deepcopy(corpus)
    for v in bad2["posting_vectors"]:
        if v["id"] == "V-F03-01":
            v["journal"]["dr"]["Expense:Food"] += 1000
            v["journal"]["cr"]["A"] += 1000
            break
    _expect_failure(lambda: validate_corpus(bad2, b06_source), "ELIGIBLE_CASH delta mismatch", "neg2_balanced_wrong_bs")

    # 3. Balanced phantom nominal offset leaving ALL balance-sheet deltas untouched (Dr Expense +1000, Cr Income +1000)
    bad3 = copy.deepcopy(corpus)
    for v in bad3["posting_vectors"]:
        if v["id"] == "V-F03-01":
            v["journal"]["dr"]["Expense:Food"] += 1000
            v["journal"]["cr"]["Income:Salary"] = 1000
            break
    _expect_failure(lambda: validate_corpus(bad3, b06_source), "F03_EXPENSE_CASH", "neg3_balanced_phantom_nominal")

    # 4. Balanced wrong account on V-F03-01 (Cr B instead of Cr A)
    bad4 = copy.deepcopy(corpus)
    for v in bad4["posting_vectors"]:
        if v["id"] == "V-F03-01":
            v["journal"]["cr"] = {"B": 50000}
            break
    _expect_failure(lambda: validate_corpus(bad4, b06_source), "F03_EXPENSE_CASH", "neg4_wrong_account")

    # 5. Omitted pocket change (mutate post.pockets keeping L==P+D conserved, leaving pocket_deltas incomplete)
    bad5 = copy.deepcopy(corpus)
    for v in bad5["posting_vectors"]:
        if v["id"] == "V-F06-01":
            v["steps"][0]["post"]["pockets"]["Op"] -= 50000
            v["steps"][0]["post"]["pockets"]["Vault"] += 50000
            break
    _expect_failure(lambda: validate_corpus(bad5, b06_source), "full pocket_deltas mismatch", "neg5_omitted_pocket_change")

    # 6. Wrong card on multi-card isolation V-F11-01 (Dr C_B_principal instead of Dr C_A_principal)
    bad6 = copy.deepcopy(corpus)
    for v in bad6["posting_vectors"]:
        if v["id"] == "V-F11-01":
            v["journal"]["dr"] = {"C_B_principal": 1000000}
            break
    _expect_failure(lambda: validate_corpus(bad6, b06_source), "cards[C_A] delta", "neg6_wrong_card")

    # 6b. Wrong card reserve on V-F11-01 (debit R_B instead of R_A while keeping conservation & pocket_deltas consistent)
    bad6b = copy.deepcopy(corpus)
    for v in bad6b["posting_vectors"]:
        if v["id"] == "V-F11-01":
            v["post"]["pockets"]["R_A"] = 800000
            v["post"]["pockets"]["R_B"] = 0
            v["post"]["D"] = -500000
            v["pocket_deltas"] = {"R_B": -500000, "@UNFUNDED_DEFICIT": -500000}
            break
    _expect_failure(lambda: validate_corpus(bad6b, b06_source), "wrong card reserve pocket_deltas", "neg6b_wrong_card_reserve")

    # 7. Isolated silent Vault debit (conservation AND pocket_deltas both match so ONLY protected-pocket check catches it)
    bad7 = copy.deepcopy(corpus)
    for v in bad7["posting_vectors"]:
        if v["id"] == "V-F04-01":
            v["post"]["pockets"]["Vault"] -= 1000
            v["post"]["D"] += 1000
            v["pocket_deltas"]["Vault"] = -1000
            v["pocket_deltas"]["@UNFUNDED_DEFICIT"] = -149000
            break
    _expect_failure(lambda: validate_corpus(bad7, b06_source), "silent debit of protected Vault", "neg7_isolated_vault")

    # 8. B06 tampering
    bad8 = copy.deepcopy(corpus)
    bad8["b06_reviewed_vectors"][0]["post"]["L"] += 1
    _expect_failure(lambda: validate_corpus(bad8, b06_source), "B06 imported vectors drifted", "neg8_b06_drift")

    # 9. Unsafe bare JSON integer outside JS safe range (9007199254740993)
    _expect_failure(
        lambda: load_corpus_lossless('{"amount": 9007199254740993}'),
        "unsafe_json_integer_outside_js_safe_range",
        "neg9_unsafe_json_int",
    )


def main() -> int:
    b06_source = json.loads(B06_VECTORS_JSON.read_text())
    corpus = load_corpus_lossless(CORPUS_JSON.read_text())
    stats = validate_corpus(corpus, b06_source)
    _run_adversarial_self_checks(corpus, b06_source)
    print(
        "W1_04_CORPUS_CANDIDATE_PASS: "
        f"{stats['total_vectors']} vectors ({stats['b06_vectors']} B06 + "
        f"{stats['posting_vectors']} posting + {stats['negative_vectors']} negative/precision/boundary), "
        f"{stats['declared_codes']}/{len(REQUIRED_MATRIX_CODES)} declared matrix codes, "
        f"{stats['semantically_verified_codes']}/{len(REQUIRED_MATRIX_CODES)} semantically verified executable rules, "
        "10/10 isolated adversarial mutation self-checks rejected with exact failure reasons. "
        "[SPEC_CANDIDATE_SELF_CHECK_NOT_RUNTIME_TESTS; post-B06 promotion target: spec/golden/financial_posting_corpus.v1.json]"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
