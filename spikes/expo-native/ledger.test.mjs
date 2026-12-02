import { test } from 'node:test';
import assert from 'node:assert/strict';
import { DatabaseSync } from 'node:sqlite';
import { schema, validatePair } from './ledger.ts';

test('integer IDR and balanced journals', () => {
  assert.equal(validatePair(500000, 500000), 500000);
  for (const [a,b] of [[1.5,1.5],[0,0],[1,2],[Number.MAX_SAFE_INTEGER+1,Number.MAX_SAFE_INTEGER+1],[-1,-1]]) {
    assert.throws(() => validatePair(a,b));
  }
});
test('unique scope-local keys, append-only, rollback', () => {
  const db = new DatabaseSync(':memory:');
  try {
    db.exec(schema);
    const insert = db.prepare('INSERT INTO probe_journal VALUES (?,?,?,?)');
    insert.run('u','one',100,100);
    insert.run('v','one',200,200);
    assert.throws(() => insert.run('u','one',100,100));
    assert.throws(() => insert.run('u','bad',100,99));
    assert.throws(() => db.exec('UPDATE probe_journal SET debit=50'));
    assert.throws(() => db.exec('DELETE FROM probe_journal'));
    db.exec('BEGIN IMMEDIATE');
    insert.run('u','two',100,100);
    assert.throws(() => insert.run('u','bad',100,99));
    db.exec('ROLLBACK');
    assert.equal(db.prepare('SELECT COUNT(*) AS n FROM probe_journal WHERE scope=?').get('u').n,1);
  } finally { db.close(); }
});
