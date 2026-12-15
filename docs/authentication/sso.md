# SSO Login

VOILE supports two single sign-on providers alongside password login:

- **Google OAuth 2.0** — always offered on `/login` when configured
- **PAuS ID** (Padjadjaran Authentication System, Universitas Padjadjaran) —
  offered when the `sso_paus_enabled` system setting is enabled

Routes (see `lib/voile_web/router.ex`):

| Provider | Start | Callback |
| -------- | ----- | -------- |
| Google   | `GET /auth/google`  | `GET /auth/google/callback`  |
| PAuS     | `GET /auth/paus`    | `GET /auth/paus/callback`    |

## Google OAuth

Implemented in `VoileWeb.UserAuthGoogle` using the
[Assent](https://hexdocs.pm/assent) `Strategy.Google`.

- **CSRF protection** — Assent's OAuth2 strategy generates a `state` token
  stored in `session_params`; the callback rejects requests without matching
  session params, preventing login-CSRF.
- **Domain allowlist** — new registrations are restricted to authorized email
  domains (`{:error, :domain_not_allowed}` shows an error and blocks the
  login).
- **Institutional emails** — addresses ending in `@unpad.ac.id` /
  `@mail.unpad.ac.id` are treated as institutional; a new user with such an
  email is automatically assigned the verified member type.
- **Configuration** — `VOILE_GOOGLE_CLIENT_ID`, `VOILE_GOOGLE_CLIENT_SECRET`,
  `VOILE_GOOGLE_REDIRECT_URI` (see
  [Environment Setup](../getting-started/environment-setup.md)).

## PAuS SSO

Implemented in `VoileWeb.UserAuthPaus` against the PAuS OAuth 2.0 endpoints at
`paus.unpad.ac.id` (`user.basic` scope).

### Enabling the Button

The "Sign in with PAuS ID" button on `/login` renders only when the
`sso_paus_enabled` system setting is `"true"`. Toggle it in
**Manage → Settings → App Profile Settings** (introduced in 0.1.30).

Configuration: `VOILE_PAUS_CLIENT_ID`, `VOILE_PAUS_CLIENT_SECRET`,
`VOILE_PAUS_REDIRECT_URI`.

### Full User Provisioning

On first login the callback fetches `/api/accounts` and provisions the local
user record (0.1.30):

| PAuS field | Mapped to |
| ---------- | --------- |
| `username`, `name` (account), `image_url` | `username`, `fullname`, `user_image` |
| account `number` | `identifier` (NIP for staff, NPM for students) |
| account `birthdate` | `birth_date` |
| account `gender` (`L`/`P`) | `gender` (`male`/`female`) |
| `group_name` | Member type — `Mahasiswa` → `member_verified`, `Staf` → `member_organization` |
| `faculty_name` / `unit_name` | Node — staff land on the `default_node_id` setting; students match `faculty_name` as a substring of the node name, falling back to the default node |

Membership expiry is computed from the member type's
`membership_period_days` at account creation.

### Identifier-First Email Reconciliation

PAuS login looks up the user by `identifier` (NIP/NPM) *before* falling back to
email. If a record matches the identifier but stores a different email (for
example an imported member still on a personal `@gmail.com` address), the
stored email is silently updated to the institution email returned by PAuS —
no confirmation link is required. Conflicts (the institution email is already
taken by another account) are logged as warnings and do not block login
(0.1.31).

### Onboarding Bypass

SSO users always have an `identifier`, so the onboarding check requires only
`fullname` for them — PAuS does not supply a phone number. Regular users
(Google or password, without an identifier) still need both `fullname` and
`phone_number` (0.1.30).

### Suspension Check

Both the Google and PAuS callbacks check `Accounts.is_manually_suspended?/1`
on the resolved user **before** a session is created — a suspended account is
redirected back to `/login` with the suspension reason, exactly as with
password login. Suspended users are also rejected per-request and per-mount by
the standard session machinery.

## Sign Out

PAuS sessions also terminate at the PAuS side: `VoileWeb.UserAuthPaus.sign_out/1`
clears the local session and redirects to the PAuS sign-out URL.
