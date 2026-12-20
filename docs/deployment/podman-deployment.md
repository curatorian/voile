# Podman Deployment Guide

This guide covers the container images VOILE ships and the details of running
them with Podman. The everyday workflow is driven by the scripts in `scripts/`
(see [Deployment Overview](index.md)); this page documents what those scripts
do under the hood, which is useful when running Podman manually or
troubleshooting.

## Prerequisites

- Podman installed (no podman-compose — it is not used by this repository)
- A `.env.prod` file in the project root, copied from `.env.prod.example`

## The Two Containerfiles

### `Containerfile` — production release

Multi-stage build:

1. **Builder stage** — `hexpm/elixir:1.19.1-erlang-27.3.4.3-debian-bookworm-20251103-slim`
   (version args are overridable at build time):
   - `MIX_ENV=prod`
   - copies `mix.exs`/`mix.lock` and `config/` first for dependency layer caching
   - `mix deps.get && mix deps.compile`
   - fetches heroicons for the Tailwind build (`HEROICONS_TAG` build arg)
   - `mix compile`, `mix assets.deploy`, `mix release`

2. **Final stage** — `debian:bookworm-slim` runtime:
   - installs `libstdc++6`, `openssl`, `libncurses5`, locales,
     `ca-certificates`, `postgresql-client`
   - copies the release from the builder into `/app` **and** the `scripts/`
     directory
   - creates a non-root `voile` user (UID/GID 1000) and chowns `/app`
   - **command: `/app/bin/server`** (which starts the release with
     `PHX_SERVER=true` semantics)

Build it the way the scripts do:

```bash
podman build -t voile:latest -f Containerfile .
```

### `Containerfile.dev` — development

A `MIX_ENV=dev` image based on the same builder image, intended to be run with
the source code **volume-mounted**. It exposes port 4000 and its command is
`sh -c "mix deps.get && mix ecto.setup && mix phx.server"`.

!!! note

    The dev image is a plain single-stage image for volume-mounted development;
    it is not used by the deployment scripts.

## Runtime Environment

The app container is started with (from `scripts/deploy.sh` / `update_*.sh`):

```bash
podman run -d \
  --name voile-app \
  --pod voile-pod \
  --restart unless-stopped \
  --env-file .env.prod \
  -e PHX_SERVER=true \
  -e DATABASE_HOST=localhost \
  -e DATABASE_PORT=5432 \
  -v /data/voile/uploads:/app/priv/static/uploads:Z \
  -v /data/voile/uploads:/app/lib/voile-<version>/priv/static/uploads:Z \
  -v /data/voile/images:/app/priv/static/images:Z \
  -v /data/voile/sfx:/app/priv/static/sfx:Z \
  voile:latest
```

Required environment variables (all can live in `.env.prod`):

| Variable | Purpose |
|----------|---------|
| `VOILE_DATABASE_URL` (or `DATABASE_URL`) | Database connection; required by `config/runtime.exs` in prod |
| `VOILE_SECRET_KEY` | Signs/encrypts session cookies — generate with `mix phx.gen.secret` |
| `PHX_HOST`, `PORT`, `PHX_SERVER` | Hostname and listener port (default 4000) |
| `VOILE_POSTGRES_USER` / `VOILE_POSTGRES_PASSWORD` / `VOILE_POSTGRES_DB` | Used by the scripts when starting the PostgreSQL container |
| `VOILE_TURNSTILE_SITE_KEY` / `VOILE_TURNSTILE_SECRET_KEY` | Required in prod (Cloudflare Turnstile) |

!!! note "Secret key variable name"

    In `config/runtime.exs` (the prod block) the secret is read from
    **`VOILE_SECRET_KEY`** — that is the primary and only variable the code
    reads. The `raise` message text still mentions `SECRET_KEY_BASE` (and
    `.env.prod.example` carries a `SECRET_KEY_BASE` line), but no code reads
    it; set `VOILE_SECRET_KEY`.

## Database Setup Through the Release

Migrations (and database creation, seeds, imports) run inside the app
container through the release, not via Mix on the host:

```bash
# inside the voile-app container
/app/bin/voile eval 'Voile.Release.create_database()'
/app/bin/voile eval 'Voile.Release.migrate()'
/app/bin/voile eval 'Voile.Release.seed()'
/app/bin/voile rpc   'Voile.Release.import_data()'
```

`Voile.Release` (defined in `lib/voile/release.ex`) implements
`create_database/0`, `migrate/0`, `seed/0`, `import_data/1`, and
`rollback/2`, with retry/backoff so a database that is still starting up does
not abort the deployment. The update scripts (`update_simple.sh`,
`update_full.sh`) run `Voile.Release.migrate()` against the **new** image while
the old container keeps serving traffic.

