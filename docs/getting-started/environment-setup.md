# Environment Configuration Guide

VOILE reads its configuration from environment variables. Most variables are
prefixed with `VOILE_`, and every environment is configured in the code:
`config/dev.exs` for local development, `config/runtime.exs` for production
(and release builds).

## Environment Files

The repository ships three files at the root:

| File                | Purpose                                                        |
| ------------------- | -------------------------------------------------------------- |
| `.env`              | Your active environment (loaded into your shell; not committed) |
| `.env.example`      | Development template with all supported variables              |
| `.env.prod.example` | Production template                                            |

!!! note
    There are no `.env.dev`, `.env.local`, or `.env.prod` files. Copy
    `.env.example` to `.env` for development, or `.env.prod.example` to your
    production environment file, and edit the values.

To start development with a custom environment file:

```bash
# Create your local environment
cp .env.example .env
# Edit .env with your values

# Load it into your shell, then run the app
set -a; source .env; set +a
mix phx.server
```

## Container Workflows

There are no `podman-compose*.yml` files. Container-based builds and
deployments use:

- `Containerfile` — production image
- `Containerfile.dev` — development image
- `scripts/deploy.sh` — build and deploy helper script

See the [Deployment guides](../deployment/index.md) for the full container
workflow.

## Core Variables

### Development (`config/dev.exs`)

PostgreSQL connection — all have safe defaults for local development:

| Variable                 | Default       |
| ------------------------ | ------------- |
| `VOILE_POSTGRES_USER`    | `postgres`    |
| `VOILE_POSTGRES_PASSWORD`| `postgres`    |
| `VOILE_POSTGRES_HOSTNAME`| `localhost`   |
| `VOILE_POSTGRES_DB`      | `voile_dev`   |

Server:

| Variable | Default  |
| -------- | -------- |
| `PORT`   | `4000`   |

Single sign-on (optional — enables the corresponding login buttons):

| Variable                    | Purpose                        |
| --------------------------- | ------------------------------ |
| `VOILE_GOOGLE_CLIENT_ID`    | Google OAuth client ID         |
| `VOILE_GOOGLE_CLIENT_SECRET`| Google OAuth client secret     |
| `VOILE_GOOGLE_REDIRECT_URI` | e.g. `http://localhost:4000/auth/google/callback` |
| `VOILE_PAUS_CLIENT_ID`      | PAuS SSO client ID             |
| `VOILE_PAUS_CLIENT_SECRET`  | PAuS SSO client secret         |
| `VOILE_PAUS_REDIRECT_URI`   | e.g. `http://localhost:4000/auth/paus/callback`    |

SLiMS data migration source (MySQL/MariaDB, optional):

| Variable               | Default        |
| ---------------------- | -------------- |
| `VOILE_MYSQL_HOSTNAME` | `localhost`    |
| `VOILE_MYSQL_PORT`     | `3306`         |
| `VOILE_MYSQL_USERNAME` | `root`         |
| `VOILE_MYSQL_PASSWORD` | (empty)        |
| `VOILE_MYSQL_DATABASE` | `slims_gold`   |

Gmail API mailer in development (only when `VOILE_MAILER_ADAPTER=gmail_api`):
`VOILE_GMAIL_ACCESS_TOKEN`, `VOILE_GMAIL_REFRESH_TOKEN`,
`VOILE_GMAIL_CLIENT_ID`, `VOILE_GMAIL_CLIENT_SECRET`, `VOILE_GMAIL_REDIRECT_URI`.

### Production (`config/runtime.exs`)

Required:

| Variable                 | Purpose                                              |
| ------------------------ | ---------------------------------------------------- |
| `DATABASE_URL` (or `VOILE_DATABASE_URL`) | Ecto database URL, e.g. `ecto://USER:PASS@HOST/DB` |
| `VOILE_SECRET_KEY`       | Secret key base (generate with `mix phx.gen.secret`) |
| `VOILE_TURNSTILE_SITE_KEY` | Cloudflare Turnstile site key                      |
| `VOILE_TURNSTILE_SECRET_KEY` | Cloudflare Turnstile secret key                  |

