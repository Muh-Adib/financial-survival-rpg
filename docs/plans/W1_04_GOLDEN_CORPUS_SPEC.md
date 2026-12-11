# `W1-04` Shared Golden Corpus Contract & Parity Specification

- **Gate Status:** `CANDIDATE_PRE_B06` (lives in `docs/plans/` during `G0 REVIEW_ONLY/WITHHOLD`; promotes cleanly to `spec/golden/financial_posting_corpus.v1.json` immediately after `B06` passes on PR `#15`)
- **Work Item:** `W1-04` (`v0.0.1` -> `v0.0.4` / `W4-06` / `W6-01` cross-language parity contract)
- **Decisions Covered:** `D13–D16, D21, D24.1, D24.2, D25, D26–D26.4, D33–D39, D44–D56` (`F01`–`F40` + `15` sub-cases + negative/boundary cases)
- **Authoritative Sources:** [`DOMAIN-AND-POSTING.md`](../wp0/DOMAIN-AND-POSTING.md), [`W0-01-B06-REVIEWED-VECTORS.md`](../wp0/W0-01-B06-REVIEWED-VECTORS.md), [`OWNER-DECISION-PACKET.md`](../wp0/OWNER-DECISION-PACKET.md)

---

## 1. Purpose & Cross-Language Parity Guarantee

`DELIVERY-PLAN.md` (`W1-04`) and `ADR-0008` require a single canonical JSON test corpus shared across all four runtimes so financial arithmetic, invariants, and error semantics never diverge:
1. **Rust Backend (`v0.0.1` / `v0.0.4`):** Parses integer/canonical decimal-string minor units via checked `i64`/`i128` arithmetic (`TM-09`).
2. **Python Frozen Oracle (`W1-01`):** Retains historical M1-B semantics (`tests/` `29/29`), explicitly documenting intentional policy deltas (such as `engine.py:148` inclusive Fixed Horizon `+1` day count, per-card `R_c`, split `C_c_principal`/`C_c_accrued`, and `F32`/`F32c` NW buckets).
3. **Dart / Flutter Client (`v0.0.5+`):** Validates offline preview/SQLCipher projections using 64-bit integer minor units and canonical decimal-string boundary parsing.
4. **TypeScript Browser Prologue (`v0.6.x` / `W4-06`):** Uses `BigInt` directly from canonical decimal strings or a lossless raw-text JSON parser before any `Number` conversion (never standard `JSON.parse` `Number` / IEEE-754 coercion where $|n| > 2^{53}-1$).

---

## 2. Wire Schema & Integer Safety Rules

- **Candidate Artifact:** [`w1_04_golden_corpus_candidate.v1.json`](./w1_04_golden_corpus_candidate.v1.json)
- **Promotion Target (Post-`B06`):** `spec/golden/financial_posting_corpus.v1.json`
- **Validator (Spec-Only Self-Check):** [`verify_w1_04_corpus_candidate.py`](./verify_w1_04_corpus_candidate.py)
- **Schema Rules:**
  - Every `B06` vector (`V-B06-01a..05g`, `33` vectors) MUST remain byte/structurally identical to [`w0_01_b06_vectors.v1.json`](../wp0/w0_01_b06_vectors.v1.json) (zero silent edits; all `B06` numeric fields are $\ll 2^{53}-1$).
  - Every canonical posting matrix row (`F01`–`F40` and all `15` required sub-cases: `F01b, F01c, F01d, F05b, F16b, F16c, F18b, F22b, F23b, F25b, F26b, F27c, F32b, F32c, F33b`) MUST pass **executable semantic validation** (not merely carry `matrix_refs` labels).
  - All financial posting vectors specify balanced integer journals using **strictly typed accounts** tied to state deltas (`net_dr(ELIGIBLE) == ΔL`, per-account `eligible_accounts` equality, `net_dr(RESTRICTED) == ΔRestricted`, `net_dr(Q) == ΔReceivables`, `net_dr(IssuerCredit) == ΔIssuerCredit`, `net_cr(LIABILITY) == ΔC_total`, per-card liability/reserve identity binding, and Model A `H` asset cost/valuation checks), **mandatory full `pocket_deltas` dict equality** (`pocket_deltas == actual_deltas` across all pockets + `@UNFUNDED_DEFICIT`, `sum(delta_P) + delta_D == delta(L)`), non-negative pockets (`P_i >= 0`), non-positive deficit (`D <= 0`), physical liquidity bound (`L >= 0`), and `NW_known` verification.
  - **Exact Wire Encoding Outside JS Safe Integer Range (`FND-10` / `R18`):** Every amount outside `[-9007199254740991, 9007199254740991]` ($|n| > 2^{53}-1$) — **including non-overflow valid postings, state balances, and `i64::MIN`/`i64::MAX` boundary tests, NOT only overflow fixtures** — MUST be encoded as a canonical decimal string matching `^(0|-?[1-9][0-9]*)$`. Bare JSON integer literals outside `[-9007199254740991, 9007199254740991]` are strictly forbidden in corpus JSON, and consumers MUST decode wire amounts via canonical decimal strings or a lossless raw-text parser before any `Number` conversion.
  - **Precision, Overflow & Malformed Input Guards:** Consumers across Rust, Python, Dart, and TypeScript `BigInt` MUST preserve exact `9007199254740993` and `-9007199254740993` without IEEE-754 rounding to `±9007199254740992`, accept valid `i64::MAX` (`9223372036854775807`) and `i64::MIN` (`-9223372036854775808`), reject `i64` overflow/underflow with `422 INTEGER_OVERFLOW`, and reject malformed canonical strings (`"100.50"`, `"1e5"`, `"+100"`, `"00100"`, `"-0"`, `" 100"`, `""`, trailing alpha), floats, and booleans with `400 INVALID_MINOR_UNITS`.
  - Negative rejections MUST specify `expected_status`, `expected_error`, and assert `post == pre` (zero partial mutation / zero phantom postings).

