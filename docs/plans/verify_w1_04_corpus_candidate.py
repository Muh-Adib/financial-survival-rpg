#!/usr/bin/env python3
"""Spec-only validator for W1-04 Shared Golden Corpus candidate.

Verifies:
1. Exact 1:1 parity of all 33 B06 vectors against docs/wp0/w0_01_b06_vectors.v1.json.
2. Full 55-ID canonical matrix coverage (F01..F40 + 15 required sub-cases).
3. Double-entry journal balance (Dr == Cr), allocation conservation (sum(dP) == dL),
   non-negative pocket invariant, non-positive deficit invariant, L >= 0,
   NW_known conservation, Model A partial lot rounding, F34 cash-first ordering,
   negative rejection immutability (post == pre), i64::MAX string-encoded overflow check,
   and IANA DST / Asia/Jakarta calendar-day + engine.py:148 delta semantics.
4. Adversarial negative self-tests confirming the validator catches broken fixtures.

IMPORTANT: Spec-only self-check; NOT runtime verification of Rust/Flutter/TS code.
"""

from __future__ import annotations

import copy
import json
import sys
from datetime import date, datetime
from pathlib import Path
from zoneinfo import ZoneInfo

REPO_ROOT = Path(__file__).resolve().parents[2]
B06_VECTORS_JSON = REPO_ROOT / "docs/wp0/w0_01_b06_vectors.v1.json"
CORPUS_JSON = REPO_ROOT / "docs/plans/w1_04_golden_corpus_candidate.v1.json"

I64_MAX = 2**63 - 1
I64_MIN = -(2**63)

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


def _check_int_bounds(val: object, label: str) -> int:
    assert type(val) is int, f"{label}: must be exact int, got {type(val).__name__}"
    assert I64_MIN <= val <= I64_MAX, f"{label}: out of i64 range ({val})"
    return val


def _compute_nw(state: dict) -> int:
    liab = state.get("C_total", state.get("Liabilities", 0))
    return (
        state["L"]
        + state.get("Restricted", 0)
        + state.get("OffBudget_known", 0)
        + state.get("Receivables", 0)
        + state.get("IssuerCredit", 0)
        - liab
    )


def _assert_state_invariants(state: dict, label: str) -> None:
    l_val = _check_int_bounds(state["L"], f"{label}.L")
    assert l_val >= 0, f"{label}: physical liquidity L={l_val} < 0"
    pockets = state["pockets"]
    for pname, pval in pockets.items():
        v = _check_int_bounds(pval, f"{label}.pockets[{pname}]")
        assert v >= 0, f"{label}: pocket {pname}={v} < 0"
    d_val = _check_int_bounds(state["D"], f"{label}.D")
    assert d_val <= 0, f"{label}: deficit D={d_val} > 0"
    p_sum = sum(pockets.values())
    assert p_sum + d_val == l_val, f"{label}: L={l_val} != P({p_sum}) + D({d_val})"
    if "eligible_accounts" in state:
        elig_sum = sum(_check_int_bounds(v, f"{label}.elig[{k}]") for k, v in state["eligible_accounts"].items())
        assert elig_sum == l_val, f"{label}: sum(eligible_accounts)={elig_sum} != L={l_val}"
    if "nw_known" in state:
        computed_nw = _compute_nw(state)
        assert state["nw_known"] == computed_nw, f"{label}: nw_known={state['nw_known']} != computed={computed_nw}"
    if "unknown_positions" in state and "nw_incomplete" in state:
        assert state["nw_incomplete"] == (state["unknown_positions"] > 0), (
            f"{label}: nw_incomplete={state['nw_incomplete']} vs unknown_positions={state['unknown_positions']}"
        )


def _verify_journal(journal: dict | None, expected_dl: int, label: str) -> None:
    if journal is None:
        assert expected_dl == 0, f"{label}: none journal requires dL=0, got {expected_dl}"
        return
    dr = journal["dr"]
    cr = journal["cr"]
    assert dr and cr, f"{label}: non-empty dr and cr required"
    dr_sum = sum(_check_int_bounds(v, f"{label}.dr[{k}]") for k, v in dr.items())
    cr_sum = sum(_check_int_bounds(v, f"{label}.cr[{k}]") for k, v in cr.items())
    assert all(v > 0 for v in dr.values()) and all(v > 0 for v in cr.values()), f"{label}: journal lines must be > 0"
    assert dr_sum == cr_sum and dr_sum > 0, f"{label}: unbalanced Dr={dr_sum} Cr={cr_sum}"


