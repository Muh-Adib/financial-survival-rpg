import sqlite3
import unittest
from financial_survival import Engine, DomainError

T = '2026-11-30T10:00:00+07:00'


class ReceivableTests(unittest.TestCase):
    def setUp(self):
        self.e = Engine(':memory:')
        self.e.setup('u', '2026-11-01', '2026-12-01')
        self.e.add_account('u', 'bank')
        self.post('open', 'OPENING', 1000000, account='bank')
        self.post('ops', 'REALLOCATE', 600000, source='unallocated', target='operational')
        self.post('shield', 'REALLOCATE', 400000, source='unallocated', target='vault')

    def tearDown(self):
        self.e.close()

    def post(self, key, kind, amount, **kwargs):
        return self.e.post('u', key, kind, effective_at=T, amount=amount, **kwargs)

    def lend(self):
        return self.post('lend', 'RECEIVABLE_ORIGINATE', 500000, account='bank',
                         pocket='operational', receivable='r1')

    def test_prd_lend_repay_writeoff(self):
        self.lend()
        s = self.e.snapshot('u')
        self.assertEqual((s['liquid'], s['receivables']['r1']['remaining_minor'], s['net_worth']), (500000, 500000, 1000000))
        self.assertEqual(s['pockets']['operational'], 100000)
        self.post('repay', 'RECEIVABLE_REPAY', 300000, account='bank', receivable='r1')
        s = self.e.snapshot('u')
        self.assertEqual((s['liquid'], s['receivables']['r1']['remaining_minor'], s['net_worth']), (800000, 200000, 1000000))
        self.assertEqual(s['pockets']['operational'], 400000)
        before = self.e.hp('u', '2026-11-30')
        tx = self.post('loss', 'RECEIVABLE_WRITEOFF', 200000, receivable='r1')
        s = self.e.snapshot('u')
        self.assertEqual((s['liquid'], s['receivables']['r1']['remaining_minor'], s['net_worth']), (800000, 0, 800000))
        self.assertEqual(s['receivables']['r1']['status'], 'WRITTEN_OFF')
        self.assertEqual(s['pockets']['vault'], 400000)
        self.assertEqual(self.e.hp('u', '2026-11-30'), before)
        self.assertEqual(self.e.db.execute('SELECT COUNT(*) FROM pocket_postings WHERE transaction_id=?', (tx,)).fetchone()[0], 0)

    def test_full_repayment_and_retry(self):
        first = self.lend()
        self.assertEqual(first, self.lend())
        tx = self.post('pay', 'RECEIVABLE_REPAY', 500000, account='bank', receivable='r1')
        self.assertEqual(tx, self.post('pay', 'RECEIVABLE_REPAY', 500000, account='bank', receivable='r1'))
        s = self.e.snapshot('u')
        self.assertEqual(s['receivables']['r1']['status'], 'PAID')
        self.assertEqual(s['net_worth'], 1000000)
        self.assertEqual(s['pockets']['operational'], 600000)
        with self.assertRaises(DomainError):
            self.post('extra', 'RECEIVABLE_REPAY', 1, account='bank', receivable='r1')

    def test_overpayment_duplicate_and_partial_writeoff_rejected(self):
        self.lend()
        before = self.e.snapshot('u')
        for key, kind, amount, kw in [
            ('dup', 'RECEIVABLE_ORIGINATE', 1, dict(account='bank', pocket='operational', receivable='r1')),
            ('over', 'RECEIVABLE_REPAY', 500001, dict(account='bank', receivable='r1')),
            ('partial', 'RECEIVABLE_WRITEOFF', 1, dict(receivable='r1')),
        ]:
            with self.assertRaises(DomainError):
                self.post(key, kind, amount, **kw)
            self.assertEqual(self.e.snapshot('u'), before)

    def test_scope_and_protected_funds(self):
        self.e.setup('other', '2026-11-01', '2026-12-01')
        self.e.add_account('other', 'bank')
        self.lend()
        with self.assertRaises(DomainError):
            self.e.post('other', 'foreign', 'RECEIVABLE_WRITEOFF', effective_at=T, amount=500000, receivable='r1')
        with self.assertRaises(DomainError):
            self.post('raid', 'RECEIVABLE_ORIGINATE', 1, account='bank', pocket='vault', receivable='r2')
        with self.assertRaises(DomainError):
            self.post('short', 'RECEIVABLE_ORIGINATE', 100001, account='bank', pocket='operational', receivable='r2')
        self.assertEqual(self.e.snapshot('u')['pockets']['vault'], 400000)

    def test_atomic_origination_rollback(self):
        before = self.e.snapshot('u')
        self.e.db.execute("CREATE TEMP TRIGGER fail_receivable BEFORE INSERT ON pocket_postings BEGIN SELECT RAISE(ABORT,'injected'); END")
        with self.assertRaises(sqlite3.IntegrityError):
            self.lend()
        self.assertEqual(self.e.snapshot('u'), before)
        self.e.db.execute('DROP TRIGGER fail_receivable')
        self.lend()
        self.assertEqual(self.e.snapshot('u')['receivables']['r1']['remaining_minor'], 500000)

    def test_metadata_append_only(self):
        self.lend()
        for sql in ['DELETE FROM receivables', "UPDATE receivables SET principal_minor=1"]:
            with self.assertRaises(sqlite3.IntegrityError):
                self.e.db.execute(sql)
