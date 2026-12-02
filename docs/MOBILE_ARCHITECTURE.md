# Mobile implementation choice — Flutter local-first

Decision: Android and iOS via Flutter and Dart with SQLite on device. This selects a PRD section 10 implementation option; accepted accounting ADRs are unchanged. The existing Python/SQLite engine through M1-B and its 29 previously reported tests remain reference evidence, not proof of Dart parity.

## Boundaries
- Presentation: Flutter Material design foundation, accessible navigation, Quick Setup, Quick Log, Combat Layer, Character Sheet and Inbox. No business rules or mutable balance math in widgets.
- Application: typed commands/queries, use cases and explicit confirmation. Never report a financial write until commit succeeds.
- Domain: Dart integer money (IDR default, one base currency per scope), Financial Accounts, Virtual Pockets, HP and Character Sheet; independent of Flutter and database driver.
- Persistence: SQLite repository and migration adapter; serialized write transaction, scoped keys, idempotency payload comparison, append-only postings, balanced journals and liquidity invariant validated before commit. Audit native SQLite driver and transaction semantics before choosing dependency. Protect Vault/Bills and closed snapshots; never double count pockets.
- Local-first: one device can operate offline without server. Reserve synchronization boundary for future authenticated server, durable outbox and conflict/retry rules; no cloud calls, credentials or real financial data during prototype. Server sync remains a decision, not a delivered feature.

## Parity gate
Translate existing scenario tests to Dart/SQLite; assert actual ledger postings, pockets, liabilities, net worth and HP, not only UI labels. Preserve existing tests in Python; use shared synthetic fixture contracts and compare outcomes. Explicitly record deviations and resolve domain ambiguities via spec-gate. Never use the Python process in a mobile app.

## Release gate
Generate actual native runners with Flutter SDK, record SDK version and lockfile, run flutter analyze, flutter test and Android debug build. Test iOS on macOS with Xcode; do not claim iOS build from Linux. Validate reopen/backup, migration, rollback, scoped isolation, offline and accessibility on devices before release. No external CI or signing secrets without authorization.

## Phase boundary
PRD v1: four layers, Quick Log, manual/basic import Inbox, Recovery, cycles, HP modes, XP/streak and Character Sheet. Android NotificationListenerService, iOS Shortcuts and advanced import are Phase 2; Party UX and full FX are Phase 3.

Initial scaffold is only a navigation shell: no financial engine, persisted records, fake balances or usable transaction flow yet.
