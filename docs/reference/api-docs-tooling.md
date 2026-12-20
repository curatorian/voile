# API Docs Tooling: phoenix_swagger → open_api_spex

Status of the audit backlog item "Replace phoenix_swagger (unmaintained)" —
**evaluation done; migration scheduled as its own task.**

## Current state

- `phoenix_swagger` 0.8.5 + `ex_json_schema` 0.11.5 generate
  `priv/static/swagger.json` from `swagger_path`/`swagger_definitions`
  annotations in ~10 API v1 controllers.
- Served **dev-only** from `lib/voile_web/router.ex`
  (`/api/swagger` UI + `/api/swagger.json`). The spec never ships to prod,
  which caps the immediate risk of the unmaintained deps.
- One personal email (`chrisna.adhi@unpad.ac.id`) sits in the generated spec
  metadata (`swagger_info/0`) — dev-only but should be neutralized like the
  OAI admin email was.

## Evaluation

| Criterion | phoenix_swagger 0.8.5 | open_api_spex 3.x |
|---|---|---|
| Maintenance | Abandoned (last release 2023, no OTP 27/Phoenix 1.8 support guarantees) | Actively maintained |
| Spec format | Swagger 2.0 (deprecated standard) | OpenAPI 3.0/3.1 |
| Validation | `ex_json_schema` (also unmaintained) | Built-in plug validation with schemas |
| Annotation style | `swagger_path` macros inside controllers | `ApiSpec` DSL or `OpenApiSpex.schema` structs |
| Migration effort | — | Rebuild every `swagger_path` (~10 controllers); not drop-in |

## Recommendation

1. **Interim (this release): keep the pin** — `phoenix_swagger ~> 0.8` with the
   dev-only scope is acceptable; no runtime surface in production.
2. **Follow-up release:** migrate to `open_api_spex`:
   - define `ApiSpec` in `VoileWeb.ApiSpec` (schema structs for Transaction,
     Collection, Item, User, Fine…),
   - replace the ~10 `swagger_path`/`swagger_definitions` blocks,
   - swap the router dev scope for `OpenApiSpex.Plug.SwaggerUI` +
     `OpenApiSpex.Plug.RenderSpec`,
   - delete `phoenix_swagger` and `ex_json_schema` from deps.
3. **Verify:** `/api/swagger.json` content equivalent (paths/schemas/tags),
   swagger UI renders in dev, `mix test` untouched.
