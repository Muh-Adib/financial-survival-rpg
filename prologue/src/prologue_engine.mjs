/**
 * W4-06 Static Playable Prologue Engine (BigInt exact minor units, zero PII network upload).
 * Parity-verified against spec/golden/financial_posting_corpus.v1.json.
 */

export const I64_MAX = (1n << 63n) - 1n;

export function parseBigIntMinor(raw) {
  if (typeof raw === "boolean" || typeof raw === "number") {
    throw new TypeError("Use integer string or BigInt; numbers/booleans forbidden for money");
  }
  const v = typeof raw === "bigint" ? raw : BigInt(String(raw).trim());
  if (v < -I64_MAX - 1n || v > I64_MAX) {
    throw new RangeError("ERR_OVERFLOW_I64");
  }
  return v;
}

export class PrologueSession {
  constructor(openingCashStr = "2500000", daysRemaining = 15) {
    this.liquidMinor = parseBigIntMinor(openingCashStr);
    this.daysRemaining = Math.max(1, Number(daysRemaining));
    this.pockets = {
      OPERATIONAL: this.liquidMinor > 1000000n ? 1000000n : this.liquidMinor,
      VAULT: this.liquidMinor > 1000000n ? this.liquidMinor - 1000000n : 0n,
      BILLS: 0n,
      UNALLOCATED: 0n,
    };
    this.deficitMinor = 0n;
    this.ccDebtMinor = 0n;
    this.ccReserveMinor = 0n;
    this.history = [];
    this.networkUploads = 0; // ALWAYS 0 (zero PII upload promise)
  }

  effectiveOperationalHp() {
    const net = this.pockets.OPERATIONAL + this.deficitMinor;
    return net > 0n ? net : 0n;
  }

  dailySafeLimit() {
    return this.effectiveOperationalHp() / BigInt(this.daysRemaining);
  }

  applyChoice(choiceId) {
    if (choiceId === "COOK_AT_HOME") {
      // F03 within Op
      this.liquidMinor -= 35000n;
      this.pockets.OPERATIONAL -= 35000n;
      this.history.push({ id: "COOK_AT_HOME", type: "F03", delta: "-35000" });
    } else if (choiceId === "IMPULSE_OVERSPEND") {
      // F04 overspend without breaking protected Vault
      const spend = this.pockets.OPERATIONAL + 150000n;
      this.liquidMinor -= spend;
      const opUsed = this.pockets.OPERATIONAL;
      this.pockets.OPERATIONAL = 0n;
      this.deficitMinor -= spend - opUsed;
      this.history.push({ id: "IMPULSE_OVERSPEND", type: "F04", delta: `-${spend}` });
    } else if (choiceId === "PROTECT_SHIELD") {
      // F06 transfer to protected Vault
      const amt = this.pockets.OPERATIONAL >= 100000n ? 100000n : 0n;
      this.pockets.OPERATIONAL -= amt;
      this.pockets.VAULT += amt;
      this.history.push({ id: "PROTECT_SHIELD", type: "F06", delta: "0" });
    } else if (choiceId === "SPLIT_CASH_CC") {
      // F34 cash FIRST, CC reserve SECOND
      const cashPart = 100000n;
      const ccPart = 200000n;
      this.liquidMinor -= cashPart;
      this.ccDebtMinor += ccPart;
      const fundCash = cashPart <= this.pockets.OPERATIONAL ? cashPart : this.pockets.OPERATIONAL;
      this.pockets.OPERATIONAL -= fundCash;
      if (cashPart > fundCash) this.deficitMinor -= cashPart - fundCash;
      const fundCc = ccPart <= this.pockets.OPERATIONAL ? ccPart : this.pockets.OPERATIONAL;
      this.pockets.OPERATIONAL -= fundCc;
      this.ccReserveMinor += fundCc;
      this.history.push({ id: "SPLIT_CASH_CC", type: "F34", delta: `-${cashPart}` });
    } else {
      throw new Error(`Unknown prologue choice: ${choiceId}`);
    }
    this.assertInvariants();
    return this.insightBeforeCta();
  }

  assertInvariants() {
    const sumP = this.pockets.OPERATIONAL + this.pockets.VAULT + this.pockets.BILLS + this.pockets.UNALLOCATED + this.ccReserveMinor;
    if (this.liquidMinor !== sumP + this.deficitMinor) {
      throw new Error(`Invariant failed: L=${this.liquidMinor} vs P+D=${sumP + this.deficitMinor}`);
    }
    if (this.deficitMinor > 0n) throw new Error("Deficit > 0");
  }

  insightBeforeCta() {
    return {
      effectiveHp: this.effectiveOperationalHp().toString(),
      vaultProtected: this.pockets.VAULT.toString(),
      deficit: this.deficitMinor.toString(),
      unfundedCc: (this.ccDebtMinor - this.ccReserveMinor > 0n ? this.ccDebtMinor - this.ccReserveMinor : 0n).toString(),
      dailyLimit: this.dailySafeLimit().toString(),
      summaryId: this.deficitMinor < 0n
        ? "Brankas Dana Daruratmu tetap aman. Tutup selisih alokasi bertahap tanpa panik."
        : `Batas aman harianmu Rp${this.dailySafeLimit()} dengan Perisai Likuid Rp${this.pockets.VAULT}.`,
      ctaUnlockedOnlyAfterInsight: true,
    };
  }

  buildOneWayLocalHandoff() {
    const payload = {
      schema: "fsr.prologue_handoff.v1",
      piiIncluded: false,
      fictionalScenarioUsed: true,
      suggestedOperationalMinor: this.pockets.OPERATIONAL.toString(),
      suggestedVaultMinor: this.pockets.VAULT.toString(),
      choicesCount: this.history.length,
    };
    const json = JSON.stringify(payload);
    // Lightweight deterministic FNV-1a checksum (one-way reviewable handoff)
    let h = 2166136261n;
    for (let i = 0; i < json.length; i++) {
      h ^= BigInt(json.charCodeAt(i));
      h = (h * 16777619n) & 0xffffffffn;
    }
    return { payload, checksumHex: h.toString(16).padStart(8, "0") };
  }
}
