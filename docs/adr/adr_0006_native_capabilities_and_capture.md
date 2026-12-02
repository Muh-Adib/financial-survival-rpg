# ADR-0006: Native capabilities, permission and capture boundary

Status: Proposed — spike authorized. Date: 2026-12-02.

## Context
PRD v1 requires manual/basic-import Transaction Inbox. Phase 2 specifies Android NotificationListenerService and iOS Apple Shortcuts. Camera, OCR, biometrics are proposed additions, not silently mandatory v1 requirements.

## Proposed decision
Use native capability adapters: Expo image picker/camera, document picker, own local notifications and LocalAuthentication; local Expo Kotlin module for Android listener; Swift App Intents/Shortcuts and optional share extension on iOS. Bundled ML Kit text recognition for Android, Apple Vision for iOS, with offline synthetic receipt tests. Do not collect audio, contacts, SMS or location. Request each capability on demand, handle unsupported/denied/revoked without disabling manual Quick Log.

Android notification access is a special settings grant, separate from notification posting permission. Explicit opt-in and user-selected source allowlist, reject OTP/authentication and unknown content, do not bypass redaction or restrictions. Do not persist raw notifications by default. Native background capture must remain safe when JS is suspended, locked, killed, disconnected or access revoked. Use bounded protected staging, with deduplication and deletion. No global iOS listener: iOS 27 notification automation is a possible trigger, not proof that notification payload can be passed to App Intents. Validate actual input on a device; fallback to manual import/share. Never auto-post captures to ledger. Reviewable inbox drafts use scoped IDs and confirmation via transaction engine. No sensitive telemetry.

## Alternatives and trade-offs
Expo Go alone cannot load custom listener or SQLCipher. Custom development builds and Kotlin/Swift are needed. Do not use accessibility service or SMS to circumvent limitations. Permission policy and store disclosures must be reviewed before enabling capture. OS/OEM background behavior cannot be inferred from emulator success.

## Acceptance
Synthetic notification source (no real bank account needed): granted/denied/revoked, foreground/background/process restart, duplicates, masked content, unrelated source/OTP ignored; no raw text in logs. Android 15+ restricted content test. iOS 27 Shortcuts/App Intent handoff and older iOS fallback. Camera permission and cancellation, OCR airplane mode and cleanup, biometrics unavailable/denied/changed, local reminder permission denied. Real Android and iPhone required before declaring hardware success. No server processing.

## References
- https://developer.android.com/reference/android/service/notification/NotificationListenerService
- https://developer.android.com/about/versions/15/behavior-changes-all
- https://developer.apple.com/videos/play/wwdc2026/310/
- https://developer.apple.com/documentation/appintents
- https://developers.google.com/ml-kit/vision/text-recognition/v2/android
- https://developer.apple.com/documentation/vision/recognizetextrequest
- https://docs.expo.dev/guides/permissions/
- https://docs.expo.dev/workflow/customizing/
