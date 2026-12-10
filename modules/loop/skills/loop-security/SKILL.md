---
name: loop-security
description: Security checklist (secrets, auth and access, injection, headers, rate limits and bot guard, payments, dependencies). Use when reviewing any change to routes, auth, payments, forms, uploads or configuration.
---

# Security checklist

**Secrets**
- [ ] No key, token, password or connection string in the diff, logs, screenshots, client bundles or `NEXT_PUBLIC_*` variables.
- [ ] Server-only secrets read only on the server; nothing sensitive in error messages.

**Auth and access**
- [ ] Every new route checks who is calling and whether they may see or change that record (no IDs trusted from the client).
- [ ] Paid content is checked server-side, never hidden by CSS or client state.
- [ ] Admin and internal routes are not reachable without auth; preview bypasses aren't leaked.

**Injection and input**
- [ ] All input validated on the server (type, length, format); queries parameterised; no raw HTML from users (XSS); no user input in shell commands, file paths or redirects (open redirect, path traversal).
- [ ] Uploads: type and size limited, stored outside the web root, never executed.
- [ ] Webhooks verify their signature.

**Headers**
- [ ] HTTPS only (HSTS), a Content-Security-Policy, `X-Content-Type-Options: nosniff`, `Referrer-Policy`, frame protection; cookies `Secure`, `HttpOnly`, `SameSite`.

**Abuse**
- [ ] New public routes are behind the rate limit and bot guard; routes that cost money (AI, payments, email) use the tighter bucket.
- [ ] Every log, event or error writer has a per-visitor cap.

**Payments**
- [ ] Test mode only in agent work; prices come from the server, not the client; the purchase is confirmed by webhook, not by the return URL.

**Dependencies**
- [ ] New packages are needed, maintained and from the expected publisher; no install scripts we don't expect.

**Evidence:** file:line for each finding, the response headers (`evidence/security-headers.txt`), the request that shows the hole (with secrets removed).
