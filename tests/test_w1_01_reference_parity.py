import ast
import contextlib
import hashlib
import io
import json
import re
import sqlite3
import tempfile
import unittest
from pathlib import Path

from financial_survival import DomainError, Engine
from financial_survival import demo as frozen_demo

REPO_ROOT = Path(__file__).resolve().parents[1]
FIXTURE_PATH = REPO_ROOT / "tests/fixtures/w1_01_baseline_parity_matrix.v1.json"
INVENTORY_MD_PATH = REPO_ROOT / "docs/wp0/W1-01-REFERENCE-BASELINE-INVENTORY.md"
DOMAIN_POSTING_MD = REPO_ROOT / "docs/wp0/DOMAIN-AND-POSTING.md"
B06_VECTORS_JSON = REPO_ROOT / "docs/wp0/w0_01_b06_vectors.v1.json"

TS = "2026-11-30T10:00:00+07:00"
FORBIDDEN_NETWORK_IMPORTS = {
    "aiohttp",
    "asyncio",
    "fastapi",
    "flask",
    "http",
    "socket",
    "socketserver",
    "ssl",
    "urllib",
}


class W101ReferenceBaselineParityTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.db_path = Path(self.tmp.name) / "w1_01_parity.sqlite"
        self.engine = Engine(self.db_path)

    def tearDown(self):
        self.engine.close()
        self.tmp.cleanup()

    def _load_matrix(self) -> dict:
        self.assertTrue(FIXTURE_PATH.exists(), f"Missing W1-01 manifest: {FIXTURE_PATH}")
        return json.loads(FIXTURE_PATH.read_text(encoding="utf-8"))

    def _setup_standard_scope(self, scope: str = "u") -> None:
        self.engine.setup(scope, "2026-11-01", "2026-12-01")
        self.engine.add_account(scope, "bca", "BANK")
        self.engine.add_account(scope, "gopay", "EWALLET")
        self.engine.add_account(scope, "cc_a", "CREDIT_CARD")
        self.engine.add_account(scope, "cc_b", "CREDIT_CARD")
        self.engine.add_account(scope, "paylater", "PAYLATER")

    def test_frozen_python_source_integrity_and_zero_exposure(self):
        matrix = self._load_matrix()
        self.assertEqual(matrix["schema_version"], "1.0.0")
        self.assertEqual(matrix["work_item"], "W1-01")
        self.assertEqual(matrix["approved_spec_base_sha"], "e418a19a8bb07d505558272df80bb4164251f3e6")
        self.assertEqual(matrix["frozen_main_sha"], "3e624ac")

        for entry in matrix["frozen_files"]:
            rel = entry["path"]
            fpath = REPO_ROOT / rel
            self.assertTrue(fpath.exists(), f"Missing frozen baseline file: {rel}")
            digest = hashlib.sha256(fpath.read_bytes()).hexdigest()
            self.assertEqual(digest, entry["sha256"], f"Frozen baseline modified unexpectedly: {rel}")

        # Verify prototype never exposes HTTP/network/socket endpoints.
        for py_rel in (
            "src/financial_survival/__init__.py",
            "src/financial_survival/engine.py",
            "src/financial_survival/demo.py",
        ):
            tree = ast.parse((REPO_ROOT / py_rel).read_text(encoding="utf-8"), filename=py_rel)
            imported = set()
            for node in ast.walk(tree):
                if isinstance(node, ast.Import):
                    for alias in node.names:
                        imported.add(alias.name.split(".")[0])
                elif isinstance(node, ast.ImportFrom) and node.module:
                    imported.add(node.module.split(".")[0])
            self.assertFalse(
                imported & FORBIDDEN_NETWORK_IMPORTS,
                f"{py_rel} imported forbidden network/server module(s): {imported & FORBIDDEN_NETWORK_IMPORTS}",
            )

        self.assertIn("not an authentication boundary", Engine.__doc__ or "")
        self.assertTrue(INVENTORY_MD_PATH.exists(), f"Missing inventory doc: {INVENTORY_MD_PATH}")
        inv_txt = INVENTORY_MD_PATH.read_text(encoding="utf-8")
        self.assertIn("engine.py:148", inv_txt)
        self.assertIn("60a52bcc7c91efac2b52075536da0446bbeb537d7937d048a704096c43cc28db", inv_txt)

    def test_demo_baseline_execution_and_balances(self):
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            frozen_demo.main()
        out = buf.getvalue()
        marker = "After settlement:"
        self.assertIn("After card charge:", out)
        self.assertIn(marker, out)
        settled_json = out.split(marker, 1)[1].strip()
        snap = json.loads(settled_json)
        self.assertEqual(snap["accounts"], {"BCA": 4800000, "CC": 0})
        self.assertEqual(snap["pockets"]["operational"], 0)
        self.assertEqual(snap["pockets"]["bills"], 1950000)
        self.assertEqual(snap["pockets"]["vault"], 3000000)
        self.assertEqual(snap["pockets"]["cc-reserve"], 0)
        self.assertEqual(snap["unfunded_deficit"], -150000)
        self.assertEqual(snap["unfunded_cc_debt"], 0)
        self.assertEqual(snap["net_worth"], 4800000)

    def test_baseline_inventory_covers_all_55_posting_rules_and_33_b06_vectors(self):
        matrix = self._load_matrix()
        doc_rules = [
            m.group(1)
            for line in DOMAIN_POSTING_MD.read_text(encoding="utf-8").splitlines()
            if (m := re.match(r"^\|\s*`(F[0-9]+[a-z]?)`\s*\|", line))
        ]
        self.assertEqual(len(doc_rules), 55)
        mapped_rules = [r["rule_id"] for r in matrix["posting_rules"]]
        self.assertEqual(len(mapped_rules), 55)
        self.assertEqual(mapped_rules, doc_rules)

        delta_ids = {d["delta_id"] for d in matrix["policy_deltas"]}
        self.assertEqual(len(delta_ids), 9)
        valid_statuses = {
            "EXACT_PARITY",
            "PARTIAL_PARITY_WITH_DELTA",
            "INTENTIONAL_POLICY_DELTA",
            "UNSUPPORTED_IN_FROZEN_M1B",
        }
        engine_lines = len((REPO_ROOT / "src/financial_survival/engine.py").read_text(encoding="utf-8").splitlines())
        schema_lines = len((REPO_ROOT / "src/financial_survival/schema.sql").read_text(encoding="utf-8").splitlines())
        status_counts = {s: 0 for s in valid_statuses}
        for rule in matrix["posting_rules"]:
            st = rule["frozen_m1b_status"]
            self.assertIn(st, valid_statuses)
            status_counts[st] += 1
            for d_id in rule["delta_refs"]:
                self.assertIn(d_id, delta_ids, f"{rule['rule_id']} cites unknown delta {d_id}")
            if st != "EXACT_PARITY":
                self.assertTrue(rule["delta_refs"], f"{rule['rule_id']} must reference at least one DELTA-*")
            for ref in rule["engine_ref"].split(","):
                ref = ref.strip()
                if ":" in ref and ref.split(":")[0] in ("engine.py", "schema.sql"):
                    fname, span = ref.split(":", 1)
                    max_l = engine_lines if fname == "engine.py" else schema_lines
                    lo_hi = [int(x) for x in span.split("-")]
                    self.assertTrue(1 <= lo_hi[0] <= lo_hi[-1] <= max_l, f"Out-of-bounds ref {ref} in {rule['rule_id']}")
                elif ref.isdigit():
                    self.assertTrue(1 <= int(ref) <= engine_lines)

        self.assertEqual(
            status_counts,
            {
                "EXACT_PARITY": 5,
                "PARTIAL_PARITY_WITH_DELTA": 14,
                "INTENTIONAL_POLICY_DELTA": 2,
                "UNSUPPORTED_IN_FROZEN_M1B": 34,
            },
        )

        b06_data = json.loads(B06_VECTORS_JSON.read_text(encoding="utf-8"))
        b06_ids = [v["id"] for v in b06_data["vectors"]]
        self.assertEqual(len(b06_ids), 33)
        mapped_b06 = [v["vector_id"] for v in matrix["b06_vectors"]]
        self.assertEqual(mapped_b06, b06_ids)
        b06_counts = {}
        for v in matrix["b06_vectors"]:
            self.assertTrue(v["delta_refs"], f"{v['vector_id']} must reference DELTA-* explaining M1-B vs B06 gap")
            for d_id in v["delta_refs"]:
                self.assertIn(d_id, delta_ids)
            b06_counts[v["m1b_status"]] = b06_counts.get(v["m1b_status"], 0) + 1
        self.assertEqual(b06_counts, {"PARTIAL_PARITY_WITH_DELTA": 1, "UNSUPPORTED_IN_FROZEN_M1B": 32})

    def test_delta_01_fixed_horizon_plus_one_and_overtime_vs_engine_py_148(self):
        self._setup_standard_scope()
        self.engine.post("u", "open", "OPENING", effective_at=TS, amount=100000, account="bca")
        self.engine.post(
            "u", "alloc", "REALLOCATE", effective_at=TS, amount=100000, source="unallocated", target="operational"
        )

        # Cycle target_end_date = 2026-12-01.
        # 2026-11-21 -> engine.py:148 gives (2026-12-01 - 2026-11-21).days == 10 (exclusive).
        # WP0 Fixed Horizon inclusive +1 requires 11 days (floor(100000 / 11) == 9090).
        hp_mid = self.engine.hp("u", "2026-11-21")
        self.assertEqual(hp_mid["remaining_days"], 10)
        self.assertEqual(hp_mid["daily_limit"], 10000)
        wp0_inclusive_days = (10) + 1
        self.assertEqual(100000 // wp0_inclusive_days, 9090)
        self.assertNotEqual(hp_mid["remaining_days"], wp0_inclusive_days)

        # Target end date itself: engine.py:148 clamps max(0, 1) == 1.
        hp_end = self.engine.hp("u", "2026-12-01")
        self.assertEqual(hp_end["remaining_days"], 1)
        self.assertEqual(hp_end["daily_limit"], 100000)

        # Past target_end_date (OVERTIME day): engine.py:148 still returns clamped daily_limit=100000.
        # WP0 forbids denominator-1 safe daily limit during OVERTIME.
        hp_overtime = self.engine.hp("u", "2026-12-02")
        self.assertEqual(hp_overtime["remaining_days"], 1)
        self.assertEqual(hp_overtime["daily_limit"], 100000)

    def test_delta_02_cash_overspend_f04_rejected_in_frozen_engine(self):
        self._setup_standard_scope()
        self.engine.post("u", "open", "OPENING", effective_at=TS, amount=1000000, account="bca")
        self.engine.post(
            "u", "op", "REALLOCATE", effective_at=TS, amount=100000, source="unallocated", target="operational"
        )
        self.engine.post(
            "u", "vault", "REALLOCATE", effective_at=TS, amount=500000, source="unallocated", target="vault"
        )

        # Frozen M1-B engine.py:198 calls _source() and rejects cash overspend (unlike WP0 F04 deficit routing).
        with self.assertRaises(DomainError):
            self.engine.post(
                "u", "overspend", "EXPENSE", effective_at=TS, amount=250000, account="bca", pocket="operational"
            )
        snap = self.engine.snapshot("u")
        self.assertEqual(snap["liquid"], 1000000)
        self.assertEqual(snap["pockets"]["operational"], 100000)
        self.assertEqual(snap["pockets"]["vault"], 500000)
        self.assertEqual(snap["unfunded_deficit"], 0)

    def test_delta_03_effective_hp_ignores_deficit_in_frozen_engine(self):
        self._setup_standard_scope()
        self.engine.post("u", "open", "OPENING", effective_at=TS, amount=150000, account="bca")
        self.engine.post(
            "u", "op", "REALLOCATE", effective_at=TS, amount=150000, source="unallocated", target="operational"
        )
        # BANK_FEE of 200k exhausts Op (150k -> 0) and leaves D = -50k (liquid = -50k).
        self.engine.post("u", "fee", "BANK_FEE", effective_at=TS, amount=200000, account="bca")
        # INCOME 100k brings liquid = 50k and unallocated = 100k -> move 100k to Op while D stays -50k.
        self.engine.post("u", "inc", "INCOME", effective_at=TS, amount=100000, account="bca")
        self.engine.post(
            "u", "op2", "REALLOCATE", effective_at=TS, amount=100000, source="unallocated", target="operational"
        )
        snap = self.engine.snapshot("u")
        self.assertEqual(snap["liquid"], 50000)
        self.assertEqual(snap["pockets"]["operational"], 100000)
        self.assertEqual(snap["pockets"]["unallocated"], 0)
        self.assertEqual(snap["unfunded_deficit"], -50000)

        # Frozen engine.py:147 ignores D and returns nominal 100000; WP0 D46 effective capacity = max(0, P_i + D) = 50000.
        hp = self.engine.hp("u", "2026-11-30", pending_holds=10000)
        self.assertEqual(hp["remaining_hp"], 90000)
        wp0_effective_hp = max(0, snap["pockets"]["operational"] + snap["unfunded_deficit"]) - 10000
        self.assertEqual(wp0_effective_hp, 40000)

    def test_delta_04_pooled_cc_reserve_and_waterfall_absent_in_frozen_engine(self):
        self._setup_standard_scope()
        self.engine.post("u", "open", "OPENING", effective_at=TS, amount=1000000, account="bca")
        self.engine.post(
            "u", "op", "REALLOCATE", effective_at=TS, amount=100000, source="unallocated", target="operational"
        )

        # Charge cc_a 100k (funded into pooled cc-reserve=100k), then cc_b 200k (unfunded).
        self.engine.post("u", "chg_a", "CC_CHARGE", effective_at=TS, amount=100000, account="cc_a", pocket="operational")
        self.engine.post("u", "chg_b", "CC_CHARGE", effective_at=TS, amount=200000, account="cc_b", pocket="operational")
        snap = self.engine.snapshot("u")
        self.assertEqual(snap["pockets"]["cc-reserve"], 100000)
        self.assertEqual(snap["unfunded_cc_debt"], 200000)

        # Frozen M1-B allows settling cc_b using cc_a's pooled cc-reserve with D == 0 (violates WP0 F11 per-card R_c).
        self.engine.post("u", "settle_b", "CC_SETTLEMENT", effective_at=TS, amount=100000, account="bca", credit_card="cc_b")
        snap2 = self.engine.snapshot("u")
        self.assertEqual(snap2["pockets"]["cc-reserve"], 0)
        self.assertEqual(snap2["unfunded_deficit"], 0)

        # Over-settlement (IssuerCredit F27), non-operational CC charge, and surplus R_c release are rejected.
        with self.assertRaises(DomainError):
            self.engine.post(
                "u", "over_settle", "CC_SETTLEMENT", effective_at=TS, amount=200000, account="bca", credit_card="cc_b"
            )
        with self.assertRaises(DomainError):
            self.engine.post(
                "u", "cc_unalloc", "CC_CHARGE", effective_at=TS, amount=10000, account="cc_a", pocket="unallocated"
            )
        # Re-create surplus reserve via cc_a charge & test cc-reserve release blocked in M1-B.
        self.engine.post(
            "u", "op2", "REALLOCATE", effective_at=TS, amount=50000, source="unallocated", target="operational"
        )
        self.engine.post("u", "chg_a2", "CC_CHARGE", effective_at=TS, amount=50000, account="cc_a", pocket="operational")
        with self.assertRaises(DomainError):
            self.engine.post(
                "u", "release", "REALLOCATE", effective_at=TS, amount=10000, source="cc-reserve", target="unallocated"
            )

    def test_delta_05_overdraft_f16_unsupported_in_frozen_engine(self):
        self._setup_standard_scope()
        with self.assertRaises(DomainError):
            self.engine.add_account("u", "od", "OVERDRAFT")

    def test_delta_06_cycle_status_draft_and_close_unsupported(self):
        self._setup_standard_scope()
        # Frozen schema.sql CHECK excludes 'DRAFT'; partial index covers only ('ACTIVE','OVERTIME').
        with self.assertRaises(sqlite3.IntegrityError):
            self.engine.db.execute(
                "INSERT INTO financial_cycles VALUES('u','c_draft','ANCHOR_PAYDAY','DRAFT','2026-12-01','2027-01-01',NULL)"
            )
        with self.assertRaises(sqlite3.IntegrityError):
            self.engine.db.execute(
                "INSERT INTO financial_cycles VALUES('u','c_second','ANCHOR_PAYDAY','ACTIVE','2026-12-01','2027-01-01',NULL)"
            )
        self.assertFalse(hasattr(self.engine, "close_cycle"))

    def test_delta_07_recovery_events_not_aggregated_or_resolved_in_frozen_engine(self):
        self._setup_standard_scope()
        self.engine.post("u", "open", "OPENING", effective_at=TS, amount=100000, account="bca")
        self.engine.post(
            "u", "op", "REALLOCATE", effective_at=TS, amount=5000, source="unallocated", target="operational"
        )
        self.engine.post("u", "fee1", "BANK_FEE", effective_at=TS, amount=15000, account="bca")
        self.engine.post("u", "fee2", "BANK_FEE", effective_at=TS, amount=20000, account="bca")
        self.engine.post("u", "rec", "RECOVER_DEFICIT", effective_at=TS, amount=30000, source="unallocated", approved=True)

        self.assertEqual(self.engine.snapshot("u")["unfunded_deficit"], 0)
        rows = self.engine.db.execute(
            "SELECT subtype, amount_minor, status FROM recovery_events WHERE owner_scope_id='u' ORDER BY rowid"
        ).fetchall()
        # Frozen M1-B stores 2 separate rows and leaves both 'OPEN' even after D reaches 0.
        self.assertEqual([(r["subtype"], r["amount_minor"], r["status"]) for r in rows], [
            ("LIQUIDITY_ALLOCATION_DEFICIT", 10000, "OPEN"),
            ("LIQUIDITY_ALLOCATION_DEFICIT", 20000, "OPEN"),
        ])

    def test_delta_08_wp0_missing_operations_and_unknown_valuation_rejected(self):
        self._setup_standard_scope()
        self.engine.post("u", "open", "OPENING", effective_at=TS, amount=2000000, account="bca")
        self.engine.post(
            "u", "inv", "REALLOCATE", effective_at=TS, amount=1000000, source="unallocated", target="investment"
        )
        self.engine.post(
            "u",
            "buy",
            "ASSET_PURCHASE",
            effective_at=TS,
            amount=1000000,
            account="bca",
            asset="gold1",
            asset_type="GOLD",
            quantity="1.5",
        )
        # UNKNOWN valuation (None) rejected in frozen Engine.
        with self.assertRaises(DomainError):
            self.engine.post("u", "val_unk", "ASSET_VALUATION", effective_at=TS, amount=None, asset="gold1")

        # Unsupported WP0 transaction types & account classes in frozen M1-B.
        for kind, extra in [
            ("LOAN_BORROW", {"account": "bca"}),
            ("LOAN_REPAY", {"account": "bca"}),
            ("ASSET_DISPOSAL", {"account": "bca", "asset": "gold1"}),
            ("OFF_BUDGET_CONVERSION", {"account": "bca"}),
            ("CASH_REFUND", {"account": "bca"}),
            ("SPLIT_EXPENSE", {"account": "bca"}),
            ("RECONCILE_LOSS", {"account": "bca"}),
            ("RECONCILE_GAIN", {"account": "bca"}),
            ("REVERSAL", {"account": "bca"}),
            ("RESTRICTED_FREEZE", {"account": "bca"}),
        ]:
            with self.assertRaises(DomainError, msg=f"{kind} unexpectedly succeeded"):
                self.engine.post("u", f"unsupported-{kind}", kind, effective_at=TS, amount=1000, **extra)

        with self.assertRaises(sqlite3.IntegrityError):
            self.engine.db.execute(
                "INSERT INTO financial_accounts VALUES('u','escrow','RESTRICTED','ESCROW','IDR')"
            )

    def test_parity_supported_f_cases_and_core_ledger_invariants(self):
        self._setup_standard_scope()
        # F01 Opening + F02 Income + F06 Reallocate + F03 Expense + F05 Transfer+Fee + F08 Fee + F07 Recovery
        self.engine.post("u", "f01", "OPENING", effective_at=TS, amount=3000000, account="bca")
        self.engine.post("u", "f02", "INCOME", effective_at=TS, amount=1000000, account="bca")
        self.engine.post("u", "f06_op", "REALLOCATE", effective_at=TS, amount=500000, source="unallocated", target="operational")
        self.engine.post("u", "f06_vault", "REALLOCATE", effective_at=TS, amount=1000000, source="unallocated", target="vault")
        self.engine.post("u", "f06_inv", "REALLOCATE", effective_at=TS, amount=1000000, source="unallocated", target="investment")
        self.engine.post("u", "f03", "EXPENSE", effective_at=TS, amount=100000, account="bca", pocket="operational")
        self.engine.post("u", "f05", "TRANSFER", effective_at=TS, amount=200000, account="bca", target="gopay", fee=2500)
        self.engine.post("u", "f08", "BANK_FEE", effective_at=TS, amount=500000, account="bca")  # Op 397.5k -> 0, D -102.5k
        snap = self.engine.snapshot("u")
        self.assertEqual(snap["unfunded_deficit"], -102500)
        self.assertEqual(snap["pockets"]["vault"], 1000000)  # Vault preserved untouched

        # F07 explicit recovery from unallocated
        self.engine.post("u", "f07", "RECOVER_DEFICIT", effective_at=TS, amount=102500, source="unallocated", approved=True)
        snap = self.engine.snapshot("u")
        self.assertEqual(snap["unfunded_deficit"], 0)
        self.assertEqual(snap["liquid"], sum(snap["pockets"].values()) + snap["unfunded_deficit"])

        # F12 PayLater accrual + F13 PayLater payment (with sufficient bills)
        self.engine.post("u", "f06_bills", "REALLOCATE", effective_at=TS, amount=500000, source="unallocated", target="bills")
        self.engine.post("u", "f12", "PAYLATER_ACCRUAL", effective_at=TS, amount=400000, account="paylater")
        self.engine.post(
            "u", "f13", "PAYLATER_PAYMENT", effective_at=TS, amount=400000, account="bca", liability="paylater", interest=20000, approved=True
        )

        # F18 Asset purchase + F19 known valuation
        self.engine.post(
            "u", "f18", "ASSET_PURCHASE", effective_at=TS, amount=1000000, account="bca", asset="g1", asset_type="GOLD", quantity="2.5"
        )
        self.engine.post("u", "f19", "ASSET_VALUATION", effective_at=TS, amount=1150000, asset="g1")

        # F21 Receivable originate + F22 repay + F23 full write-off
        self.engine.post("u", "f06_op2", "REALLOCATE", effective_at=TS, amount=500000, source="unallocated", target="operational")
        self.engine.post(
            "u", "f21", "RECEIVABLE_ORIGINATE", effective_at=TS, amount=300000, account="bca", pocket="operational", receivable="r1"
        )
        self.engine.post("u", "f22", "RECEIVABLE_REPAY", effective_at=TS, amount=100000, account="bca", receivable="r1")
        self.engine.post("u", "f23", "RECEIVABLE_WRITEOFF", effective_at=TS, amount=200000, receivable="r1")

        # Verify global balanced ledger & liquidity conservation across entire run.
        for row in self.engine.db.execute(
            "SELECT transaction_id, SUM(CASE direction WHEN 'DEBIT' THEN amount_minor ELSE -amount_minor END) AS net "
            "FROM ledger_postings WHERE owner_scope_id='u' GROUP BY transaction_id"
        ):
            self.assertEqual(row["net"], 0)
        final = self.engine.snapshot("u")
        self.assertEqual(final["liquid"], sum(final["pockets"].values()) + final["unfunded_deficit"])
        self.assertEqual(final["liquid"], 1777500)
        self.assertEqual(
            final["net_worth"],
            3000000 + 1000000 - 100000 - 2500 - 500000 - 400000 - 20000 + 150000 - 200000,
        )
        self.assertEqual(final["receivables"]["r1"]["status"], "WRITTEN_OFF")
        self.assertEqual(final["assets"]["g1"]["current_valuation_minor"], 1150000)

        # Cross-currency non-IDR rejected in setup, bool/float/overflow rejected in money().
        with self.assertRaises(DomainError):
            self.engine.setup("usd_scope", "2026-11-01", "2026-12-01", currency="USD")
        for bad in (True, False, 1.25, 2**63, 0, -1):
            with self.assertRaises(DomainError):
                self.engine.post("u", f"bad-{repr(bad)}", "EXPENSE", effective_at=TS, amount=bad, account="bca", pocket="operational")
