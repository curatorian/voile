# Gmail API Reference

Reference page for the Gmail API sending path (`VOILE_MAILER_ADAPTER=gmail_api`). For
step-by-step setup, see [Gmail API Setup](gmail-api-setup.md) and
[Gmail API Quick Start](gmail-api-quickstart.md).

## Architecture

| Component | File | Role |
|-----------|------|------|
| `Voile.Mailer.GmailApiAdapter` | `lib/voile/mailer/gmail_api_adapter.ex` | Custom Swoosh adapter; sends messages through the Gmail API v1 (`gmail/v1/users/me/messages/send`) and auto-refreshes expired tokens |
| `Voile.Mailer.GmailAuth` | `lib/voile/mailer/gmail_auth.ex` | OAuth2 helper: authorization URL builder, code-for-token exchange, token refresh, and the interactive `interactive_setup/0` wizard |
| `VoileWeb.GmailCallbackController` | `lib/voile_web/controllers/gmail_callback_controller.ex` | Renders the OAuth2 callback page at `GET /auth/gmail/callback` (route defined in `lib/voile_web/router.ex`) |
| Runtime config | `config/runtime.exs` | Selects the adapter via `VOILE_MAILER_ADAPTER=gmail_api` and maps the `VOILE_GMAIL_*` environment variables |

### Environment variables

```bash
VOILE_MAILER_ADAPTER=gmail_api
VOILE_GMAIL_CLIENT_ID="your-client-id.apps.googleusercontent.com"
VOILE_GMAIL_CLIENT_SECRET="your-client-secret"
VOILE_GMAIL_REDIRECT_URI="https://yourdomain.com/auth/gmail/callback"
VOILE_GMAIL_ACCESS_TOKEN="ya29...."
VOILE_GMAIL_REFRESH_TOKEN="1//0g..."
```

### OAuth2 scope and callback

- The authorization requests the `https://www.googleapis.com/auth/gmail.send` scope only —
  read access to the mailbox is not requested.
- The Gmail callback (`/auth/gmail/callback`) is intentionally separate from the Google
  user-login callback (`/auth/google/callback`, handled by Assent). They serve different
  purposes and use different state handling.

## Token lifecycle

1. **Initial setup (one-time)** — run `Voile.Mailer.GmailAuth.interactive_setup()` in IEx
   (or `authorization_url/0` + `get_tokens/1` programmatically). Exchange the authorization
   code for `access_token` + `refresh_token`, then store both in your environment.
2. **Sending** — the adapter builds a MIME message, encodes it as raw base64url, and POSTs it
   to the Gmail API with the `access_token` as a Bearer token.
3. **Auto-refresh** — access tokens expire after ~1 hour. When the API returns a 401, the
   adapter logs a warning, calls Google's token endpoint with the `refresh_token`,
   `client_id` and `client_secret`, and retries the send with the new access token.
4. **When there is no access token at boot** — the adapter refreshes on the first send using
   the `refresh_token`.

!!! note
    Refreshed tokens are held in the running process' request, not persisted to disk. The
    `VOILE_GMAIL_REFRESH_TOKEN` is the long-lived credential; the access token is regenerated
    whenever needed.

## Troubleshooting

- **`invalid_grant` / malformed auth code** — the authorization code is single-use and
  expires after ~10 minutes; restart the interactive setup.
- **Tokens not refreshing** — verify `VOILE_GMAIL_REFRESH_TOKEN`, `VOILE_GMAIL_CLIENT_ID` and
  `VOILE_GMAIL_CLIENT_SECRET` are set, and that the logs show
  `[GmailApiAdapter] Got 401, attempting token refresh and retry...`. If refresh fails,
  re-run the interactive setup to obtain a new refresh token.
- **No route found for `GET /auth/gmail/callback`** — ensure `VOILE_GMAIL_REDIRECT_URI`
  matches the redirect URI registered in Google Cloud Console exactly (scheme, host, path).
- **Using the wrong callback** — if you see `BadMapError` or state-verification failures, the
  browser is hitting `/auth/google/callback` (user login) instead of `/auth/gmail/callback`
  (Gmail setup).

## See also

- [Gmail API Setup](gmail-api-setup.md)
- [Production Email Setup](production-setup.md)
- [Email Queue](email-queue.md)