---

## 3. Corpus Sections (`55/55` Canonical Matrix Codes Semantically Verified)

| Corpus Section | Count | Covered Rules & Assertions |
|---|---|---|
| `b06_reviewed_vectors` | `33` | Exact parity import & semantic checks for `V-B06-01a..01m` (13), `02a..02d` (4), `03a..03c` (3), `04a..04f` (6), `05a..05g` (7) from `w0_01_b06_vectors.v1.json` |
| `core_openings_and_cash_flows` | `15` | `F01` (incl. `9007199254740993` canonical-string non-overflow), `F01b` (known & `UNKNOWN`), `F01c`, `F01d`, `F02`, `F03`, `F04` (incl. `-9007199254740993` deficit canonical-string), `F05`, `F05b`, `F06`, `F07`, `F08` |
| `debt_card_and_split_flows` | `12` | `F09`, `F10`, `F11` (multi-card `C_A`/`C_B` & `R_A`/`R_B` isolation), `F12` (PayLater), `F13`, `F14`, `F15`, `F27c` (`IssuerCredit_c` offset), `F33`, `F33b`, `F34` (cash-first split), `F40` |
| `assets_receivables_and_adjustments` | `18` | `F18`, `F18b`, `F19` (dated + `UNKNOWN`), `F20` (Model A full + **partial-lot floor rounding & final remainder**), `F21`, `F22`, `F22b`, `F23`, `F23b`, `F24`, `F25`, `F28` + reclass, `F29` (`OD-03 A` `UNCLASSIFIED_REVIEW` -> Loan/Transfer), `F30`, `F31`, `F35`, `F36`, `F37`, `F38`, `F39` |
| `negative_precision_and_timezone` | `32` | `F17` (`202 NEEDS_RECONCILIATION`), `F30` (`202 PENDING_CORRECTION` per `OD-02 A`), `NEG-01..NEG-08` (protected `Vault`, insufficient source, idempotency conflict, stale `previewHash`, excess `R_c` release, excess `F28/F29` reclass, excess `F36`/`F24`), `PREC-01..03b` (`±9007199254740993`, `i64::MAX`/`i64::MIN`), `NEG-09..09d` (`i64` overflow/underflow `422`), `NEG-10a..10j` (float/bool & malformed canonical strings `400`), and `V-TZ-01..04` (DST 23h/25h + `Asia/Jakarta` midnight + `engine.py:148` delta) |

---

## 4. Post-`B06` Promotion Checklist (`v0.0.1` `W1-04`)

Once ChatGPT Senior Supervisor clears `B06` on PR `#15`:
1. Promote `docs/plans/w1_04_golden_corpus_candidate.v1.json` -> `spec/golden/financial_posting_corpus.v1.json` (switching `artifact_scope` from `PRE_B06_CANDIDATE` to `W1_04_CANONICAL_CORPUS`).
2. Wire `cargo test` (Rust backend `v0.0.1`/`v0.0.4`), `unittest` (Python delta checks `W1-01`), `flutter test` (`v0.0.5+`), and `node --test` (`BigInt` + lossless parser `W4-06`) directly against `spec/golden/financial_posting_corpus.v1.json`.
