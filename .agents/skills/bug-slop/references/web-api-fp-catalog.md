# Web & API False-Positive Catalog

Use this reference during **Gate 5** whenever evaluating Web or API vulnerability claims. Each entry lists the classic false-positive trap, why triagers reject it, and the exact non-destructive falsification check to prove or kill the claim.

---

## 1. BOLA / IDOR (Broken Object Level Authorization)

| False-Positive Trap | Why Triagers Reject It | Falsification Check (Prove or Kill) |
| :--- | :--- | :--- |
| **Public resource ID** (profile, product, public post, avatar, public org info) | Data is intentionally public (`N/A` / `By Design`) | Request the same object **unauthenticated** or via normal public UI. If visible publicly, **REJECT**. |
| **Ignored body/query `user_id`** | Backend derives identity from the JWT/session cookie and ignores the tampered parameter | Compare response bytes between Account A's ID and Account B's ID using Account B's session. If identical (still Account B's own data), **REJECT**. |
| **Soft `200 OK` JSON error** | API returns HTTP `200` with `{"error":"forbidden"}`, `{"data":null}`, or empty array `[]` | Inspect the full response body, never just the HTTP status code. No cross-account data/mutation = **REJECT**. |
| **Single-account proof only** | Hunter tested only their own ID and *assumed* another user's ID would work | Enforce the **Two-Account Rule**: create Account A + Account B, verify Account B can read/modify Account A's private object. Until done, **HOLD**. |
| **Unguessable capability URL/UUID by design** | Shareable link/file token explicitly designed to be accessible to anyone holding the secret URL | Check product docs/UI: is it a "Share via link" feature? Unless the UUID leaks elsewhere to unauthorized users, usually `By Design` -> **REJECT**. |

---

## 2. BFLA & Privilege Escalation

| False-Positive Trap | Why Triagers Reject It | Falsification Check |
| :--- | :--- | :--- |
| **UI-hidden but intentionally shared read endpoint** | Frontend hides a button for UX, while the read endpoint only returns non-sensitive workspace metadata | Check whether the returned data or action actually violates the documented role matrix (e.g., Viewer performing Admin state mutation or reading Admin-only secrets). |
| **Client-side role toggle only** | Changing `"role":"admin"` in localStorage/UI reveals an empty admin page while all backend APIs return `403` | Verify at least one **server-side** privileged API call succeeds with actual privileged data or state mutation. UI rendering alone = **REJECT**. |
| **Soft-accepted mutation with no effect** | `PUT /api/admin/settings` returns `200 OK`, but settings never change | Perform **Before -> Test -> After `GET`** check as Admin to confirm real server-side state change. |

---

## 3. CORS Misconfiguration

| False-Positive Trap | Why Triagers Reject It | Falsification Check |
| :--- | :--- | :--- |
| `Access-Control-Allow-Origin: *` on public/unauthenticated endpoints | Wildcard CORS cannot be combined with credentials and exposes no private data | Confirm endpoint contains private authenticated data AND relies on ambient browser credentials (cookies/HTTP auth). Otherwise **REJECT**. |
| Reflected `Origin` **without** `Access-Control-Allow-Credentials: true` | Browser will not send cookies or expose authenticated responses cross-origin | Verify BOTH reflected untrusted `Origin` (not allow-listed subdomain/partner) AND `Access-Control-Allow-Credentials: true` on an endpoint returning sensitive user data. |
| API authenticates **only** via custom header (`Authorization: Bearer`) | Cross-origin attacker page does not possess the victim's Bearer token; ambient cookies are not used | Confirm whether removing cookies breaks auth. If endpoint requires a custom token header unavailable to cross-origin JS, **REJECT** (unless chained with token leak). |
| `Access-Control-Allow-Origin: null` without real sandboxable exploit | Some endpoints reflect `null` on public/error pages with no sensitive payload | Confirm sensitive authenticated data is returned AND `ACAC: true` is present with `Origin: null`. |

---

## 4. SSRF (Server-Side Request Forgery)

| False-Positive Trap | Why Triagers Reject It | Falsification Check |
| :--- | :--- | :--- |
| **Intended external fetch / webhook pingback** | Webhooks, link previews, RSS fetchers, and avatar importers are *designed* to request external URLs | Prove the server crosses an **internal boundary** (e.g., reaches internal/private services, metadata service, internal port/service response, or bypasses an explicit allowlist). External Collaborator ping alone = **REJECT** (or **HOLD** if allowlist bypass is suspected). |
| **DNS lookup only / proxy prefetch** | DNS resolution or CDN/link-preview bots hitting an external domain with zero internal reachability | Verify whether an internal address or response data is actually reached, not merely an outbound DNS query from an isolated egress proxy. |
| **Error-message guessing** | Claiming internal port scan from inconsistent network timeouts or generic `400 Bad Request` | Demonstrate repeatable, clear control vs. test timing/response differential on known-valid vs. known-invalid internal targets (within scope rules). |

---

## 5. Authentication, JWT, Session & OAuth/OIDC

