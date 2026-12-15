# Clearance Letters

The clearance letter module (introduced in 0.1.22–0.1.23) issues **"bebas
perpustakaan"** letters — official statements that a member has no outstanding
library obligations (no unpaid fines, no active loans, and optionally no active
locker session). Letters carry a unique number and a member snapshot, and can
be verified publicly via a QR code.

## Context & Schema

- **Context:** `Voile.Clearance` (`lib/voile/clearance.ex`)
- **Schema:** `Voile.Schema.Library.ClearanceLetter`
  (`lib/voile/schema/library/clearance_letter.ex`) — table `clearance_letters`

Each letter stores:

| Field | Meaning |
|-------|---------|
| `letter_number` | Formatted number, e.g. `12/2026` (unique) |
| `sequence_number` | Running sequence (unique) |
| `identifier` | The member identifier the letter was issued for |
| `member_snapshot` | JSONB snapshot: `identifier`, `fullname`, `department`, `node_name` |
| `generated_at` | When the letter was generated |
| `is_revoked` / `revoked_at` / `revoke_reason` / `revoked_by_id` | Revocation audit |

## Routes

### Dashboard (staff)

| Route | Module | Purpose |
|-------|--------|---------|
| `/manage/members/clearance` | `Dashboard.Members.Clearance.Index` | Paginated letter list |
| `/manage/members/clearance/verify` | `Dashboard.Members.Clearance.Verify` | Verify a letter number/identifier |
| `/manage/members/clearance/settings` | `Dashboard.Members.Clearance.Settings` | Letter text, institution & signer settings |
| `/manage/members/clearance/:id` | `Dashboard.Members.Clearance.Show` | Letter detail / revocation |

### Public & member-facing

| Route | Module | Purpose |
|-------|--------|---------|
| `/clearance/surat/:uuid` | `Frontend.Clearance.ShowLetter` | Public letter page (no auth) |
| `/clearance/surat/:uuid/qrcode` | `Frontend.ClearanceQrController` | QR code image for the letter |
| `/atrium/clearance` | `Frontend.Atrium.Clearance.Index` | Member's own clearance page (requires login) |
| `/atrium/clearance/verify` | `Frontend.Atrium.Clearance.Verify` | Public verification page |

The public letter page includes a **QR verification code** so anyone can check
the letter's authenticity without logging in.

## Issuing a Letter

### Eligibility

`Voile.Clearance.check_eligibility/1` runs three checks:

1. **No unpaid fines** (`Circulation.count_member_unpaid_fines/1`)
2. **No active loans** (`Circulation.count_list_active_transactions/1`)
3. **No active locker session** (only checked when the Locker & Luggage
   plugin is loaded)

The feature must be enabled via the `clearance_feature_enabled` system setting
(`Voile.Clearance.feature_enabled?/0`).

### Letter number

Each generated letter takes the next value from the `clearance_letter_sequence`
setting and formats it through `clearance_number_format` (default `{N}/{YEAR}`,
where `{N}` is the sequence and `{YEAR}` the current year). Sequence and
letter number are unique-constrained at the database level.

### Reusing an existing letter

A member can only have one active letter. `generate_letter/1` (and
`generate_letter_for_member/2`) return `{:error, :already_exists, letter}` with
the existing non-revoked letter instead of creating a duplicate.

### Custom identifier & external lookup

Super admins can issue a letter for a **custom identifier**
(`generate_letter_for_member/2`) — useful when the member has previously
requested clearance under a different student/staff number. The member
snapshot (`build_member_snapshot/2`) enriches the letter with `fullname`,
`department`, and `node_name`; when an external student API is configured
(`VOILE_UNPAD_VISITOR_SOURCE` env or `:external_user_api_url` config), name and
department are looked up from that external service, and the node name is
resolved from the UNPAD faculty list.

## Settings (`/manage/members/clearance/settings`)

Settings are stored as system settings (keys prefixed `clearance_`):

| Setting | Key |
|---------|-----|
| Feature enabled | `clearance_feature_enabled` |
| Number format | `clearance_number_format` (default `{N}/{YEAR}`) |
| Sequence | `clearance_letter_sequence` |
| Body text | `clearance_body_text` (HTML allowed) |
| Closing text | `clearance_closing_text` |
| Institution name / subtitle / address / phone / email | `clearance_institution_*` |
| City | `clearance_city` |
| Signer name / NIP / title | `clearance_signer_*` |
| Signature image | `clearance_signature_image` |
| Eligible member types | `clearance_eligible_member_types` (comma-separated slugs, default `member_verified`) |

The **institution logo** shown on the letter comes from the global
`app_logo_url` system setting (with a built-in fallback image), not a
clearance-specific setting.

## List & Search

`Voile.Clearance.list_letters_paginated/3` returns `{letters, total,
total_pages}` with:

- **Pagination** (page + per-page)
- **Search** — fuzzy match on letter number, member fullname, or member identifier
- **Node scoping** — `node_id` option restricts results to members of that node

## Revocation

`Voile.Clearance.revoke_letter/3` marks a letter revoked with timestamp,
reason, and revoking user. Revoked letters stop satisfying the "one active
letter" rule, so a new letter can be generated afterwards.
