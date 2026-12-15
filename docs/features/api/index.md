# API v1 Reference

VOILE exposes a token-authenticated JSON API under `/api/v1`, a public
OAI-PMH endpoint, and a public Digital Collections API. This page documents
the API surface factually.

## Authentication

API access is authenticated with **user API tokens** (schema
`Voile.Schema.System.UserApiToken`, table `user_api_tokens`,
`lib/voile/schema/system/user_api_token.ex`):

- Tokens are stored **hashed** (SHA-256); the plaintext value is shown once at
  creation time.
- Each token has a name, description, scopes, optional expiry date
  (`expires_at`), optional IP whitelist, and can be revoked (`revoked_at`).
- Usage is tracked (`last_used_at`, `last_used_ip`).

### Scopes

Available scopes (`UserApiToken.available_scopes/0`):

| Scope | Grants |
|-------|--------|
| `read` | Read access |
| `write` | Write access |
| `delete` | Delete access |
| `admin` | Implies every scope |
| `users:read` | User listing/reading |
| `users:write` | User writing |

### Passing the token

Provide the token either as a `token` query parameter or as an
`Authorization: Bearer <token>` header. Requests without a valid,
unexpired, non-revoked token are rejected.

## Rate Limiting & Authorization

Requests to `/api/v1` pass through the `:api_authenticated` pipeline
(`lib/voile_web/router.ex`):

- `VoileWeb.Plugs.APIRateLimiter` — runs **before** authentication so failed
  authentication attempts are throttled too. Default limits: 100 requests per
  minute unauthenticated, 1000 requests per minute for authenticated clients.
- `VoileWeb.Plugs.APIAuthorization` — resolves the token, checks its scopes
  against the endpoint's requirements.

## Endpoints

### Public (no token required)

| Endpoint | Description |
|----------|-------------|
| `GET /api/` | API information |
| `GET /api/oai` (also `POST`) | OAI-PMH endpoint (harvesting protocol for metadata exposure) |
| `GET /api/search` | JSON search endpoint used by the public catalog |

### Token-authenticated (`/api/v1`)

| Endpoint | Methods | Description |
|----------|---------|-------------|
| `/api/v1/collections` | index, show, create, update, delete | Collections |
| `/api/v1/items` | index, show, create, update, delete | Catalog items |
| `/api/v1/fines` | index, show, create, update, delete | Fines |
| `/api/v1/users` | index, show | Users (read-only) |
| `/api/v1/circulation/:identifier` | show | Member circulation summary |
| `/api/v1/circulation/:identifier/transactions` | show | Member's transactions |
| `/api/v1/circulation/:identifier/history` | show | Member's circulation history |
| `/api/v1/circulation/:identifier/fines` | show | Member's fines |
| `/api/v1/circulation_history` | index, show, create, update, delete | Circulation history records |
| `/api/v1/collection_types` | index | Collection types |
| `/api/v1/collection_types/details` | index | Collection type details |
| `/api/v1/units` | index | Units / faculties / nodes |
| `/api/v1/tokens` | index, create, show, update, delete | Manage API tokens |
| `/api/v1/tokens/:id/rotate` | create | Rotate a token |

## Digital Collections API (0.1.55)

A token-authenticated read-only API for **published collections that carry
digital attachments** (e-books and similar readable files). Implemented in
`VoileWeb.API.V1.DigitalCollections.DigitalCollectionApiController`
(`lib/voile_web/controllers/api/v1/digital_collections/`).

### `GET /api/v1/digital-collections`

Lists published digital collections, paginated.

Query parameters:

| Parameter | Type | Notes |
|-----------|------|-------|
| `page` | integer | Page number (default 1) |
| `limit` | integer | Items per page (default 10, max 100) |
| `search` | string | Matches title, collection code, creator name |
| `unit_id` | integer | Filter by organizing unit/node (faculty) |
| `file_type` | string | Attachment file type filter; default `document`; one of `document`, `image`, `video`, `audio`, `software`, `archive`, `other`, `all` |
| `access_level` | string | `public`, `limited`, or `restricted` |

Response: `data` array of digital collections (each with `primary_attachment`
and `attachments_count`) plus a `pagination` object
(`page_number`, `page_size`, `total_pages`, `total_count`).

### `GET /api/v1/digital-collections/:id`

Returns a single published digital collection with its **full attachment
list** and collection metadata (metadata fields, resource class/type, creator,
unit), or `404` when the collection does not exist, is not published, or has
no matching digital attachments.

### Access guarantees

- Only **published** collections with at least one **non-embargoed** digital
  attachment are listed; drafts and embargoed attachments are excluded.
- File access is exposed only through **ACL-respecting relative URLs**:
  - `reader_url` — the e-book reader path (e.g. `/ebooks/view?id=<attachment_id>`)
  - `download_url` — the ACL-enforcing download endpoint
    (`/attachments/<attachment_id>/download`)
- Raw storage URLs (S3/local paths) are **never** returned by the API; the
  download endpoint enforces access control and embargo dates before serving
  any bytes.

## API Token Management Endpoints

Tokens are managed both from the dashboard
(`/manage/settings/api_manager`) and via the API itself under
`/api/v1/tokens` (list, create, show, update, delete, rotate).

## OpenAPI / Swagger

A Swagger UI is available at **`/api/swagger`** in development, backed by
`/api/swagger.json`. Regenerate the spec after changing endpoint definitions:

```bash
mix phx.swagger.generate
```

Swagger tag metadata is declared in `VoileWeb.Router.swagger_info/0`.

## Related Documentation

- [Attachments: presign & download pipeline](../attachments/presign.md) — how
  `download_url` serves files
- [OAI-PMH](../oai-pmh/index.md) — metadata harvesting