## Version-Agnostic Release App Directory

### Pulling versioned images from GHCR (CI-built)

Every version tag triggers a registry build — no local image build needed on
the server:

```bash
# One-time per release: tag and push from the dev machine
git tag v0.1.58 && git push origin v0.1.58

# On the server: pull the exact version (plus 0.1 minor and latest)
podman pull ghcr.io/curatorian/voile:0.1.58
```

The workflow (`.github/workflows/release-image.yml`) fails if the tag version
does not match `@version` in `mix.exs`, so an image can never ship with a
mismatched release version. Each push also tags `major.minor` and `latest`.
To mirror the image to quay.io instead, add `REGISTRY_SECRET`-style
login steps in the workflow and swap the `images:` value — the build and
tagging steps are registry-agnostic.

### Local (release-app directory resolution)

Since **v0.1.50**, all deploy/update/manage scripts resolve the release's
actual app directory from the image instead of hardcoding
`/app/lib/voile-<version>`:

```bash
# resolve_app_lib_dir() — present in deploy.sh, update_*.sh, manage.sh
podman run --rm --entrypoint sh "$img" -c 'ls -d /app/lib/voile-* | head -1'
```

The resolved path (e.g. `/app/lib/voile-0.1.55`) is used for the uploads
volume mount alongside `/app/priv/static/uploads`. If introspection fails, the
scripts fall back to the version parsed from `mix.exs`.

!!! tip "Why this matters for rollbacks"

    A rollback image (e.g. `voile:backup-20241229-143025`) usually contains a
    **different** Mix release version than the current build. Because the app
    directory is resolved from whichever image is actually being started, the
    static-file volume mounts keep working after a rollback instead of
    pointing at a nonexistent `/app/lib/voile-<other-version>` path.

## Running PostgreSQL Manually

The scripts use PostgreSQL 15 with data on `/data/voile/postgres`:

```bash
podman run -d \
  --name voile-db \
  --pod voile-pod \
  --restart unless-stopped \
  -e POSTGRES_USER=voile \
  -e POSTGRES_PASSWORD=... \
  -e POSTGRES_DB=voile_prod \
  -v /data/voile/postgres:/var/lib/postgresql/data:Z \
  docker.io/library/postgres:15
```

The app connects to it via `localhost` (same pod/network namespace), hence
`DATABASE_HOST=localhost`.

## Logging & Observability

- Production logs are **structured JSON** (`LoggerJSON.Formatters.GoogleCloud`
  formatter, Google Cloud Logging–compatible) — see `config/prod.exs`.
- When `VOILE_OPENOBSERVE_LOGS_URL` is set, logs are additionally shipped to
  the OpenObserve JSON ingest API by `Voile.Logger.OpenObserveHandler`
  (configured in `config/runtime.exs` along with the OpenTelemetry trace
  exporter via `VOILE_OTEL_EXPORTER_ENDPOINT`).
- View container logs with `podman logs -f voile-app` or
  `./scripts/manage.sh logs`.

## Troubleshooting

### Container exits immediately

```bash
podman logs voile-app --tail 100
```

Most common causes: missing `VOILE_SECRET_KEY` or `VOILE_DATABASE_URL`
(required and raised on at boot), wrong `PHX_HOST` origin check.

### Database connection issues

```bash
podman exec voile-db pg_isready -U voile
./scripts/manage.sh logs-db
```

The release's `Voile.Release.migrate()` retries with backoff if the database
is not ready yet, so a slow Postgres start usually resolves itself.

### SELinux volume permission errors

Podman labels volumes for SELinux — the scripts always append `:Z` to volume
mounts. Keep that flag if you hand-craft `podman run` commands.

### Port 4000 already in use

Change the pod's port mapping (`podman pod create -p 4001:4000 ...`) or stop
the conflicting service before running `deploy.sh`.

## Production Checklist

- [ ] `VOILE_SECRET_KEY` generated with `mix phx.gen.secret`
- [ ] Secure database password (not the defaults from the examples)
- [ ] `PHX_HOST` set to your domain
- [ ] TLS in front of the app (reverse proxy) — the endpoint expects HTTPS
- [ ] Database backups scheduled (`./scripts/manage.sh backup-db`)
- [ ] Migrations tested before swapping containers (the safe-update scripts
      do this automatically)
- [ ] OpenObserve / OpenTelemetry endpoints configured (optional)

## Related

- [Deployment Overview](index.md) — script-based workflow, update & rollback
- [CI & Manual Deployment](ci-deploy.md) — what is automated (docs only)
- [Podman Documentation](https://docs.podman.io/)