Optional:

| Variable                     | Purpose                                    |
| ---------------------------- | ------------------------------------------ |
| `PHX_HOST`                   | Public hostname (default `example.com`)    |
| `PORT`                       | HTTP port (default `4000`)                 |
| `PHX_SERVER`                 | Set to start the endpoint in release mode  |
| `POOL_SIZE`                  | DB pool size (default `10`)                |
| `ECTO_IPV6`                  | `true` to connect to the DB over IPv6      |
| `DNS_CLUSTER_QUERY`          | DNS cluster query for `dns_cluster`        |

Email (`VOILE_MAILER_ADAPTER` selects the backend):

| Adapter      | Variables                                                          |
| ------------ | ------------------------------------------------------------------ |
| `smtp`       | `VOILE_SMTP_RELAY`, `VOILE_SMTP_PORT`, `VOILE_SMTP_USERNAME`, `VOILE_SMTP_PASSWORD`, `VOILE_SMTP_SSL` |
| `gmail_api`  | `VOILE_GMAIL_ACCESS_TOKEN`, `VOILE_GMAIL_REFRESH_TOKEN`, `VOILE_GMAIL_CLIENT_ID`, `VOILE_GMAIL_CLIENT_SECRET`, `VOILE_GMAIL_REDIRECT_URI` |
| `mailgun`    | `VOILE_MAILGUN_API_KEY`, `VOILE_MAILGUN_DOMAIN`                    |
| `sendgrid`   | `VOILE_SENDGRID_API_KEY`                                           |

File storage — set `VOILE_S3_ACCESS_KEY_ID` to switch from local storage to S3:

| Variable                     | Purpose                                    |
| ---------------------------- | ------------------------------------------ |
| `VOILE_S3_ACCESS_KEY_ID`     | S3 access key (enables S3 adapter)         |
| `VOILE_S3_SECRET_ACCESS_KEY` | S3 secret key                              |
| `VOILE_S3_BUCKET_NAME`       | Bucket name (default `glam-storage`)       |
| `VOILE_S3_REGION`            | Region (default `us-east-1`)               |
| `VOILE_S3_PUBLIC_URL`        | Public base URL for served files           |
| `VOILE_S3_PUBLIC_URL_FORMAT` | URL format template                        |

Payments (Xendit): `VOILE_XENDIT_API_KEY`, `VOILE_XENDIT_WEBHOOK_TOKEN`.

OAuth (same variables as development: `VOILE_GOOGLE_*`, `VOILE_PAUS_*`) —
loaded at runtime so release builds receive them.

OAI-PMH: `OAI_REPOSITORY_ID` (repository identifier), `OAI_ADMIN_EMAIL`
(fallback for the `app_contact_email` setting).

## Observability (Optional)

Observability is fully env-gated: with none of these set, the app runs with
zero monitoring overhead.

| Variable                        | Purpose                                        |
| ------------------------------- | ---------------------------------------------- |
| `VOILE_OTEL_EXPORTER_ENDPOINT`  | OpenTelemetry OTLP/HTTP endpoint for traces    |
| `VOILE_OPENOBSERVE_AUTH`        | Basic-auth credential for the OTLP endpoint    |
| `VOILE_OPENOBSERVE_ORG`         | OpenObserve organization (default `default`)   |
| `VOILE_OPENOBSERVE_LOGS_URL`    | OpenObserve JSON ingest URL for log shipping   |

## Important Notes

1. **Never commit** `.env` or any file containing real credentials.
2. **Always commit** `.env.example` / `.env.prod.example` as templates.
3. `VOILE_SECRET_KEY` is production-only — development uses a checked-in dev
   value in `config/dev.exs` that must never be reused outside development.
4. The full annotated list of supported variables lives in `.env.example`.