| False-Positive Trap | Why Triagers Reject It | Falsification Check |
| :--- | :--- | :--- |
| **Theoretical JWT flaw (`alg: none`, unverified claims)** | Scanner/LLM flagged JWT structure without proving the server accepts a forged/unsigned token | Replay a modified token against a protected API endpoint and verify the server accepts it and returns unauthorized data. Never report unverified JWT warnings. |
| **Token still valid briefly after logout** | Stateless short-lived JWTs (e.g., 5–15 min TTL) remaining valid until expiry is frequently accepted design | Check program policy; unless tokens survive password reset/revocation indefinitely or enable concrete session hijack, typically `Informative` / `Won't Fix`. |
| **Missing OAuth `state` without impact** | Login CSRF to attacker account or benign flow with no sensitive data exposure | Demonstrate concrete security impact (e.g., silent account linking leading to victim account takeover or sensitive data exfiltration). |
| **Open redirect outside token/code flow** | Redirect occurs on a marketing parameter and does NOT leak OAuth `code`, `access_token`, or `id_token` | Verify the authorization server actually sends sensitive credentials to the attacker-controlled redirect destination. |

---

## 6. GraphQL & API Surface Discovery

| False-Positive Trap | Why Triagers Reject It | Falsification Check |
| :--- | :--- | :--- |
| **GraphQL Introspection enabled alone** | Schema visibility on a public/client-consumed API is generally considered informational | Use the schema to find an actual broken authorization/injection/data-leak query. Introspection alone = **REJECT**. |
| **Public Swagger / OpenAPI / Postman docs** | Documentation for an intentionally public or client-facing API has no direct security impact | Verify whether the docs expose **unauthenticated internal admin endpoints**, hardcoded production secrets, or real broken auth. Docs alone = **REJECT**. |
| **Batching / alias query without real abuse** | Sending 2 aliases in one request proves GraphQL supports aliases, not DoS or brute-force bypass | Prove concrete bypass of a critical control (e.g., bypassing OTP/MFA rate limit to compromise an account) within non-destructive scope rules. |

---

## 7. Mass Assignment & Excessive Data Exposure

| False-Positive Trap | Why Triagers Reject It | Falsification Check |
| :--- | :--- | :--- |
| **Unverified extra JSON key** | Adding `"isAdmin": true` returns `200 OK`, because JSON parser silently ignores unknown fields | Perform **Before -> Mutate -> After `GET`** check AND test a privileged action. If field was not persisted/enforced, **REJECT**. |
| **Own metadata called "Excessive Data Exposure"** | API returns the authenticated user's own email, internal UUID, or timestamps | Confirm whether the exposed fields belong to **another user**, leak **server secrets/password hashes**, or violate a real confidentiality boundary. |

---

## 8. Race Conditions & Business Logic

| False-Positive Trap | Why Triagers Reject It | Falsification Check |
| :--- | :--- | :--- |
| **Theoretical race without state corruption** | Claiming "no mutex visible" or sending parallel requests where only 1 actually succeeded while others failed or deduped | Check **post-test ledger/state** (balance, coupon count, invite quota, DB records). Must prove actual duplicate effect (e.g., 1 single-use coupon applied twice). |
| **Negative value rejected server-side** | Bypassing frontend JS form check sends `-100`, backend returns `400` or clamps to `0` | Verify backend actually processes and commits the invalid business state. |

---

## 9. Rate Limiting & Brute Force

| False-Positive Trap | Why Triagers Reject It | Falsification Check |
| :--- | :--- | :--- |
| **No rate limit on low-impact endpoint** | Missing throttling on search, contact form, public GET, or password-protected endpoint with strong lockouts | Confirm high-value target (e.g., short numeric OTP, MFA code, sensitive token redemption) AND confirm no downstream WAF/account lockout triggers before abuse becomes viable. |
| **Untested header spoof (`X-Forwarded-For`)** | Claiming rate-limit bypass after sending only 3 requests with rotated headers | First establish exact control threshold where throttling triggers (e.g., request N), then prove rotated header genuinely bypasses past N without damaging production. |

---

## 10. Client-Side, Headers, & Automated Scanner Noise

| False-Positive Trap | Why Triagers Reject It | Falsification Check |
| :--- | :--- | :--- |
| **XSS reflected in `application/json` with `nosniff`** | Modern browsers do not execute HTML/JS from `application/json` when `X-Content-Type-Options: nosniff` is set | Verify real browser execution context (`text/html`, DOM sink, etc.) rather than raw HTTP string reflection. |
| **Self-XSS** | Victim must manually type/paste payload into their own private profile or browser console | Without a concrete delivery chain (CSRF/Login-CSRF/clickjacking/stored cross-user render), **REJECT**. |
| **Missing security headers / TLS / version banners** | Missing `CSP`, `HSTS`, `X-Frame-Options`, `Server:` header, or outdated JS version string without exploit | Unless chained into a proven concrete attack (e.g., sensitive action clickjacking or reachable DOM exploit), **REJECT** — almost universally out of scope. |
| **AI static-code false positive** | LLM spotted a sink (`eval`, `innerHTML`, raw SQL string) without tracing whether user input reaches it or middleware sanitizes it | Trace full **source -> sanitizer -> sink** path AND verify runtime reachability. Unverified source-to-sink assumption = **HOLD/REJECT**. |
