# Security Overview

VOILE handles institutional library data — member records, circulation history, and
digitized collections — so security is treated as part of the product, not an afterthought.
This page summarizes the security architecture and the practices applied during development.

---

## Security architecture

### Authentication

- Password authentication follows the standard `phx.gen.auth` model: PBKDF2 password
  hashing with timing-safe verification, a 12-character minimum, session-token renewal
  on login, periodic session reissue, and invalidation of all sessions when a password
  is changed or reset. Email confirmation and password-reset tokens are stored hashed
  with per-context expiry.
- **Single Sign-On** is supported via Google OAuth and the university's PAuS SSO
  (see the [SSO guide](../authentication/sso.md)). Both flows validate CSRF state
  parameters, and suspended accounts are refused on every login path — password,
  magic link, and both SSO providers — before a session is created.
- Account suspension is additionally re-checked on every request and on every
  dashboard LiveView mount.
- Client IP capture supports IPv6 and reverse-proxy deployments and only trusts
  forwarded headers from configured trusted proxy ranges.

### Authorization (RBAC)

- Role-based access control with 9 seeded roles and fine-grained permissions
  (see the [RBAC guide](../authentication/rbac-complete-guide.md)).
- **Role hierarchy is enforced**: a user can never grant, receive, or manage a role
  equal to or above their own highest role, on every surface that can edit roles.
- Member-type assignment is similarly priority-guarded, and librarians see a
  restricted field set when editing members.
- Node (branch) scoping is enforced **server-side** for visitor logs, circulation
  actions, imports/exports, and list queries — client events cannot reach another
  node's data.

### File uploads & attachments

- Attachments carry an access-control model (public / limited / restricted levels,
  embargo windows, per-role and per-user grants) documented in
  [Attachment Access Control](../features/attachments/index.md).
- Downloads are served through an access-controlled endpoint. Remote-file fallbacks
  stream through the HTTP client pool with private-network validation and timeouts.
- Uploaded filenames are server-generated; delete operations are confined to the
  upload root.

### API

- The `/api/v1` surface is token-authenticated (`user_api_tokens`), rate-limited,
  and covered by generated OpenAPI documentation (dev Swagger UI at `/api/swagger`).
- Mass-assignment is prevented on API write paths: audit fields (`created_by_id`,
  `updated_by_id`) are set programmatically from the authenticated caller, never
  accepted from client payloads.
- The Digital Collections API only exposes ACL-respecting relative URLs — raw
  storage locations are never returned, and draft or embargoed attachments are excluded.

### Inputs & outputs

- All database queries observed in the codebase are parameterized; search input is
  sanitized and length-capped before pattern matching.
- Rendered clearance-letter HTML is sanitized before display.
- Xendit webhook callbacks require a callback-token comparison that fails closed
  when the secret is unconfigured.
- Pagination parameters are parsed defensively and capped.

### Configuration & operations

- All secrets are environment-sourced (`VOILE_*` variables); production requires a
  `secret_key_base` at boot. Development secrets are annotated as dev-only and
  `.env` files are gitignored.
- The production container runs as a non-root user; the LiveDashboard and Swagger UI
  are only mounted in development.
- Production enforces HTTPS with HSTS and secure, `SameSite=Lax` session cookies.
- Production logs are structured JSON (Google Cloud Logging format), optionally
  shipped to OpenObserve — see [Observability](../integrations/observability/index.md).

### OTP & reliability

- Background workers use bounded queues, heap caps, timeouts, and circuit breakers
  (email queue, log shipping) to prevent memory exhaustion.
- Database queries that could return unbounded result sets carry explicit limits.

---

## Audit status

Security reviews are performed per release. Recent rounds covered: dependency
advisory audits (`mix hex.audit`, with vulnerable packages removed — e.g. the
`hackney` removal in v0.1.50), authentication and session handling, API surface
hardening, upload/download controls, and OTP/ETS memory safety.

Findings from audits are tracked in the project issue tracker. The status as of
the latest review (December 2026):

- **Fixed in past releases**: SSRF hardening of attachment downloads, API
  mass-assignment prevention, webhook signature verification, dependency refreshes,
  IPv6/proxy-aware login IP capture, and a broad OTP memory-safety campaign.
- **In progress**: remediation work continues from the December 2026 review; no
  details are published on this page. If you operate an instance, keep it updated
  to the latest release.

---

## Reporting a vulnerability

Please report suspected vulnerabilities privately rather than opening a public
issue: use GitHub's "Report a vulnerability" (Security → Advisories) on the
repository, or contact the maintainers directly. Include reproduction steps and
affected versions. Reports are triaged on a best-effort basis, and fixes are
released as patch versions.

---

!!! note
    This page documents the *state of the codebase*, not a security certification.
    Operators deploying VOILE should review `config/runtime.exs`, the
    [deployment guide](../deployment/index.md), and the `.env.prod.example`
    checklist before going live.
