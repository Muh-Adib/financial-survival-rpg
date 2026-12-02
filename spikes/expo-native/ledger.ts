// Synthetic capability probe only: NOT a production ledger schema.
export const schema = `CREATE TABLE probe_journal (
  scope TEXT NOT NULL, request_id TEXT NOT NULL,
  debit INTEGER NOT NULL CHECK(debit BETWEEN 1 AND 9007199254740991),
  credit INTEGER NOT NULL CHECK(credit = debit),
  PRIMARY KEY(scope, request_id)
) STRICT;
CREATE TRIGGER probe_no_update BEFORE UPDATE ON probe_journal
BEGIN SELECT RAISE(ABORT,'append-only'); END;
CREATE TRIGGER probe_no_delete BEFORE DELETE ON probe_journal
BEGIN SELECT RAISE(ABORT,'append-only'); END;`;

export function validatePair(debit: number, credit: number): number {
  if (!Number.isSafeInteger(debit) || !Number.isSafeInteger(credit) || debit <= 0 || debit !== credit) {
    throw new Error('Invalid balanced integer posting');
  }
  return debit;
}
