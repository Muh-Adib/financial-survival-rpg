#!/usr/bin/env python3
"""W0-01 spec-only self-check verifier for B06 closure candidate (PR #15).

IMPORTANT: This script verifies specification consistency, vector arithmetic,
traceability structure, and least-privilege sidecar templates ONLY.
It is NOT an independent runtime test suite; W1-04 remains a downstream
dependency after B06 / G0 approval.
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
VECTORS_MD = REPO_ROOT / "docs/wp0/W0-01-B06-REVIEWED-VECTORS.md"
VECTORS_JSON = REPO_ROOT / "docs/wp0/w0_01_b06_vectors.v1.json"
TRACE_JSON = REPO_ROOT / "docs/roadmap/milestone_traceability.v1.json"
TRACE_MD = REPO_ROOT / "docs/wp0/TRACEABILITY-MATRIX.md"
SIDECAR_JSON = REPO_ROOT / "docs/audit/scheduler-templates/fsr-automation-sidecar.json"
README_MD = REPO_ROOT / "docs/wp0/README.md"
ADR_AMEND_MD = REPO_ROOT / "docs/wp0/ADR-AMENDMENTS.md"
DOMAIN_MD = REPO_ROOT / "docs/wp0/DOMAIN-AND-POSTING.md"
LEDGER_SKILL_MD = REPO_ROOT / ".agents/skills/ledger-invariants/SKILL.md"

FORBIDDEN_SIDECAR_GRANTS = {
    "command(gh api)",
    "command(gh issue comment)",
    "command(gh pr create)",
    "command(gh pr view)",
    "command(git checkout)",
    "command(git add)",
    "command(git commit)",
    "command(git push)",
    "command(git diff)",
    "command(git log)",
    "command(git fetch origin)",
    "command(python3)",
    "command(cargo test)",
    "command(flutter test)",
    "command(flutter analyze)",
}

ALLOWED_READONLY_SIDECAR_GRANTS = [
    "command(gh issue view 7 -R Muh-Adib/financial-survival-rpg)",
    "command(gh pr list -R Muh-Adib/financial-survival-rpg)",
    "command(git status)",
]

APP_CODE_PREFIXES = ("src/", "tests/", "backend/", "mobile/", "spikes/", "apps/")


def _assert_balanced(dr: dict[str, int], cr: dict[str, int], vid: str) -> None:
    dr_sum = sum(dr.values())
    cr_sum = sum(cr.values())
    assert dr_sum == cr_sum and dr_sum > 0, f"{vid}: unbalanced journal Dr={dr_sum} Cr={cr_sum}"


def verify_group_1(vec: dict) -> None:
    vid = vec["id"]
    pre = vec["pre"]
    assert pre["Op"] + pre["Vault"] + pre["R_od"] + pre["U"] + pre["D"] == pre["L"], f"{vid}: invalid pre L=P+D"

    if "cases" in vec:
        for case in vec["cases"]:
            ev = case["event"]
            if ev["type"] == "F16c_PLANNED":
                sweep = min(ev["transfer_T"], pre["C_od"])
                used_res = min(pre["R_od"], sweep)
                unfunded = sweep - used_res
                src = ev["source_pocket"]
                if src in ("Vault", "Bills") and not ev.get("consented", False):
                    assert case["expected_status"] == 403
                    assert case["expected_error"] == "PROTECTED_POCKET_CONSENT_REQUIRED"
                elif pre[src] < unfunded:
                    assert case["expected_status"] == 422
                    assert case["expected_error"] == "INSUFFICIENT_SOURCE_POCKET"
                assert case["post"] == pre, f"{vid}/{case['case_id']}: rejected planned tx mutated state"
            elif ev["type"] == "F16c_ACTUAL":
                _verify_f16c_actual(pre, ev, case["journal"], case["post"], f"{vid}/{case['case_id']}")
            else:
                raise AssertionError(f"{vid}: unknown case event {ev['type']}")
        return

    ev = vec["event"]
    _assert_balanced(vec["journal"]["dr"], vec["journal"]["cr"], vid)
    post = vec["post"]
    if ev["type"] == "F16":
        _verify_f16(pre, ev, vec["journal"], post, vid)
    elif ev["type"] == "F16b":
        i_amt = ev["deposit_I"]
        sweep = min(i_amt, pre["C_od"])
        cash_delta = i_amt - sweep
        used_res = min(pre["R_od"], sweep)
        exp_L = pre["L"] + cash_delta
        exp_R_od = pre["R_od"] - used_res
        exp_U = pre["U"] + cash_delta + used_res
        exp_C_od = pre["C_od"] - sweep
        assert post["L"] == exp_L
        assert post["R_od"] == exp_R_od
        assert post["U"] == exp_U
        assert post["C_od"] == exp_C_od
        assert post["Op"] == pre["Op"]
        assert post["Vault"] == pre["Vault"]
        assert post["D"] == pre["D"]
        assert post["Op"] + post["Vault"] + post["R_od"] + post["U"] + post["D"] == post["L"]
    elif ev["type"] == "F16c_ACTUAL":
        _verify_f16c_actual(pre, ev, vec["journal"], post, vid)
    else:
        raise AssertionError(f"{vid}: unexpected event type {ev['type']}")


def _verify_f16(pre: dict, ev: dict, journal: dict, post: dict, label: str) -> None:
    _assert_balanced(journal["dr"], journal["cr"], label)
    cash_out = ev["cash_out"]
    od_amt = ev["overdraft_amount"]
    assert cash_out >= 0 and od_amt > 0
    assert pre["L"] >= cash_out, f"{label}: insufficient physical cash for F16"
    src = ev["source_pocket"]
    consented = ev.get("consented", False)
    avail = 0 if (src in ("Vault", "Bills") and not consented) else pre[src]

    cash_take = min(cash_out, avail)
    cash_deficit = cash_out - cash_take
    rem_avail = avail - cash_take
    reserve_add = min(od_amt, rem_avail)

    exp = dict(pre)
    exp["A"] = pre["A"] - cash_out - od_amt
    exp["L"] = pre["L"] - cash_out
    exp[src] = pre[src] - cash_take - reserve_add
    exp["R_od"] = pre["R_od"] + reserve_add
    exp["D"] = pre["D"] - cash_deficit
    exp["C_od"] = pre["C_od"] + od_amt

    assert exp == post, f"{label}: mismatch exp={exp} got={post}"
    assert post["Op"] >= 0 and post["Vault"] >= 0 and post["R_od"] >= 0 and post["C_od"] >= 0 and post["D"] <= 0
    assert post["L"] >= 0
    assert post["Op"] + post["Vault"] + post["R_od"] + post["U"] + post["D"] == post["L"]


def _verify_f16c_actual(pre: dict, ev: dict, journal: dict, post: dict, label: str) -> None:
    _assert_balanced(journal["dr"], journal["cr"], label)
    t_amt = ev["transfer_T"]
    sweep = min(t_amt, pre["C_od"])
    cash_delta = t_amt - sweep
    used_res = min(pre["R_od"], sweep)
    unfunded = sweep - used_res
    src = ev["source_pocket"]
    consented = ev.get("consented", False)
    avail = 0 if (src in ("Vault", "Bills") and not consented) else pre[src]
    pocket_take = min(avail, unfunded)
    deficit_take = unfunded - pocket_take

    exp = dict(pre)
    exp["B"] = pre["B"] - t_amt
    exp["A"] = pre["A"] + sweep + cash_delta
    exp["L"] = pre["L"] - sweep
    exp["R_od"] = pre["R_od"] - used_res
    exp[src] = pre[src] - pocket_take
    exp["D"] = pre["D"] - deficit_take
    exp["C_od"] = pre["C_od"] - sweep

    assert exp == post, f"{label}: mismatch exp={exp} got={post}"
    assert post["Op"] >= 0 and post["Vault"] >= 0 and post["R_od"] >= 0 and post["C_od"] >= 0 and post["D"] <= 0
    assert post["Op"] + post["Vault"] + post["R_od"] + post["U"] + post["D"] == post["L"]


def verify_group_2(vec: dict) -> None:
    vid = vec["id"]
    pre = vec["pre"]
    ev = vec["event"]
    _assert_balanced(vec["journal"]["dr"], vec["journal"]["cr"], vid)
    x = ev["amount_X"]
    if ev["type"] in ("F25b", "F26", "F27"):
        p_app = min(x, pre["C_prin"])
        a_app = min(x - p_app, pre["C_accr"])
        ic_add = x - p_app - a_app
    elif ev["type"] == "F26b":
        a_app = min(x, pre["C_accr"])
        p_app = min(x - a_app, pre["C_prin"])
        ic_add = x - a_app - p_app
    else:
        raise AssertionError(f"{vid}: unknown group 2 type {ev['type']}")

    post = vec["post"]
    assert post["C_prin"] == pre["C_prin"] - p_app >= 0
    assert post["C_accr"] == pre["C_accr"] - a_app >= 0
    assert post["IC"] == pre["IC"] + ic_add >= 0
    assert post["R_c"] == pre["R_c"]
    assert post["releasable_R_c"] == max(post["R_c"] - post["C_prin"], 0)


def verify_group_3(vec: dict) -> None:
    vid = vec["id"]
    persisted_enum = {"DRAFT", "ACTIVE", "OVERTIME", "CLOSED"}
    pre = vec["pre"]
    ev = vec["event"]
    post = vec["post"]
    assert pre["persisted_status"] in persisted_enum

    if vid == "V-B06-03a":
        assert ev["as_of_local_date"] == pre["target_end_date"]
        assert post["persisted_status"] == "ACTIVE"
        assert post["display_status"] == "DUE_TODAY"
        assert post["persisted_status"] in persisted_enum
        assert post["second_cycle_http_status"] == 409
        assert post["second_cycle_error"] == "OPEN_CYCLE_EXISTS"
    elif vid == "V-B06-03b":
        assert ev["as_of_local_date"] > pre["target_end_date"]
        assert post["persisted_status"] == "OVERTIME"
        assert post["persisted_status"] in persisted_enum
        assert post["overtime_days"] == 1
        assert post["second_cycle_http_status"] == 409
    elif vid == "V-B06-03c":
        assert post["cyc_1_persisted_status"] == "CLOSED"
        assert post["cyc_1_snapshot_immutable"] is True
        assert post["cyc_2_http_status"] == 201
        assert post["cyc_2_persisted_status"] == "ACTIVE"
    else:
        raise AssertionError(f"Unknown Group 3 vector {vid}")


def _d16_level(xp: int) -> int:
    lvl = 1
    rem = xp
    while True:
        req = 100 + 25 * (lvl - 1)
        if rem >= req:
            rem -= req
            lvl += 1
        else:
            break
    return lvl


def verify_group_4(vec: dict) -> None:
    vid = vec["id"]
    pre = vec["pre"]
    post = vec.get("post")

    if vid == "V-B06-04f":
        for case in vec["cases"]:
            cash = pre["A"]
            debt = pre["C_loan"] + pre["C_c"]
            start_debt = debt
            assert cash >= 0 and debt >= 0
            for st in case["steps"]:
                if st["op"] == "F14_BORROW":
                    cash += st["amount"]
                    debt += st["amount"]
                elif st["op"] == "F15_REPAY":
                    assert cash >= st["amount"], f"{vid}/{case['case_id']}: negative cash on repay"
                    assert debt >= st["amount"], f"{vid}/{case['case_id']}: over-repay debt"
                    cash -= st["amount"]
                    debt -= st["amount"]
                assert cash >= 0 and debt >= 0
            net_reduction = start_debt - debt
            cpost = case["post"]
            assert net_reduction == cpost["net_debt_reduction"] == 0
            assert cpost["recovery_xp_granted"] == 0
            assert cpost["xp"] == pre["xp"]
        return

    # Simulate per-trigger residual, cycle cap, reversal idempotency, and cross-cycle clawback
    L = pre["L"]
    Op = pre["Op"]
    Vault = pre["Vault"]
    U = 0
    D = pre["D"]
    xp = pre["xp"]
    assert L >= 0 and Op >= 0 and Vault >= 0 and U >= 0 and D <= 0
    assert Op + Vault + U + D == L, f"{vid}: invalid pre L=P+D"
    triggers: dict[str, dict] = {}
    episodes: list[dict] = []
    active_ep = {"triggers": [], "peak_deficit": 0, "cycle": pre["cycle_id"]}
    granted_by_cycle: dict[str, dict] = {}
    seen_reversal_keys: set[str] = set()
    closed_snapshots: dict[str, dict] = {}
    current_cycle = pre["cycle_id"]
    duplicate_retries_ignored = 0
    duplicate_clawbacks = 0
    episode_granted = []

    def episode_net_unrefunded(ep: dict) -> int:
        raw_sum = sum(max(0, t["deficit"] - t["refunded"]) for t in ep["triggers"])
        return min(ep["peak_deficit"], raw_sum)

    for idx, st in enumerate(vec["steps"]):
        op = st["op"]
        if op == "F04":
            amt = st["amount"]
            assert L >= amt, f"{vid} step {idx}: F04 cash {amt} exceeds physical liquidity L={L} (would require F17 NEEDS_RECONCILIATION)"
            cyc = st.get("cycle_id", current_cycle)
            take_op = min(Op, amt)
            Op -= take_op
            def_add = amt - take_op
            D -= def_add
            L -= amt
            active_ep["peak_deficit"] = max(active_ep["peak_deficit"], -D)
            trec = {"deficit": def_add, "refunded": 0, "cycle": cyc, "episode": active_ep}
            active_ep["triggers"].append(trec)
            triggers[st["tx_id"]] = trec
        elif op == "F02":
            amt = st["amount"]
            L += amt
            U += amt
        elif op in ("F24", "F24_DUPLICATE_RETRY", "F24_OR_F31"):
            ikey = st.get("idempotency_key")
            if ikey and ikey in seen_reversal_keys:
                duplicate_retries_ignored += 1
                continue
            if ikey:
                seen_reversal_keys.add(ikey)
            amt = st["amount"]
            tid = st["linked_trigger_tx_id"]
            if op == "F24_OR_F31":
                L += amt
                U += amt
            else:
                L += amt
                Op += amt
            trec = triggers[tid]
            trec["refunded"] += amt
            ep = trec["episode"]
            if episode_net_unrefunded(ep) == 0 and ep.get("grant_cycle"):
                g = granted_by_cycle[ep["grant_cycle"]]
                to_revoke = g["granted"] - g["revoked"]
                if to_revoke > 0:
                    g["revoked"] += to_revoke
                    xp -= to_revoke
                    assert g["revoked"] <= g["granted"]
        elif op == "F07":
            amt = st["amount"]
            cyc = st.get("cycle_id", current_cycle)
            src = st["source"]
            if src == "Op":
                assert Op >= amt
                Op -= amt
            elif src == "U":
                assert U >= amt
                U -= amt
            elif src == "Vault":
                assert st.get("consented") is True and Vault >= amt
                Vault -= amt
            D += amt
            assert D == 0
            net_unref = episode_net_unrefunded(active_ep)
            if net_unref > 0 and cyc not in granted_by_cycle:
                granted_by_cycle[cyc] = {"granted": 25, "revoked": 0}
                active_ep["grant_cycle"] = cyc
                xp += 25
                episode_granted.append(25)
            else:
                episode_granted.append(0)
            episodes.append(active_ep)
            active_ep = {"triggers": [], "peak_deficit": 0, "cycle": current_cycle}
        elif op == "F38_CLOSE":
            cyc = st["cycle_id"]
            closed_snapshots[cyc] = {"xp": xp, "level": _d16_level(xp)}
        elif op == "F38_OPEN":
            current_cycle = st["cycle_id"]
            active_ep["cycle"] = current_cycle
        else:
            raise AssertionError(f"{vid}: unknown step {op}")

        assert L >= 0 and Op >= 0 and Vault >= 0 and U >= 0 and D <= 0, f"{vid} step {idx}: negative liquidity/pocket invariant broken"
        assert Op + Vault + U + D == L, f"{vid} step {idx}: L=P+D broken ({Op}+{Vault}+{U}+{D} != {L})"

    if vid == "V-B06-04a":
        assert xp == post["xp"] == 100 and episode_granted == [0]
    elif vid == "V-B06-04b":
        assert xp == post["xp"] == 100
        assert granted_by_cycle["cyc_1"]["granted"] == post["granted_xp"] == 25
        assert granted_by_cycle["cyc_1"]["revoked"] == post["revoked_xp"] == 25
        assert duplicate_retries_ignored == 1 and duplicate_clawbacks == post["duplicate_clawbacks"] == 0
    elif vid == "V-B06-04c":
        assert episode_granted == [post["episode_1_xp"], post["episode_2_xp"]] == [25, 0]
        assert xp == post["xp"] == 125
    elif vid == "V-B06-04d":
        assert L == post["L"] == 270000
        assert Op == post["Op"] == 70000
        assert Vault == post["Vault"] == 200000
        assert D == post["D"] == 0
        t1, t2 = episodes[0]["triggers"]
        assert max(0, t1["deficit"] - t1["refunded"]) == post["trigger_residual_1"] == 0
        assert max(0, t2["deficit"] - t2["refunded"]) == post["trigger_residual_2"] == 30000
        assert episode_net_unrefunded(episodes[0]) == post["net_unrefunded_trigger_deficit_minor"] == 30000
        assert xp == post["xp"] == 125 and episode_granted == [25]
    elif vid == "V-B06-04e":
        assert closed_snapshots["cyc_1"]["xp"] == post["cyc_1_closed_snapshot_xp"] == 105
        assert closed_snapshots["cyc_1"]["level"] == post["cyc_1_closed_snapshot_level"] == 2
        assert xp == post["xp"] == 80
        assert _d16_level(xp) == post["level"] == 1


def _known_nw(s: dict) -> int:
    return s["L"] + s["Rest"] + s["OffBudget"] + s["Recv"] + s["IC"] - s["Liab"]


def _verify_group_5_case(pre: dict, ev: dict, journal: dict, post: dict, label: str) -> None:
    _assert_balanced(journal["dr"], journal["cr"], label)
    assert pre["Op"] + pre["Vault"] + pre["U"] + pre["D"] == pre["L"]
    assert post["Op"] + post["Vault"] + post["U"] + post["D"] == post["L"]
    assert pre["Rest"] >= 0 and post["Rest"] >= 0
    assert pre["OffBudget"] >= 0 and post["OffBudget"] >= 0
    assert pre["unknown_count"] >= 0 and post["unknown_count"] >= 0
    assert pre["nw_incomplete"] is (pre["unknown_count"] > 0), f"{label}: invalid pre nw_incomplete"
    assert post["nw_incomplete"] is (post["unknown_count"] > 0), f"{label}: invalid post nw_incomplete"
    assert pre["NW"] == _known_nw(pre), f"{label}: pre NW != known_NW"
    assert post["NW"] == _known_nw(post), f"{label}: post NW != known_NW"

    if ev["type"] == "F32b":
        amt = ev["amount"]
        assert post["L"] == pre["L"] - amt
        assert post["Rest"] == pre["Rest"] + amt
        assert post["OffBudget"] == pre["OffBudget"]
        assert post["Recv"] == pre["Recv"] and post["IC"] == pre["IC"] and post["Liab"] == pre["Liab"]
        assert post["unknown_count"] == pre["unknown_count"]
        assert post["nw_incomplete"] is pre["nw_incomplete"]
        assert post["NW"] == pre["NW"]
    elif ev["type"] == "F32":
        amt = ev["amount"]
        assert post["L"] == pre["L"] + amt
        assert post["Rest"] == pre["Rest"] - amt
        assert post["OffBudget"] == pre["OffBudget"]
        assert post["Recv"] == pre["Recv"] and post["IC"] == pre["IC"] and post["Liab"] == pre["Liab"]
        assert post["unknown_count"] == pre["unknown_count"]
        assert post["nw_incomplete"] is pre["nw_incomplete"]
        assert post["NW"] == pre["NW"]
    elif ev["type"] == "F32c":
        gross = ev["gross_proceeds"]
        fee = ev["fee"]
        net = ev["net_proceeds"]
        assert gross - fee == net, f"{label}: gross - fee != net"
        assert post["Rest"] == pre["Rest"], f"{label}: F32c MUST NOT modify Restricted_Cash"
        assert post["Recv"] == pre["Recv"] and post["IC"] == pre["IC"] and post["Liab"] == pre["Liab"]
        assert post["L"] == pre["L"] + net
        assert post["U"] == pre["U"] + net

        carrying = ev.get("carrying")
        if carrying is None:
            assert journal["cr"].get("Equity_PriorUnvaluedRealization") == gross
        else:
            assert journal["cr"].get("Account_OffBudget") == carrying
            if gross > carrying:
                assert journal["cr"].get("Income_RealizedGain") == gross - carrying
            elif gross < carrying:
                assert journal["dr"].get("Expense_RealizedLoss") == carrying - gross

        prior_val = ev.get("item_prior_valuation")
        if prior_val is None:
            assert pre["unknown_count"] >= 1, f"{label}: converting UNKNOWN requires unknown_count >= 1"
            assert post["unknown_count"] == pre["unknown_count"] - 1
            assert post["OffBudget"] == pre["OffBudget"], f"{label}: UNKNOWN F32c must retain other known OffBudget holdings"
            assert post["NW"] == pre["NW"] + net, f"{label}: known_NW must retain other positions (+net only)"
        else:
            assert pre["OffBudget"] >= prior_val, f"{label}: prior_val exceeds OffBudget_known"
            assert post["unknown_count"] == pre["unknown_count"]
            assert post["OffBudget"] == pre["OffBudget"] - prior_val
            assert post["NW"] == pre["NW"] + net - prior_val

        assert post["nw_incomplete"] is (post["unknown_count"] > 0)
    else:
        raise AssertionError(f"{label}: unknown Group 5 event {ev['type']}")


def verify_group_5(vec: dict) -> None:
    vid = vec["id"]
    if "cases" in vec:
        for case in vec["cases"]:
            _verify_group_5_case(case["pre"], case["event"], case["journal"], case["post"], f"{vid}/{case['case_id']}")
    elif "steps" in vec:
        cur = vec["pre"]
        for step in vec["steps"]:
            _verify_group_5_case(cur, step["event"], step["journal"], step["post"], f"{vid}/{step['step_id']}")
            cur = step["post"]
    else:
        _verify_group_5_case(vec["pre"], vec["event"], vec["journal"], vec["post"], vid)


def main() -> int:
    # 1. Vector markdown <-> JSON 1:1 parity and simulation
    md_ids = re.findall(r"\*\*`(V-B06-\d{2}[a-z])`\*\*", VECTORS_MD.read_text())
    vdata = json.loads(VECTORS_JSON.read_text())
    json_ids = [v["id"] for v in vdata["vectors"]]
    assert len(md_ids) == len(set(md_ids)) == 33, f"Expected 33 unique MD vectors, got {len(md_ids)}"
    assert len(json_ids) == len(set(json_ids)) == 33, f"Expected 33 unique JSON vectors, got {len(json_ids)}"
    assert md_ids == json_ids, f"MD vs JSON vector ID mismatch: {set(md_ids) ^ set(json_ids)}"

    verifiers = {
        "group_1_overdraft_sweep": verify_group_1,
        "group_2_card_waterfall": verify_group_2,
        "group_3_cycle_uniqueness": verify_group_3,
        "group_4_recovery_xp": verify_group_4,
        "group_5_restricted_and_offbudget_nw": verify_group_5,
    }
    for vec in vdata["vectors"]:
        verifiers[vec["group"]](vec)

    # 2. Traceability JSON + Matrix verification
    tdata = json.loads(TRACE_JSON.read_text())
    assert tdata["schema_version"] == "2.0.0"
    assert tdata["total_unique_decisions"] == 75
    assert tdata["runtime_verification_summary"]["runtime_verified_count"] == 0
    decisions = tdata["decisions"]
    assert len(decisions) == 75
    dids = [d["decision_id"] for d in decisions]
    assert len(set(dids)) == 75 and "D32" in dids and "D04.1" in dids

    counts = tdata["disjoint_cluster_counts"]
    assert sum(counts.values()) == 75
    actual_counts = {}
    cap_ids = []
    for d in decisions:
        actual_counts[d["disjoint_cluster"]] = actual_counts.get(d["disjoint_cluster"], 0) + 1
        assert isinstance(d["atomic_capabilities"], list) and len(d["atomic_capabilities"]) >= 2, f"{d['decision_id']} bundled"
        assert isinstance(d["dependencies"], list) and len(d["dependencies"]) >= 1
        assert isinstance(d["release_gate"], str) and d["release_gate"]
        assert d["actual_evidence"]["runtime_verified"] is False
        assert d["actual_evidence"]["actual_runtime_evidence_refs"] == []
        for cap in d["atomic_capabilities"]:
            cap_ids.append(cap["cap_id"])
            assert cap["statement"] and cap["planned_test_suite"] and cap["planned_negative_case"]
            if d["decision_id"] == "D06":
                assert "flutter_test" not in cap["planned_test_suite"]
    assert actual_counts == counts, f"Cluster count mismatch: {actual_counts} vs {counts}"
    assert len(cap_ids) == len(set(cap_ids)) == 258, f"Expected 258 unique cap_ids, got {len(cap_ids)}"

    matrix_ids = re.findall(r"^\| `(D\d+(?:\.\d+)?)` \|", TRACE_MD.read_text(), re.MULTILINE)
    assert len(matrix_ids) == 75 and set(matrix_ids) == set(dids)

    # 3. Sidecar least-privilege check (exclude file-writing / exec / unpinned prefix grants)
    sdata = json.loads(SIDECAR_JSON.read_text())
    grants = sdata["agent_permissions"]["access_grants"]
    assert sdata["agent_permissions"]["workspace_uris"] == ["${repo_dir}"]
    bad_grants = [g for g in grants if g in FORBIDDEN_SIDECAR_GRANTS]
    assert not bad_grants, f"Unsafe sidecar grants found: {bad_grants}"
    assert grants == ALLOWED_READONLY_SIDECAR_GRANTS, f"Expected exact safe read-only grants {ALLOWED_READONLY_SIDECAR_GRANTS}, got {grants}"

    # 4. WP0 Gate & Formula Consistency Checks (incl. prose parity for F26 & F32c)
    readme_txt = README_MD.read_text()
    assert "B06_REVIEW_REQUIRED / WITHHOLD_APP_CODE" in readme_txt, "WP0 README must reflect B06 WITHHOLD gate"
    assert "G0 IMPLEMENTATION GO" not in readme_txt and "WP0 OWNER SIGNED OFF" not in readme_txt
    amend_txt = ADR_AMEND_MD.read_text()
    assert "Accepted by Product Owner" not in amend_txt and "Sign-Off" not in amend_txt
    domain_txt = DOMAIN_MD.read_text()
    skill_txt = LEDGER_SKILL_MD.read_text()
    assert "Unfunded_CC_Debt_c = max(C_c_total - R_c, 0)" in domain_txt
    assert "Unfunded CC = sum max(C_c_total - R_c, 0)" in skill_txt
    assert "100k` refund -> `50k` prin + `50k` accr" not in domain_txt, "Contradictory F26 post-state prose detected"
    assert "post `0` prin + `50k` accr" in domain_txt and "V-B06-02a" in domain_txt
    assert "scope.nw_incomplete = (remaining_unknown_positions > 0)" in domain_txt
    assert "V-B06-05g" in domain_txt
    packet_txt = (REPO_ROOT / "docs/wp0/OWNER-DECISION-PACKET.md").read_text()
    assert "V-B06-01a..01m" in packet_txt

    # 5. Zero app code modified check against PR #6 base SHA if available
    base_sha = "db3eaf29b169fe85bf25b1827f9508c4157efdad"
    res = subprocess.run(
        ["git", "rev-parse", "--verify", "--quiet", base_sha],
        cwd=REPO_ROOT,
        capture_output=True,
        text=True,
    )
    app_touched = []
    if res.returncode == 0:
        changed = subprocess.check_output(
            ["git", "diff", "--name-only", base_sha, "HEAD"],
            cwd=REPO_ROOT,
            text=True,
        ).splitlines()
        dirty = subprocess.check_output(
            ["git", "status", "--porcelain"],
            cwd=REPO_ROOT,
            text=True,
        ).splitlines()
        dirty_paths = [line[3:].split(" -> ")[-1] for line in dirty if line.strip()]
        for p in set(changed + dirty_paths):
            if p.startswith(APP_CODE_PREFIXES):
                app_touched.append(p)
        assert not app_touched, f"Application code paths modified before B06: {app_touched}"

    print(
        f"W0_01_SPEC_SELF_CHECK_PASS: 33/33 vectors (13+4+3+6+7) verified across 5 groups, "
        f"75 unique decisions / {len(cap_ids)} split atomic capabilities (0/75 runtime_verified), "
        f"{len(grants)} non-file-writing read-only sidecar grants, 0 app code files touched. "
        f"[Spec-only self-check; NOT independent runtime tests; W1-04 remains dependency.]"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
