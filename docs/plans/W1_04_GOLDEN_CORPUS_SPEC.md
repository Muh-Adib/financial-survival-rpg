# `W1-04` Shared Golden Corpus Contract & Parity Specification

- **Gate Status:** `CANDIDATE_PRE_B06` (lives in `docs/plans/` during `G0 REVIEW_ONLY/WITHHOLD`; promotes cleanly to `spec/golden/financial_posting_corpus.v1.json` immediately after `B06` passes on PR `#15`)
- **Work Item:** `W1-04` (`v0.0.1` -> `v0.0.4` / `W4-06` / `W6-01` cross-language parity contract)
- **Decisions Covered:** `D13–D16, D21, D24.1, D24.2, D25, D26–D26.4, D33–D39, D44–D56` (`F01`–`F40` + `15` sub-cases + negative/boundary cases)
- **Authoritative Sources:** [`DOMAIN-AND-POSTING.md`](../wp0/DOMAIN-AND-POSTING.md), [`W0-01-B06-REVIEWED-VECTORS.md`](../wp0/W0-01-B06-REVIEWED-VECTORS.md), [`OWNER-DECISION-PACKET.md`](../wp0/OWNER-DECISION-PACKET.md)

---

## 1. Purpose & Cross-Language Parity Guarantee

`DELIVERY-PLAN.md` (`W1-04`) and `ADR-0008` require a single canonical JSON test corpus shared across all four runtimes so financial arithmetic, invariants, and error semantics never diverge:
1. **Rust Backend (`v0.0.1` / `v0.0.4`):** Parses integer/string minor units via checked `i64`/`i128` arithmetic (`TM-09`).
2. **Python Frozen Oracle (`W1-01`):** Retains historical M1-B semantics (`tests/` `29/29`), explicitly documenting intentional policy deltas (such as `engine.py:148` inclusive Fixed Horizon `+1` day count, per-card `R_c`, split `C_c_principal`/`C_c_accrued`, and `F32`/`F32c` NW buckets).
3. **Dart / Flutter Client (`v0.0.5+`):** Validates offline preview/SQLCipher projections using 64-bit integer minor units.
4. **TypeScript Browser Prologue (`v0.6.x` / `W4-06`):** Uses `BigInt` directly from `*_str` decimal-string encodings (never JS `Number` / IEEE-754 floats above $2^{53}-1$).

---

## 2. Wire Schema & Integer Safety Rules

- **Candidate Artifact:** [`w1_04_golden_corpus_candidate.v1.json`](./w1_04_golden_corpus_candidate.v1.json)
- **Promotion Target (Post-`B06`):** `spec/golden/financial_posting_corpus.v1.json`
- **Validator (Spec-Only Self-Check):** [`verify_w1_04_corpus_candidate.py`](./verify_w1_04_corpus_candidate.py)
- **Schema Rules:**
  - Every `B06` vector (`V-B06-01a..05g`, `33` vectors) MUST remain byte/structurally identical to [`w0_01_b06_vectors.v1.json`](../wp0/w0_01_b06_vectors.v1.json) (zero silent edits).
  - Every canonical posting matrix row (`F01`–`F40` and all `15` required sub-cases: `F01b, F01c, F01d, F05b, F16b, F16c, F18b, F22b, F23b, F25b, F26b, F27c, F32b, F32c, F33b`) MUST map to at least one executable vector in the corpus.
  - All financial posting vectors specify balanced integer journals (`sum(Dr) == sum(Cr)` when `journal != null`), explicit pocket allocation deltas (`sum(delta_P) == delta(L)`), non-negative pockets (`P_i >= 0`), non-positive deficit (`D <= 0`), physical liquidity bound (`L >= 0`), and `NW_known` verification (`NW_known = L + Restricted_Cash + OffBudget_Assets_Valuation_Known + Active_Receivables + IssuerCredit - Actual_Liabilities`).
  - Large integer overflow/boundary vectors (`NEG-09`) MUST provide exact decimal-string fields (`*_str`) so TypeScript `BigInt`, Rust `i128`, and Python `int` verify exact `i64::MAX` boundary enforcement without JSON float coercion.
  - Negative rejections MUST specify `expected_status`, `expected_error`, and assert `post == pre` (zero partial mutation / zero phantom postings).

---

## 3. Corpus Sections (`93` Total Vectors — `55/55` Canonical Matrix Codes)

| Corpus Section | Count | Covered Rules & Assertions |
|---|---|---|
| `b06_reviewed_vectors` | `33` | Exact parity import of `V-B06-01a..01m` (13), `02a..02d` (4), `03a..03c` (3), `04a..04f` (6), `05a..05g` (7) from `w0_01_b06_vectors.v1.json` |
| `core_openings_and_cash_flows` | `13` | `F01`, `F01b` (known & `UNKNOWN`), `F01c`, `F01d`, `F02` (salary + payday opt-in preview), `F03`, `F04`, `F05`, `F05b`, `F06` (reallocate + `R_c` surplus release), `F07`, `F08` |
| `debt_card_and_split_flows` | `12` | `F09`, `F10`, `F11` (multi-card `R_A`/`R_B` isolation), `F12` (PayLater), `F13` (principal + interest), `F14`, `F15`, `F27c` (`IssuerCredit_c` offset), `F33`, `F33b`, `F34` (cash-first split), `F40` |
| `assets_receivables_and_adjustments` | `18` | `F18`, `F18b`, `F19` (dated + `UNKNOWN`), `F20` (Model A full + **partial-lot floor rounding & final remainder**), `F21`, `F22`, `F22b`, `F23`, `F23b`, `F24`, `F25`, `F28` + reclass, `F29` (`OD-03 A` `UNCLASSIFIED_REVIEW` -> Loan/Transfer), `F30` (active reversal), `F31` (closed-cycle `+100k`/`-100k`), `F35`, `F36` (`UNPAID->PARTIAL->PAID`), `F37`, `F38` (cycle close no auto-sweep), `F39` |
| `negative_precision_and_timezone` | `17` | `F17` (`202 NEEDS_RECONCILIATION`), `F30` (`202 PENDING_CORRECTION` per `OD-02 A`), `NEG-01..NEG-10b` (unconsented `Vault` `403`, insufficient source `422`, idempotency conflict `409`, stale `previewHash` `409`, excess `R_c` release `422`, excess `F28/F29` reclass `422`, excess `F36` `422`, excess `F24` refund `422`, `i64::MAX` overflow `422`, float/bool rejection `400`), and `V-TZ-01..04` (DST 23h/25h + `Asia/Jakarta` midnight + `engine.py:148` delta) |

---

## 4. Post-`B06` Promotion Checklist (`v0.0.1` `W1-04`)

Once ChatGPT Senior Supervisor clears `B06` on PR `#15`:
1. Promote `docs/plans/w1_04_golden_corpus_candidate.v1.json` -> `spec/golden/financial_posting_corpus.v1.json` (switching `artifact_scope` from `PRE_B06_CANDIDATE` to `W1_04_CANONICAL_CORPUS`).
2. Wire `cargo test` (Rust backend `v0.0.1`/`v0.0.4`), `unittest` (Python delta checks `W1-01`), `flutter test` (`v0.0.5+`), and `node --test` (`BigInt` Web Prologue `W4-06`) directly against `spec/golden/financial_posting_corpus.v1.json`.
