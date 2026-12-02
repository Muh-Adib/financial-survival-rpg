import unittest
import sqlite3
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from financial_survival import Engine, DomainError
T='2026-11-30T10:00:00+07:00'
class AssetTests(unittest.TestCase):
    def setUp(self):
        self.e=Engine(':memory:'); self.e.setup('u','2026-11-01','2026-12-01'); self.e.add_account('u','bank')
        self.post('open','OPENING',3000000,account='bank'); self.post('fund','REALLOCATE',2000000,source='unallocated',target='investment'); self.post('vault','REALLOCATE',1000000,source='unallocated',target='vault')
    def tearDown(self): self.e.close()
    def post(self,key,kind,amount,**kw): return self.e.post('u',key,kind,effective_at=T,amount=amount,**kw)
    def buy(self): return self.post('buy','ASSET_PURCHASE',2000000,account='bank',asset='gold',asset_type='GOLD',quantity='2.12345678')
    def test_purchase_and_valuation(self):
        self.buy(); s=self.e.snapshot('u'); self.assertEqual(s['net_worth'],3000000); self.assertEqual(s['pockets']['investment'],0)
        self.post('value','ASSET_VALUATION',2250000,asset='gold'); s=self.e.snapshot('u'); a=s['assets']['gold']; self.assertEqual((s['net_worth'],a['acquisition_cost_minor'],a['current_valuation_minor'],a['unrealized_gain_minor']),(3250000,2000000,2250000,250000)); self.assertEqual(a['valuation_updated_at'],T); self.assertEqual(s['pockets']['vault'],1000000)
    def test_retry_and_zero_value(self):
        self.assertEqual(self.buy(),self.buy()); self.post('zero','ASSET_VALUATION',0,asset='gold'); self.assertEqual(self.e.snapshot('u')['net_worth'],1000000)
    def test_scope_and_precision(self):
        self.buy(); self.e.setup('v','2026-11-01','2026-12-01')
        with self.assertRaises(DomainError): self.e.post('v','bad','ASSET_VALUATION',effective_at=T,amount=1,asset='gold')
        for q in ['0','1.123456789',1.2,'NaN']:
            with self.assertRaises(DomainError): self.post('bad','ASSET_PURCHASE',1,account='bank',asset='other',asset_type='GOLD',quantity=q)
        with self.assertRaises(DomainError): self.post('bad','ASSET_PURCHASE',1,account='bank',asset='other',asset_type='GOLD',quantity='1')

    def test_atomic_purchase_rollback(self):
        before = self.e.snapshot('u')
        self.e.db.execute("CREATE TEMP TRIGGER fail_asset BEFORE INSERT ON pocket_postings BEGIN SELECT RAISE(ABORT,'injected'); END")
        with self.assertRaises(sqlite3.IntegrityError):
            self.buy()
        self.assertEqual(self.e.snapshot('u'), before)
        self.assertEqual(self.e.db.execute("SELECT COUNT(*) FROM transactions WHERE idempotency_key='buy'").fetchone()[0], 0)
        self.e.db.execute('DROP TRIGGER fail_asset')
        self.buy()
        self.assertEqual(self.e.snapshot('u')['net_worth'], 3000000)

    def test_valuation_order_and_immutable_history(self):
        self.buy()
        before = self.e.snapshot('u')
        tx = self.e.post('u','new','ASSET_VALUATION',effective_at='2026-11-30T11:00:00+07:00',amount=2250000,asset='gold')
        after = self.e.snapshot('u')
        self.assertEqual(after['accounts'], before['accounts'])
        self.assertEqual(after['pockets'], before['pockets'])
        self.assertEqual(self.e.db.execute('SELECT COUNT(*) FROM ledger_postings WHERE transaction_id=?',(tx,)).fetchone()[0], 0)
        with self.assertRaises(DomainError):
            self.post('stale','ASSET_VALUATION',1000000,asset='gold')
        for sql in ["UPDATE asset_holdings SET quantity='3'", 'DELETE FROM asset_holdings', "UPDATE transactions SET request_json='[]' WHERE tx_type='ASSET_VALUATION'"]:
            with self.assertRaises(sqlite3.IntegrityError):
                self.e.db.execute(sql)
        self.assertEqual(self.e.snapshot('u'), after)

    def test_purchase_journal_and_hp(self):
        hp = self.e.hp('u','2026-11-30')
        tx = self.buy()
        rows = self.e.db.execute('SELECT account_ref_id,direction,amount_minor FROM ledger_postings WHERE transaction_id=?',(tx,)).fetchall()
        self.assertEqual({tuple(r) for r in rows}, {('@ASSET:gold','DEBIT',2000000),('bank','CREDIT',2000000)})
        self.assertEqual(self.e.hp('u','2026-11-30'), hp)
        self.assertNotIn('@ASSET:gold', self.e.snapshot('u')['accounts'])

    def test_concurrent_purchases_do_not_overspend(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp)/'assets.sqlite'
            e = Engine(path)
            try:
                e.setup('u','2026-11-01','2026-12-01'); e.add_account('u','bank')
                e.post('u','open','OPENING',effective_at=T,amount=3000000,account='bank')
                e.post('u','fund','REALLOCATE',effective_at=T,amount=2000000,source='unallocated',target='investment')
                e.post('u','shield','REALLOCATE',effective_at=T,amount=1000000,source='unallocated',target='vault')
                def worker(i):
                    worker_engine = Engine(path)
                    try:
                        worker_engine.post('u',f'buy-{i}','ASSET_PURCHASE',effective_at=T,amount=1500000,account='bank',asset=f'gold-{i}',asset_type='GOLD',quantity='1')
                        return True
                    except DomainError:
                        return False
                    finally:
                        worker_engine.close()
                with ThreadPoolExecutor(max_workers=2) as pool:
                    results = list(pool.map(worker,[1,2]))
                self.assertEqual(sum(results),1)
                s = e.snapshot('u')
                self.assertEqual((s['pockets']['investment'],s['pockets']['vault'],s['liquid'],s['net_worth']), (500000,1000000,1500000,3000000))
                self.assertEqual(len(s['assets']),1)
            finally:
                e.close()
