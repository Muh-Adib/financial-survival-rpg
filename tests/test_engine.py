import sqlite3
import tempfile
import unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from financial_survival import Engine, DomainError

T='2026-11-30T10:00:00+07:00'

class EngineTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory(); self.path=Path(self.tmp.name)/'test.sqlite'; self.e=Engine(self.path)
        self.e.setup('u','2026-11-01','2026-12-01'); self.e.add_account('u','bca'); self.e.add_account('u','gopay','EWALLET'); self.e.add_account('u','cc','CREDIT_CARD'); self.e.add_account('u','paylater','PAYLATER')
    def tearDown(self):
        self.e.close(); self.tmp.cleanup()
    def post(self,k,t,amount,**kw): return self.e.post('u',k,t,effective_at=T,amount=amount,**kw)
    def fund(self,n,**pockets):
        self.post('open','OPENING',n,account='bca')
        for p,v in pockets.items(): self.post('allocate-'+p,'REALLOCATE',v,source='unallocated',target=p)
    def test_pooled_liquidity(self):
        self.fund(1500000,operational=1000000,vault=500000)
        self.post('move','TRANSFER',500000,account='bca',target='gopay')
        self.post('food','EXPENSE',400000,account='gopay',pocket='operational')
        s=self.e.snapshot('u'); self.assertEqual(s['accounts']['gopay'],100000); self.assertEqual(s['pockets']['operational'],600000); self.assertEqual(s['pockets']['vault'],500000); self.assertEqual(s['net_worth'],1100000)
    def test_transfer_fee(self):
        self.fund(1000000,operational=1000000)
        self.post('move','TRANSFER',200000,account='bca',target='gopay',fee=2500)
        s=self.e.snapshot('u'); self.assertEqual(s['accounts']['bca'],797500); self.assertEqual(s['accounts']['gopay'],200000); self.assertEqual(s['pockets']['operational'],997500)
    def test_cc_overbudget_and_settlement(self):
        self.fund(5000000,operational=50000,bills=1950000,vault=3000000)
        self.post('charge','CC_CHARGE',200000,account='cc',pocket='operational')
        s=self.e.snapshot('u'); self.assertEqual(s['unfunded_cc_debt'],150000); self.assertEqual(s['pockets']['cc-reserve'],50000); self.assertEqual(s['unfunded_deficit'],0); self.assertEqual(s['net_worth'],4800000)
        self.post('settle','CC_SETTLEMENT',200000,account='bca',credit_card='cc')
        s=self.e.snapshot('u'); self.assertEqual(s['unfunded_deficit'],-150000); self.assertEqual(s['unfunded_cc_debt'],0); self.assertEqual(s['pockets']['vault'],3000000); self.assertEqual(s['pockets']['bills'],1950000); self.assertEqual(s['pockets']['operational'],0); self.assertEqual(s['net_worth'],4800000)
        self.assertEqual(self.e.db.execute('SELECT COUNT(*) FROM recovery_events').fetchone()[0],2)
        self.post('payday','PAYDAY',5000000,account='bca',recover_deficit=True)
        self.assertEqual(self.e.snapshot('u')['unfunded_deficit'],0); self.assertEqual(self.e.allocation('u','unallocated'),4850000)
    def test_cc_funded(self):
        self.fund(500000,operational=500000)
        self.post('charge','CC_CHARGE',100000,account='cc',pocket='operational'); self.post('settle','CC_SETTLEMENT',100000,account='bca',credit_card='cc')
        self.assertEqual(self.e.hp('u','2026-11-30')['remaining_hp'],400000); self.assertEqual(self.e.snapshot('u')['unfunded_deficit'],0)
    def test_friction_deficit(self):
        self.fund(200000,operational=5000,vault=195000)
        self.post('fee','BANK_FEE',15000,account='bca'); self.assertEqual(self.e.snapshot('u')['unfunded_deficit'],-10000); self.assertEqual(self.e.allocation('u','vault'),195000)
    def test_paylater(self):
        self.fund(500000,bills=500000)
        self.post('loan','PAYLATER_ACCRUAL',1200000,account='paylater'); self.post('pay','PAYLATER_PAYMENT',400000,account='bca',liability='paylater',interest=20000,approved=True)
        self.assertEqual(self.e.snapshot('u')['liabilities'],800000); self.assertEqual(self.e.snapshot('u')['net_worth'],-720000)
    def test_idempotency_conflict(self):
        self.fund(1000,operational=1000)
        a=self.post('food','EXPENSE',100,account='bca',pocket='operational'); b=self.post('food','EXPENSE',100,account='bca',pocket='operational'); self.assertEqual(a,b)
        with self.assertRaises(DomainError): self.post('food','EXPENSE',200,account='bca',pocket='operational')
        self.assertEqual(self.e.balance('u','bca'),900)
    def test_protection_and_rollback(self):
        self.fund(1000,vault=1000)
        with self.assertRaises(DomainError): self.post('raid','REALLOCATE',100,source='vault',target='operational')
        self.assertEqual(self.e.allocation('u','vault'),1000)
        with self.assertRaises(DomainError): self.post('bad','EXPENSE',1.5,account='bca',pocket='vault',approved=True)
        with self.assertRaises(DomainError): self.post('bad','REALLOCATE',100,source='vault',target='@UNFUNDED_DEFICIT',approved=True)
    def test_owner_isolation(self):
        self.e.setup('other','2026-11-01','2026-12-01'); self.e.add_account('other','private')
        with self.assertRaises(DomainError): self.post('wrong','OPENING',100,account='private')
        self.assertEqual(self.e.snapshot('other')['liquid'],0)
    def test_append_only(self):
        self.fund(100)
        for table in ['transactions','ledger_postings','pocket_postings']:
            with self.assertRaises(sqlite3.IntegrityError): self.e.db.execute('DELETE FROM '+table)
    def test_concurrency(self):
        self.fund(500000,operational=100000)
        def worker(i):
            e=Engine(self.path)
            try:
                e.post('u','concurrent-'+str(i),'EXPENSE',effective_at=T,amount=80000,account='bca',pocket='operational'); return True
            except DomainError: return False
            finally: e.close()
        with ThreadPoolExecutor(max_workers=2) as pool: results=list(pool.map(worker,[1,2]))
        self.assertEqual(sum(results),1); self.assertEqual(self.e.allocation('u','operational'),20000)
    def test_hp(self):
        self.fund(100000,operational=100000)
        self.assertEqual(self.e.hp('u','2026-11-21',pending_holds=10000)['daily_limit'],9000)
        self.assertEqual(self.e.hp('u','2026-12-02',fixed_daily_allowance=10000,today_spending=12000)['daily_variance'],-2000)

    def test_journal_rejects_foreign_references_and_currency(self):
        self.e.setup('other','2026-11-01','2026-12-01')
        self.e.add_account('other','private')
        self.e.db.execute("INSERT INTO virtual_pockets VALUES('other','private-pocket','OPERATIONAL')")
        tx=self.post('opening','OPENING',100,account='bca')
        for ref,currency in [('private','IDR'),('bca','USD')]:
            with self.assertRaises(sqlite3.IntegrityError):
                self.e.db.execute("INSERT INTO ledger_postings VALUES(?,?,?,?,?,?,?,?)",('u',tx,99,'FINANCIAL_ACCOUNT',ref,'DEBIT',1,currency))
        with self.assertRaises(sqlite3.IntegrityError):
            self.e.db.execute("INSERT INTO pocket_postings VALUES(?,?,?,?,?)",('u',tx,99,'private-pocket',1))

    def test_closed_cycle_rejects_late_journal_insert(self):
        tx=self.post('opening','OPENING',100,account='bca')
        self.e.db.execute("UPDATE financial_cycles SET status='CLOSED' WHERE owner_scope_id='u'")
        with self.assertRaises(sqlite3.IntegrityError):
            self.e.db.execute("INSERT INTO ledger_postings VALUES(?,?,?,?,?,?,?,?)",('u',tx,99,'FINANCIAL_ACCOUNT','bca','DEBIT',1,'IDR'))
        with self.assertRaises(sqlite3.IntegrityError):
            self.e.db.execute("INSERT INTO pocket_postings VALUES(?,?,?,?,?)",('u',tx,99,'unallocated',1))

    def test_failed_post_rolls_back_all_journals(self):
        self.fund(1000,operational=1000)
        before=self.e.snapshot('u')
        self.e.db.execute("CREATE TEMP TRIGGER fail_pocket BEFORE INSERT ON pocket_postings BEGIN SELECT RAISE(ABORT,'injected failure'); END")
        with self.assertRaises(sqlite3.IntegrityError):
            self.post('retry','EXPENSE',100,account='bca',pocket='operational')
        self.assertEqual(self.e.snapshot('u'),before)
        self.assertEqual(self.e.db.execute("SELECT COUNT(*) FROM transactions WHERE idempotency_key='retry'").fetchone()[0],0)
        self.e.db.execute("DROP TRIGGER fail_pocket")
        self.post('retry','EXPENSE',100,account='bca',pocket='operational')
        self.assertEqual(self.e.balance('u','bca'),900)

    def test_scope_local_idempotency_and_invalid_timestamp(self):
        self.e.setup('other','2026-11-01','2026-12-01')
        self.e.add_account('other','bca')
        first=self.post('same','OPENING',100,account='bca')
        second=self.e.post('other','same','OPENING',effective_at=T,amount=200,account='bca')
        self.assertNotEqual(first,second)
        for timestamp in ['2026-11-30','2026-11-30T10:00:00','invalid']:
            with self.assertRaises(DomainError):
                self.e.post('u','bad','INCOME',effective_at=timestamp,amount=1,account='bca')
        self.assertEqual(self.e.balance('u','bca'),100)
        self.assertEqual(self.e.balance('other','bca'),200)