def _verify_posting_step(pre: dict, step: dict, label: str) -> dict:
    _assert_state_invariants(pre, f"{label}.pre")
    post = step["post"]
    _assert_state_invariants(post, f"{label}.post")
    dl = post["L"] - pre["L"]
    _verify_journal(step.get("journal"), dl, label)

    # Pocket conservation: sum(post.pockets) + post.D - (sum(pre.pockets) + pre.D) == dL
    pre_alloc = sum(pre["pockets"].values()) + pre["D"]
    post_alloc = sum(post["pockets"].values()) + post["D"]
    assert (post_alloc - pre_alloc) == dl, f"{label}: allocation delta {post_alloc - pre_alloc} != dL={dl}"

    # Verify explicit pocket_deltas if provided
    if "pocket_deltas" in step:
        pd_sum = sum(_check_int_bounds(v, f"{label}.pd[{k}]") for k, v in step["pocket_deltas"].items())
        assert pd_sum == dl, f"{label}: sum(pocket_deltas)={pd_sum} != dL={dl}"
        for k, delta in step["pocket_deltas"].items():
            if k == "@UNFUNDED_DEFICIT":
                assert post["D"] - pre["D"] == delta, f"{label}: deficit delta mismatch"
            else:
                assert post["pockets"].get(k, 0) - pre["pockets"].get(k, 0) == delta, (
                    f"{label}: pocket {k} delta mismatch"
                )

    # Rule-specific invariants
    rule = step.get("rule", "")
    if rule == "F20_PARTIAL_LOT":
        rem_cost = step["event"]["remaining_cost"]
        sold_qty = step["event"]["sold_qty_num"]
        rem_qty = step["event"]["remaining_qty_num"]
        expected_cost_rel = (rem_cost * sold_qty) // rem_qty
        assert step["event"]["expected_cost_released"] == expected_cost_rel, (
            f"{label}: partial lot floor cost {step['event']['expected_cost_released']} != {expected_cost_rel}"
        )
        assert step["journal"]["cr"]["H"] == expected_cost_rel, f"{label}: Cr H != partial lot cost"
    elif rule == "F34_SPLIT_CASH_FIRST":
        ev = step["event"]
        op_pre = pre["pockets"]["Op"]
        cash_leg = ev["cash_amount"]
        cc_leg = ev["cc_amount"]
        assert op_pre >= cash_leg, f"{label}: test assumes cash leg <= Op"
        op_after_cash = op_pre - cash_leg
        cc_res_add = min(op_after_cash, cc_leg)
        assert post["pockets"]["Op"] == op_after_cash - cc_res_add, f"{label}: F34 Op post mismatch"
        assert post["pockets"]["R_c"] == pre["pockets"]["R_c"] + cc_res_add, f"{label}: F34 R_c post mismatch"
        assert post["D"] == pre["D"], f"{label}: F34 must not create D when cash leg funded"
    elif rule in ("F09_CC_PURCHASE", "F33b_FOREIGN_CC_METADATA_ONLY", "F27c_ISSUER_CREDIT_OFFSET"):
        op_drop = pre["pockets"]["Op"] - post["pockets"]["Op"]
        rc_gain = post["pockets"]["R_c"] - pre["pockets"]["R_c"]
        assert op_drop >= 0 and op_drop == rc_gain, f"{label}: R_c gain {rc_gain} != Op deduction {op_drop}"
    elif rule in ("F03_EXPENSE_CASH", "F04_OVERSPEND_CASH", "F05_TRANSFER_FEE_SRC", "F05b_TRANSFER_FEE_DST", "F08_BANK_FEE"):
        # Protected Vault/Bills must never be silently debited
        for prot in ("Vault", "Bills"):
            if prot in pre["pockets"] and not step["event"].get("consented", False):
                assert post["pockets"].get(prot, 0) == pre["pockets"].get(prot, 0), (
                    f"{label}: silent debit of protected {prot}"
                )
    return post


def _verify_negative_case(vec: dict, label: str) -> None:
    kind = vec["negative_kind"]
    if kind in ("REJECT_NO_MUTATION", "OBSERVED_202_NO_LEDGER"):
        pre = vec["pre"]
        _assert_state_invariants(pre, f"{label}.pre")
        assert vec["post"] == pre, f"{label}: rejected/202 operation mutated canonical state"
        assert vec["expected_status"] in (202, 400, 403, 409, 422)
        assert vec.get("expected_error"), f"{label}: missing expected_error"
    elif kind == "I64_OVERFLOW_GUARD":
        a = int(vec["input"]["a_str"])
        b = int(vec["input"]["b_str"])
        assert a == I64_MAX and b > 0
        total_i128 = a + b
        assert total_i128 > I64_MAX
        assert vec["expected_status"] == 422 and vec["expected_error"] == "INTEGER_OVERFLOW"
    elif kind == "INVALID_TYPE_GUARD":
        raw_val = vec["input"]["amount"]
        assert type(raw_val) is not int, f"{label}: invalid type fixture must not be int"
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


