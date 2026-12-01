import json
from .engine import Engine


def main():
    e=Engine(':memory:')
    try:
        e.setup('demo','2026-11-01','2026-12-01')
        e.add_account('demo','BCA'); e.add_account('demo','CC','CREDIT_CARD')
        def post(key,kind,amount,**kw):
            return e.post('demo',key,kind,effective_at='2026-11-30T10:00:00+07:00',amount=amount,**kw)
        post('opening','OPENING',5000000,account='BCA')
        for pocket,amount in [('operational',50000),('bills',1950000),('vault',3000000)]:
            post('alloc-'+pocket,'REALLOCATE',amount,source='unallocated',target=pocket)
        post('charge','CC_CHARGE',200000,account='CC',pocket='operational')
        print('After card charge:',json.dumps(e.snapshot('demo'),indent=2))
        post('settlement','CC_SETTLEMENT',200000,account='BCA',credit_card='CC')
        print('After settlement:',json.dumps(e.snapshot('demo'),indent=2))
    finally:
        e.close()

if __name__=='__main__':
    main()
