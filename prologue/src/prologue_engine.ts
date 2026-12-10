// Typed TypeScript source matching runtime prologue_engine.mjs (`FND-10`, `W4-06`)
export const I64_MAX: bigint = (1n << 63n) - 1n;

export interface PrologueInsight {
  effectiveHp: string;
  vaultProtected: string;
  deficit: string;
  unfundedCc: string;
  dailyLimit: string;
  summaryId: string;
  ctaUnlockedOnlyAfterInsight: boolean;
}

export interface PrologueHandoffEnvelope {
  payload: {
    schema: string;
    piiIncluded: boolean;
    fictionalScenarioUsed: boolean;
    suggestedOperationalMinor: string;
    suggestedVaultMinor: string;
    choicesCount: number;
  };
  checksumHex: string;
}

export * from "./prologue_engine.mjs";
