---
name: mobile-ux
description: Flutter-first financial survival UI, WCAG 2.1 AA accessibility, encrypted SQLCipher replica/outbox, and synthetic device feasibility checks.
---
# Mobile UX & Flutter Client Contract (D18 A / D24.2 A / WP0)
- **Direction Notice:** Historical Expo spike (`docs/EXPO_SPIKE.md`) and local-authoritative SQLite drafts are **SUPERSEDED** by `D18 A`, `D21 A`, `D24.2 A`. Never advance Expo or treat local SQLite as the authoritative financial ledger. Do NOT start app coding before `G0` + explicit Owner Engineering GO.
- **Trigger:** Any Flutter architecture, UI/UX, local encrypted replica/outbox, accessibility, or native capture task (`W1-02`, `W4-*`, `W5-04`, `W6-03`, `W7-01`, `W8-03`).
- **Mandatory Guardrails:**
  1. **Visual & Domain Honesty:** Visually separate physical accounts (`eligible`, `restricted`, `off-budget`), virtual pockets (`Liquid Shield` vs `Illiquid Emergency Reserve`), nominal vs conservative effective HP (`CP02`), actual vs pending vs estimated vs simulated balances, and stale valuation timestamps.
  2. **Accessibility (`WCAG 2.1 AA`, `FND-22`):** `4.5:1` / `3.0:1` contrast (Light/Dark/High-Contrast), **`200%` text scaling** without clipping, `>=48px` touch targets, `tnum` tabular IDR formatting, non-color indicators (icon + text), non-shaming Bahasa Indonesia copy, reduced-motion mode, and synchronized Flutter `Semantics` + accessible list/summary view alongside 2.5D Living World canvas.
  3. **Client Security & Permissions (`ADR-0006/0007/0010`):** SQLCipher per-DB CSPRNG key in `ThisDeviceOnly` keystore/keychain (fail closed, wrong-key fail test), no plaintext fallback, explicit key-loss re-bootstrap UX. Request native capture (`P1`) on demand, exclude OTP/failed payments, preserve manual Quick Log fallback.
- **Output / Stop Condition:** Synthetic fixtures only; never report unexecuted device/hardware tests as passed. Stop at `B03`/`W1-02` if physical Android/iOS device evidence is unavailable.
