import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { PrologueSession, parseBigIntMinor } from '../src/prologue_engine.mjs';

const corpus = JSON.parse(
  fs.readFileSync(new URL('../../spec/golden/financial_posting_corpus.v1.json', import.meta.url), 'utf8')
);

test('Prologue BigInt overflow and strict type rejection match OVERFLOW_CHECKED_I128', () => {
  assert.throws(() => parseBigIntMinor(true), TypeError);
  assert.throws(() => parseBigIntMinor(12.5), TypeError);
  const a = parseBigIntMinor(corpus.edge_vectors.OVERFLOW_CHECKED_I128.a_minor);
  const b = parseBigIntMinor(corpus.edge_vectors.OVERFLOW_CHECKED_I128.b_minor);
  assert.throws(() => parseBigIntMinor(a + b), RangeError);
});

test('Prologue scenario preserves Vault on overspend, deterministic F34 split & handoff checksum', () => {
  const s = new PrologueSession('2500000', 10);
  const vaultInitial = s.pockets.VAULT;
  s.applyChoice('PROTECT_SHIELD');
  assert.equal(s.pockets.VAULT, vaultInitial + 100000n);

  s.applyChoice('SPLIT_CASH_CC');
  assert.equal(s.ccDebtMinor, 200000n);
  assert.ok(s.ccReserveMinor <= 200000n);

  const ins = s.applyChoice('IMPULSE_OVERSPEND');
  assert.equal(ins.vaultProtected, (vaultInitial + 100000n).toString(), 'Vault must never silently drain on overspend');
  assert.equal(s.networkUploads, 0);
  assert.equal(ins.ctaUnlockedOnlyAfterInsight, true);

  const handoff = s.buildOneWayLocalHandoff();
  assert.equal(handoff.payload.piiIncluded, false);
  assert.match(handoff.checksumHex, /^[0-9a-f]{8}$/);
});
