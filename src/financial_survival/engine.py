from contextlib import contextmanager
from datetime import datetime, date, timezone
from pathlib import Path
import json
import re
import sqlite3
import uuid


class DomainError(ValueError):
    pass


DEFICIT = '@UNFUNDED_DEFICIT'
PROTECTED = {'VAULT', 'BILLS'}
MAX = 2**63 - 1


def require(ok, message):
    if not ok:
        raise DomainError(message)


def money(n, *, zero=False):
    require(type(n) is int and (0 if zero else 1) <= n <= MAX, 'invalid integer minor units')
    return n


def now():
    return datetime.now(timezone.utc).isoformat()


class Engine:
    """Trusted local domain API, not an authentication boundary.

    Every financial write uses BEGIN IMMEDIATE; balances are ledger projections.
    One connection per invocation/thread. No arbitrary journal endpoint.
    """
    def __init__(self, path):
        self.db = sqlite3.connect(path, isolation_level=None, timeout=10)
        self.db.row_factory = sqlite3.Row
        self.db.executescript(Path(__file__).with_name('schema.sql').read_text())

    def close(self):
        self.db.close()

    @contextmanager
    def atomic(self):
        self.db.execute('BEGIN IMMEDIATE')
        try:
            yield
            self.db.commit()
        except BaseException:
            self.db.rollback()
            raise

    def one(self, sql, params=()):
        row = self.db.execute(sql, params).fetchone()
        require(row is not None, 'unknown or out-of-scope reference')
        return row

    def setup(self, scope, start, end, *, currency='IDR', cycle_type='ANCHOR_PAYDAY'):
        require(date.fromisoformat(start) < date.fromisoformat(end), 'invalid cycle dates')
        require(currency == 'IDR', 'bootstrap supports IDR only')
        with self.atomic():
            self.db.execute('INSERT INTO owner_scopes(id,owner_type,base_currency,default_friction_pocket_id) VALUES(?,?,?,?)', (scope,'USER',currency,'operational'))
            for id_, kind in [('operational','OPERATIONAL'),('bills','BILLS'),('vault','VAULT'),('investment','INVESTMENT'),('unallocated','UNALLOCATED'),('cc-reserve','CC_PAYMENT_RESERVE')]:
                self.db.execute('INSERT INTO virtual_pockets VALUES(?,?,?)',(scope,id_,kind))
            self.db.execute('INSERT INTO financial_cycles VALUES(?,?,?,?,?,?,NULL)',(scope,str(uuid.uuid4()),cycle_type,'ACTIVE',start,end))

    def add_account(self, scope, account, subtype='BANK'):
        classes={'BANK':'ON_BUDGET_LIQUID','EWALLET':'ON_BUDGET_LIQUID','CASH':'ON_BUDGET_LIQUID','CREDIT_CARD':'LIABILITY','PAYLATER':'LIABILITY','LOAN':'LIABILITY'}
        require(subtype in classes,'unsupported account subtype')
        with self.atomic():
            currency=self.one('SELECT base_currency FROM owner_scopes WHERE id=?',(scope,))[0]
            self.db.execute('INSERT INTO financial_accounts VALUES(?,?,?,?,?)',(scope,account,classes[subtype],subtype,currency))

    def set_payday_recovery_opt_in(self,s,enabled):
        require(type(enabled) is bool,'boolean consent required')
        with self.atomic():
            self.one('SELECT id FROM owner_scopes WHERE id=?',(s,))
            self.db.execute('UPDATE owner_scopes SET payday_deficit_recovery_opt_in=? WHERE id=?',(int(enabled),s))

    def account(self,s,a):
        return self.one('SELECT * FROM financial_accounts WHERE owner_scope_id=? AND id=?',(s,a))

    def pocket(self,s,p):
        return self.one('SELECT * FROM virtual_pockets WHERE owner_scope_id=? AND id=?',(s,p))['pocket_type']

    def balance(self,s,a):
        row=self.account(s,a)
        value=self.db.execute("SELECT COALESCE(SUM(CASE direction WHEN 'DEBIT' THEN amount_minor ELSE -amount_minor END),0) FROM ledger_postings WHERE owner_scope_id=? AND account_ref_type='FINANCIAL_ACCOUNT' AND account_ref_id=?",(s,a)).fetchone()[0]
        return -value if row['account_class']=='LIABILITY' else value

    def allocation(self,s,p):
        if p != DEFICIT: self.pocket(s,p)
        return self.db.execute('SELECT COALESCE(SUM(delta_minor),0) FROM pocket_postings WHERE owner_scope_id=? AND target_id=?',(s,p)).fetchone()[0]

    def cycle(self,s):
        return self.one("SELECT * FROM financial_cycles WHERE owner_scope_id=? AND status IN ('ACTIVE','OVERTIME')",(s,))

    def snapshot(self,s):
        # Use one stable read snapshot, including when called outside posting.
        if self.db.in_transaction:
            return self._snapshot(s)
        self.db.execute('BEGIN')
        try:
            result=self._snapshot(s)
            self.db.commit()
            return result
        except BaseException:
            self.db.rollback()
            raise

    def _snapshot(self,s):
        self.one('SELECT id FROM owner_scopes WHERE id=?',(s,))
        accounts={r['id']:self.balance(s,r['id']) for r in self.db.execute('SELECT id FROM financial_accounts WHERE owner_scope_id=?',(s,))}
        pockets={r['id']:self.allocation(s,r['id']) for r in self.db.execute('SELECT id FROM virtual_pockets WHERE owner_scope_id=?',(s,))}
        liquid=sum(v for a,v in accounts.items() if self.account(s,a)['account_class']=='ON_BUDGET_LIQUID')
        liabilities=sum(v for a,v in accounts.items() if self.account(s,a)['account_class']=='LIABILITY')
        cc=sum(v for a,v in accounts.items() if self.account(s,a)['account_subtype']=='CREDIT_CARD')
        receivables={r['id']:self._receivable_view(s,r) for r in self.db.execute('SELECT * FROM receivables WHERE owner_scope_id=?',(s,))}
        receivable_total=sum(r['remaining_minor'] for r in receivables.values())
        # Linked receivable accounts are internal ledger refs, not physical accounts.
        for r in receivables.values():
            accounts.pop(r['linked_account_id'])
        assets={r['id']:self._asset_view(s,r) for r in self.db.execute('SELECT * FROM asset_holdings WHERE owner_scope_id=?',(s,))}
        for a in assets.values(): accounts.pop(a['linked_account_id'])
        return dict(assets=assets,accounts=accounts,pockets=pockets,liquid=liquid,unfunded_deficit=self.allocation(s,DEFICIT),liabilities=liabilities,unfunded_cc_debt=max(cc-pockets['cc-reserve'],0),receivables=receivables,net_worth=liquid+receivable_total+sum(a['current_valuation_minor'] for a in assets.values())-liabilities)

    def _asset_view(self,s,r):
        cost=self.balance(s,r['linked_account_id'])
        latest=self.db.execute("SELECT request_json,effective_at FROM transactions WHERE owner_scope_id=? AND tx_type='ASSET_VALUATION' AND json_extract(request_json,'$[2].asset')=? ORDER BY rowid DESC LIMIT 1",(s,r['id'])).fetchone()
        value=json.loads(latest['request_json'])[2]['amount'] if latest else cost
        return dict(linked_account_id=r['linked_account_id'],asset_type=r['asset_type'],quantity=r['quantity'],acquisition_cost_minor=cost,current_valuation_minor=value,valuation_updated_at=latest['effective_at'] if latest else r['acquired_at'],unrealized_gain_minor=value-cost)

    def _receivable_view(self,s,r):
        remaining=self.balance(s,r['linked_account_id'])
        require(0<=remaining<=r['principal_minor'],'invalid receivable balance')
        written_off=self.db.execute("SELECT 1 FROM ledger_postings l JOIN transactions t ON t.owner_scope_id=l.owner_scope_id AND t.id=l.transaction_id WHERE l.owner_scope_id=? AND l.account_ref_type='FINANCIAL_ACCOUNT' AND l.account_ref_id=? AND t.tx_type='RECEIVABLE_WRITEOFF' LIMIT 1",(s,r['linked_account_id'])).fetchone()
        status='ACTIVE' if remaining else ('WRITTEN_OFF' if written_off else 'PAID')
        return dict(principal_minor=r['principal_minor'],remaining_minor=remaining,status=status,linked_account_id=r['linked_account_id'],source_pocket_id=r['source_pocket_id'])

    def hp(self,s,as_of,*,pending_holds=0, fixed_daily_allowance=None,today_spending=0):
        money(pending_holds,zero=True); money(today_spending,zero=True)
        cycle=self.cycle(s)
        remaining=sum(self.allocation(s,r[0]) for r in self.db.execute("SELECT id FROM virtual_pockets WHERE owner_scope_id=? AND pocket_type='OPERATIONAL'",(s,)))-pending_holds
        days=max((date.fromisoformat(cycle['target_end_date'])-date.fromisoformat(as_of)).days,1)
        result={'remaining_hp':remaining,'daily_limit':max(remaining,0)//days,'remaining_days':days}
        if fixed_daily_allowance is not None:
            money(fixed_daily_allowance,zero=True)
            result.update(daily_quota=fixed_daily_allowance,daily_variance=fixed_daily_allowance-today_spending)
        return result

    def _liquid(self,s,a):
        require(self.account(s,a)['account_class']=='ON_BUDGET_LIQUID','not liquid account')

    def _source(self,s,p,amount,approved=False):
        kind=self.pocket(s,p)
        require(kind!='CC_PAYMENT_RESERVE','reserve restricted to settlement')
        require(kind not in PROTECTED or approved is True,'protected pocket needs explicit approval')
        require(self.allocation(s,p)>=amount,'insufficient allocation')

    def post(self,s,key,kind,*,effective_at,**data):
        require(isinstance(key,str) and bool(key.strip()),'idempotency key required')
        try:
            timestamp=datetime.fromisoformat(effective_at)
            require(timestamp.utcoffset() is not None,'timezone required')
        except (ValueError,TypeError) as exc:
            raise DomainError('invalid effective_at') from exc
        request=json.dumps([kind,effective_at,data],sort_keys=True,separators=(',',':'),allow_nan=False)
        with self.atomic():
            prior=self.db.execute('SELECT id,request_json FROM transactions WHERE owner_scope_id=? AND idempotency_key=?',(s,key)).fetchone()
            if prior:
                require(prior['request_json']==request,'idempotency payload conflict')
                return prior['id']
            cycle=self.cycle(s)
            currency=self.one('SELECT base_currency FROM owner_scopes WHERE id=?',(s,))[0]
            n=money(data['amount'],zero=kind=='ASSET_VALUATION'); j=[]; p=[]; events=[]; damage='NONE'
            def leg(t,a,d,v):
                if v: j.append((t,a,d,money(v)))
            def fa(a,d,v):
                self.account(s,a); leg('FINANCIAL_ACCOUNT',a,d,v)
            def alloc(a,v):
                if a != DEFICIT: self.pocket(s,a)
                if v: p.append((a,v))
            def deficit(v):
                if v:
                    alloc(DEFICIT,-v); events.append(('LIQUIDITY_ALLOCATION_DEFICIT',v))
            if kind in ('OPENING','INCOME','PAYDAY'):
                a=data['account']; self._liquid(s,a); fa(a,'DEBIT',n)
                leg('EQUITY' if kind=='OPENING' else 'INCOME',kind,'CREDIT',n)
                recover=0
                if kind=='PAYDAY' and (data.get('recover_deficit') is True or self.one('SELECT payday_deficit_recovery_opt_in FROM owner_scopes WHERE id=?',(s,))[0]):
                    recover=min(n,-self.allocation(s,DEFICIT)); alloc(DEFICIT,recover)
                alloc('unallocated',n-recover)
            elif kind=='EXPENSE':
                a=data['account']; b=data['pocket']; self._liquid(s,a); self._source(s,b,n,data.get('approved'))
                leg('EXPENSE',data.get('category','general'),'DEBIT',n); fa(a,'CREDIT',n); alloc(b,-n)
                damage='NORMAL_NEEDS' if self.pocket(s,b)=='OPERATIONAL' else 'NONE'
            elif kind=='REALLOCATE':
                a=data['source']; b=data['target']; require(a!=b,'same pocket'); self.pocket(s,b); self._source(s,a,n,data.get('approved')); alloc(a,-n); alloc(b,n)
            elif kind=='RECOVER_DEFICIT':
                require(data.get('approved') is True,'explicit approval required'); a=data['source']; self._source(s,a,n,True)
                require(n<=-self.allocation(s,DEFICIT),'recovery exceeds deficit'); alloc(a,-n); alloc(DEFICIT,n)
            elif kind in ('TRANSFER','BANK_FEE'):
                a=data['account']; self._liquid(s,a); fee=n if kind=='BANK_FEE' else money(data.get('fee',0),zero=True)
                if kind=='TRANSFER':
                    b=data['target']; require(a!=b,'same account'); self._liquid(s,b); fa(b,'DEBIT',n); fa(a,'CREDIT',n)
                if fee:
                    leg('EXPENSE','friction','DEBIT',fee); fa(a,'CREDIT',fee)
                    b=self.one('SELECT default_friction_pocket_id FROM owner_scopes WHERE id=?',(s,))[0]; require(self.pocket(s,b) not in PROTECTED|{'CC_PAYMENT_RESERVE'},'unsafe friction pocket')
                    funded=min(fee,self.allocation(s,b)); alloc(b,-funded); deficit(fee-funded); damage='FRICTION_DECAY'
            elif kind=='CC_CHARGE':
                a=data['account']; b=data['pocket']; require(self.account(s,a)['account_subtype']=='CREDIT_CARD','not credit card')
                require(self.pocket(s,b)=='OPERATIONAL','bootstrap CC source must be operational')
                leg('EXPENSE',data.get('category','general'),'DEBIT',n); fa(a,'CREDIT',n)
                funded=min(n,self.allocation(s,b)); alloc(b,-funded); alloc('cc-reserve',funded); damage='NORMAL_NEEDS'
                if funded<n or self.allocation(s,b)==funded: events.append(('OPERATIONAL_HP_DEPLETED',n-funded or funded))
            elif kind=='CC_SETTLEMENT':
                a=data['account']; b=data['credit_card']; self._liquid(s,a); require(self.account(s,b)['account_subtype']=='CREDIT_CARD','not credit card')
                require(n<=self.balance(s,b),'settlement exceeds debt'); fa(b,'DEBIT',n); fa(a,'CREDIT',n)
                funded=min(n,self.allocation(s,'cc-reserve')); alloc('cc-reserve',-funded); deficit(n-funded)
            elif kind=='ASSET_PURCHASE':
                a=data['account']; rid=data['asset']; q=data['quantity']; typ=data['asset_type']
                require(isinstance(rid,str) and bool(rid.strip()),'asset id required')
                require(isinstance(q,str) and re.fullmatch(r'[0-9]{1,12}(?:\.[0-9]{1,8})?',q) and any(c in '123456789' for c in q),'invalid decimal quantity')
                require(typ in ('GOLD','STOCK','MUTUAL_FUND','DEPOSITO','PROPERTY','VEHICLE','FX'),'invalid asset type')
                self._liquid(s,a); self._source(s,'investment',n)
                linked='@ASSET:'+rid
                require(not self.db.execute('SELECT 1 FROM financial_accounts WHERE owner_scope_id=? AND id=?',(s,linked)).fetchone(),'asset already exists')
                self.db.execute('INSERT INTO financial_accounts VALUES(?,?,?,?,?)',(s,linked,'OFF_BUDGET','ASSET',currency))
                self.db.execute('INSERT INTO asset_holdings VALUES(?,?,?,?,?,?)',(s,rid,linked,typ,q,effective_at))
                fa(linked,'DEBIT',n); fa(a,'CREDIT',n); alloc('investment',-n)
            elif kind=='ASSET_VALUATION':
                r=self.one('SELECT * FROM asset_holdings WHERE owner_scope_id=? AND id=?',(s,data['asset']))
                require(timestamp>=datetime.fromisoformat(self._asset_view(s,r)['valuation_updated_at']),'valuation predates latest valuation')
            elif kind=='RECEIVABLE_ORIGINATE':
                a=data['account']; b=data['pocket']; rid=data['receivable']
                require(isinstance(rid,str) and bool(rid.strip()),'receivable id required')
                self._liquid(s,a); require(self.pocket(s,b)=='OPERATIONAL','receivable requires operational pocket'); self._source(s,b,n)
                linked='@RECEIVABLE:'+rid
                require(not self.db.execute('SELECT 1 FROM financial_accounts WHERE owner_scope_id=? AND id=?',(s,linked)).fetchone(),'receivable or linked account already exists')
                self.db.execute('INSERT INTO financial_accounts VALUES(?,?,?,?,?)',(s,linked,'OFF_BUDGET','RECEIVABLE',currency))
                self.db.execute('INSERT INTO receivables VALUES(?,?,?,?,?)',(s,rid,linked,b,n))
                fa(linked,'DEBIT',n); fa(a,'CREDIT',n); alloc(b,-n); damage='NORMAL_NEEDS'
            elif kind in ('RECEIVABLE_REPAY','RECEIVABLE_WRITEOFF'):
                r=self.one('SELECT * FROM receivables WHERE owner_scope_id=? AND id=?',(s,data['receivable']))
                linked=r['linked_account_id']; remaining=self.balance(s,linked)
                require(n<=remaining,'amount exceeds outstanding receivable')
                if kind=='RECEIVABLE_REPAY':
                    a=data['account']; self._liquid(s,a); fa(a,'DEBIT',n); alloc(r['source_pocket_id'],n)
                else:
                    require(n==remaining,'write-off must close remaining principal'); leg('EXPENSE','bad_debt','DEBIT',n)
                fa(linked,'CREDIT',n)
            elif kind=='PAYLATER_ACCRUAL':
                a=data['account']; require(self.account(s,a)['account_subtype']=='PAYLATER','not paylater'); leg('EXPENSE',data.get('category','general'),'DEBIT',n); fa(a,'CREDIT',n)
            elif kind=='PAYLATER_PAYMENT':
                a=data['account']; b=data['liability']; self._liquid(s,a); require(self.account(s,b)['account_subtype']=='PAYLATER','not paylater'); require(n<=self.balance(s,b),'payment exceeds debt')
                interest=money(data.get('interest',0),zero=True); self._source(s,'bills',n+interest,data.get('approved')); fa(b,'DEBIT',n); leg('EXPENSE','interest','DEBIT',interest); fa(a,'CREDIT',n+interest); alloc('bills',-n-interest)
            else: raise DomainError('unsupported transaction type')
            require(sum(v if d=='DEBIT' else -v for _,_,d,v in j)==0,'unbalanced journal')
            liquid_delta=sum(v if d=='DEBIT' else -v for t,a,d,v in j if t=='FINANCIAL_ACCOUNT' and self.account(s,a)['account_class']=='ON_BUDGET_LIQUID')
            require(sum(v for _,v in p)==liquid_delta,'unbalanced allocation journal')
            tx=str(uuid.uuid4())
            self.db.execute('INSERT INTO transactions VALUES(?,?,?,?,?,?,?,?,?)',(s,tx,cycle['id'],kind,key,request,effective_at,now(),damage))
            self.db.executemany('INSERT INTO ledger_postings VALUES(?,?,?,?,?,?,?,?)',[(s,tx,i,t,a,d,v,currency) for i,(t,a,d,v) in enumerate(j)])
            self.db.executemany('INSERT INTO pocket_postings VALUES(?,?,?,?,?)',[(s,tx,i,a,v) for i,(a,v) in enumerate(p)])
            snap=self.snapshot(s)
            require(snap['liquid']==sum(snap['pockets'].values())+snap['unfunded_deficit'],'liquidity invariant')
            require(snap['unfunded_deficit']<=0 and all(v>=0 for v in snap['pockets'].values()),'allocation invariant')
            # Negative physical cash can represent actual overdraft; never borrow from protected pockets.
            for subtype,amount in events:
                self.db.execute('INSERT INTO recovery_events(owner_scope_id,trigger_tx_id,subtype,amount_minor) VALUES(?,?,?,?)',(s,tx,subtype,amount))
            return tx