def validate_corpus(corpus: dict, b06_source: dict) -> dict[str, int]:
    assert corpus["schema_version"] == "1.0.0"
    assert corpus["promotion_target"] == "spec/golden/financial_posting_corpus.v1.json"
    assert corpus["currency"] == "IDR"

    # 1. Exact B06 parity check
    b06_imported = corpus["b06_reviewed_vectors"]
    assert b06_imported == b06_source["vectors"], "B06 imported vectors drifted from docs/wp0/w0_01_b06_vectors.v1.json"

    # 2. Validate non-B06 canonical posting & lifecycle vectors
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

    covered_codes: set[str] = set()
    for bvec in b06_imported:
        for code in bvec.get("matrix_refs", []):
            covered_codes.add(code)
        # B06 vectors also imply coverage of F16, F16b, F16c, F25b, F26, F26b, F27, F32, F32b, F32c, F38
        rule = bvec.get("rule", "")
        if "F16b" in rule:
            covered_codes.add("F16b")
        if "F16c" in rule:
            covered_codes.add("F16c")
        if "F16_" in rule:
            covered_codes.add("F16")
        if "F26_" in rule:
            covered_codes.add("F26")
        if "F27_" in rule:
            covered_codes.add("F27")
        if "F26b" in rule:
            covered_codes.add("F26b")
        if "F25b" in rule:
            covered_codes.add("F25b")
        if "F32b" in rule:
            covered_codes.add("F32b")
        if "F32_" in rule:
            covered_codes.add("F32")
        if "F32c" in rule:
            covered_codes.add("F32c")
        if bvec["group"] == "group_3_cycle_uniqueness":
            covered_codes.add("F38")

    for vec in posting_vectors:
        vid = vec["id"]
        for code in vec["matrix_refs"]:
            covered_codes.add(code)
        if "steps" in vec:
            cur = vec["pre"]
            for idx, step in enumerate(vec["steps"]):
                cur = _verify_posting_step(cur, step, f"{vid}/step{idx+1}")
        else:
            _verify_posting_step(vec["pre"], vec, vid)

    for nvec in negative_vectors:
        for code in nvec.get("matrix_refs", []):
            covered_codes.add(code)
        _verify_negative_case(nvec, nvec["id"])

    missing_codes = REQUIRED_MATRIX_CODES - covered_codes
    assert not missing_codes, f"Missing canonical matrix coverage: {sorted(missing_codes)}"

    return {
        "b06_vectors": len(b06_imported),
        "posting_vectors": len(posting_vectors),
        "negative_vectors": len(negative_vectors),
        "total_vectors": len(all_ids),
        "matrix_codes_covered": len(covered_codes),
    }


def _run_adversarial_self_checks(corpus: dict, b06_source: dict) -> None:
    # Neg check 1: Detect unbalanced journal
    bad1 = copy.deepcopy(corpus)
    bad1["posting_vectors"][0]["journal"]["dr"]["A"] += 1
    try:
        validate_corpus(bad1, b06_source)
    except AssertionError:
        pass
    else:
        raise AssertionError("Adversarial neg1 failed: unbalanced journal was not rejected")

    # Neg check 2: Detect silent Vault debit
    bad2 = copy.deepcopy(corpus)
    for v in bad2["posting_vectors"]:
        if v.get("rule") == "F04_OVERSPEND_CASH":
            v["post"]["pockets"]["Vault"] -= 1000
            v["post"]["D"] += 1000
            break
    try:
        validate_corpus(bad2, b06_source)
    except AssertionError:
        pass
    else:
        raise AssertionError("Adversarial neg2 failed: silent Vault debit was not rejected")

    # Neg check 3: Detect B06 tampering
    bad3 = copy.deepcopy(corpus)
    bad3["b06_reviewed_vectors"][0]["post"]["L"] += 1
    try:
        validate_corpus(bad3, b06_source)
    except AssertionError:
        pass
    else:
        raise AssertionError("Adversarial neg3 failed: B06 drift was not rejected")


def main() -> int:
    b06_source = json.loads(B06_VECTORS_JSON.read_text())
    corpus = json.loads(CORPUS_JSON.read_text())
    stats = validate_corpus(corpus, b06_source)
    _run_adversarial_self_checks(corpus, b06_source)
    print(
        "W1_04_CORPUS_CANDIDATE_PASS: "
        f"{stats['total_vectors']} vectors ({stats['b06_vectors']} B06 + "
        f"{stats['posting_vectors']} posting + {stats['negative_vectors']} negative/boundary), "
        f"{stats['matrix_codes_covered']}/{len(REQUIRED_MATRIX_CODES)} canonical F01-F40 matrix codes covered, "
        "3/3 adversarial self-checks rejected corrupted invariants. "
        "[SPEC_CANDIDATE_SELF_CHECK_NOT_RUNTIME_TESTS; post-B06 promotion target: spec/golden/financial_posting_corpus.v1.json]"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
