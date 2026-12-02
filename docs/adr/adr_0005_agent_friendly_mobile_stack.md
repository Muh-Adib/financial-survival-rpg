# ADR-0005: Expo / React Native local-first mobile stack

Status: Proposed — owner authorizes feasibility spike, not production migration. Date: 2026-12-02.

## Context
PRD section 10 permits Flutter or React Native and local-first SQLite. Flutter draft PR #4 is not validated. Python M1-B is the executable reference, not a mobile runtime. Choose a toolchain with short agent feedback loops and native extensibility.

## Proposed decision
Evaluate Expo SDK 58 (React Native 0.88, React 19.3, Node >=22.13), TypeScript strict, Expo Router, Expo SQLite and custom native builds. Pure domain commands/queries and transaction adapter are independent of UI. Node SQLite is a headless test adapter, not evidence of native equivalence. Use explicit SQL for financial writes; ORM deferred. Lock exact compatible package versions after supply-chain review. No cloud or paid EAS without explicit approval. Python remains the regression oracle; do not extend both engines in parallel. Keep PR #4 as historical alternative until the spike decision.

Financial constraints from accepted ADR-0001–0004 remain unchanged. Validate safe integer range for all operands and sums, reject unsafe database conversions, and store asset quantities as exact decimals. Atomic single-writer scoped ledger and pocket journal; verify balances before commit. Native integration tests must use the same fixtures as headless and Python. No real records until ADR-0007 gates pass.

## Alternatives
Flutter is capable of native APIs, but its SDK is absent in the current runner. Capacitor offers web-oriented sharing but requires native bridges and a WebView UI. Expo supports local Kotlin/Swift modules and TypeScript headless tests, but does not remove platform permission limitations.

## Acceptance
Reproducible locked dependencies and compatibility checks; headless and native SQLite parity including rollback, isolation, idempotency, closed cycles and pooled liquidity; Android installable offline bundle; iOS build path validated and representative native tests; ADR-0006/0007 feasibility evidence. Record OS/toolchain, exact SHA, actual results, limitations. Accept only after owner review; no merge of unverified code.

## References (verified 2026-12-02)
- https://expo.dev/changelog/sdk-58
- https://docs.expo.dev/versions/v58.0.0/
- https://docs.expo.dev/versions/v58.0.0/sdk/sqlite/
- https://docs.expo.dev/develop/development-builds/introduction/
- https://docs.expo.dev/workflow/customizing/
