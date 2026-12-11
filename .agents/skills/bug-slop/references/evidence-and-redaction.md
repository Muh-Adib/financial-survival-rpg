# Evidence Hygiene, Control Proof & Redaction Standards

Use this reference during **Gate 2**, **Gate 3**, and **Gate 6** to verify that a finding is backed by deterministic proof and free of credential leaks or AI-slop formatting.

---

## 1. Minimum Viable Proof Standards

Every verified Web/API finding MUST satisfy these four evidence checks:

1. **Verbatim Observed Artifacts:**
   * Include exact HTTP method, path, essential headers, request body, status code, and relevant response body snippet.
   * Never reconstruct or paraphrase an HTTP response from memory.
2. **Control vs. Test Proof:**
   * **BOLA / IDOR / BFLA (Two-Account Rule):**
     * *Control:* Account A creates/owns private resource `ID_A` (verified visible to Account A).
     * *Test:* Account B (separate account, zero shared permissions) requests/mutates `ID_A` using Account B's session -> show verbatim response containing Account A's private data or mutated state.
   * **Mass Assignment / Logic / Race Condition (Before-and-After Rule):**
     * *Before:* `GET` showing initial state (e.g., `role: "member"`, `balance: 100`, `uses: 0`).
     * *Test:* Exact request(s) sent.
     * *After:* Independent `GET` confirming persisted unauthorized state change.
   * **CORS / Client-Side / XSS:**
     * Show the exact response headers (`ACAO`, `ACAC`, `Content-Type`, `X-Content-Type-Options`) AND minimal working browser reproduction demonstrating actual cross-origin read or script execution in the victim origin.
3. **5-Minute Deterministic Replay:**
   * Re-run the minimal reproduction steps from a clean session/state to confirm the result was not a stale cache, leftover admin cookie, or transient race artifact.
4. **Observed vs. Inferred Boundary:**
   * Report only what was actually proven. Do not extrapolate a read-only leak into "full account takeover" unless you actually demonstrated the takeover step within scope.

---

## 2. Mandatory Redaction & Privacy Checklist

Before saving a draft, passing it to an AI tool, or submitting to a program, redact sensitive material while keeping the PoC reproducible:

| Artifact Type | How to Redact Safely |
| :--- | :--- |
| **Bearer / JWT Tokens** | Replace signature/payload with `<ACCOUNT_B_JWT>` (keep structure note if JWT claims are part of the bug, redacting real secrets) |
| **Session Cookies** | Replace with `Cookie: session=<ACCOUNT_B_SESSION>` |
| **API Keys / Client Secrets** | Replace middle characters: `sk_live_****REDACTED****` (unless the exposed secret itself is the bug, in which case follow vendor private disclosure rules and never paste it into public tools) |
| **User PII (Email, Phone, NIK/SSN, Address)** | Use your own two test accounts (`researcher-a@example.test`, `researcher-b@example.test`). If a bug inadvertently returns another user's field, redact everything except minimal proof of non-ownership (e.g., `j***@d***.com`) and STOP further enumeration immediately |
| **Internal/NDA Details (When Seeking External Review)** | Replace target hostname, brand name, and unique paths with `api.target.example` before asking any external person or third-party service to review your draft |

---

## 3. Anti-Slop Writing Rules

Triagers spot AI-generated slop within 5 seconds. Strip these immediately:

* **Ban Melodramatic Filler:** Cut phrases like *"Crucially"*, *"In today's digital landscape"*, *"catastrophic compromise of the CIA triad"*, *"malicious threat actors could leverage this devastating flaw"*, or multi-paragraph textbook definitions of OWASP/CWE categories.
* **Use a Precision Title Formula:**
  `[<Bug Class>] <Component/Endpoint> allows <Attacker Role> to <Concrete Impact>`
  * *Bad (Slop):* `Critical API Security Misconfiguration Vulnerability Leading to Severe Data Breach`
  * *Good (Verified):* `[BOLA] GET /api/v2/invoices/{id} allows any authenticated user to read other tenants' invoice PDFs`
* **Keep Impact Grounded:** Write 2–4 crisp sentences stating what an attacker can concretely do, who is affected, and what preconditions are required.
* **No Artificial CVSS Inflation:** Only include CVSS if the platform requests it, and score every metric honestly from observed preconditions.
