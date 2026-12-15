# OpenObserve Integration

Voile can ship structured logs and OpenTelemetry traces to OpenObserve. The integration is
optional and requires an external OpenObserve instance; nothing is sent when the relevant
environment variables are unset.

!!! warning "Metrics push was removed"
    PromEx and its metrics push were removed in **0.1.30**. The `VOILE_OPENOBSERVE_METRICS_URL`
    variable has no effect — remove it from your environment. See
    [Observability](index.md) for what is supported today.

## Environment variables

Set these variables in your runtime environment (or container environment file):

```bash
# Log shipping (activates the batched JSON log handler)
VOILE_OPENOBSERVE_LOGS_URL="https://<host>/api/<organization>/<stream>/_json"

# Credentials, shared by log shipping and trace export ("user:pass")
VOILE_OPENOBSERVE_AUTH="<username>:<password>"

# OpenTelemetry traces (optional)
VOILE_OTEL_EXPORTER_ENDPOINT="https://<host>/<otlp-traces-endpoint>"
VOILE_OPENOBSERVE_ORG="default"   # only used for trace export headers, defaults to "default"
```

### `VOILE_OPENOBSERVE_AUTH` format

The value must be `"<username>:<password>"`. It is split on the **first** `:` into
`username` and `password` (`config/runtime.exs`):

```elixir
[username, password] =
  System.get_env("VOILE_OPENOBSERVE_AUTH", ":")
  |> String.split(":", parts: 2)
```

The sender then performs HTTP Basic authentication with `username:password`. A colon inside
the password is allowed (only the first `:` separates user and password), but a username
cannot contain a colon. In OpenObserve these are typically the OpenObserve user email and its
password.

## Log shipping

When `VOILE_OPENOBSERVE_LOGS_URL` is set, Voile registers the OTP logger handler
`Voile.Logger.OpenObserveHandler` (implemented together with its GenServer sender
`Voile.Logger.OpenObserveSender` in `lib/voile/logger/open_observe_handler.ex`). Every log
event is handed to the sender, formatted as a JSON object, buffered, and shipped to the
OpenObserve `_json` ingest endpoint.

### Batch, flush and buffer configuration

Configuration lives in the application env `:voile, :open_observe_logs` and is populated from
environment variables in `config/runtime.exs`. Per-batch tuning is currently compile-time
defaults in the sender (environment overrides apply only where noted):

| Setting | Application env key | Default | Meaning |
|---------|--------------------|---------|---------|
| Ingest URL | `url` ← `VOILE_OPENOBSERVE_LOGS_URL` | — | `_json` ingest endpoint; must be set |
| Username | `username` ← `VOILE_OPENOBSERVE_AUTH` | — | First `:`-separated part of the auth value |
| Password | `password` ← `VOILE_OPENOBSERVE_AUTH` | — | Remainder of the auth value |
| Batch size | `batch_size` | `100` | Flush immediately when the buffer holds this many entries |
| Flush interval | `flush_interval` | `5_000` ms | Periodic flush timer (set in `config/runtime.exs`) |
| Buffer cap | `max_buffer_size` | `1_000` | Drop (and count) incoming logs while the buffer is full |
| Circuit threshold | `circuit_threshold` | `5` | Consecutive failed flushes before the circuit opens |
| Circuit reset delay | `circuit_reset_delay` | `30_000` ms | Time the circuit stays open before retrying |
| Heap cap | `max_heap_mb` | `100` MB | Sender process is killed and restarted above this heap |

### Behaviour

- **Batching** — entries are buffered and sent either when the buffer reaches
  `batch_size` or when the `flush_interval` timer fires, whichever comes first.
- **Buffer cap** — if the buffer reaches `max_buffer_size` (e.g. because OpenObserve is slow
  or unreachable), new entries are dropped and counted; the total is reported in an `info`
  log after the next successful flush.
- **Circuit breaker** — after `circuit_threshold` (5) consecutive flush failures the circuit
  opens: the buffer is discarded and incoming logs are dropped for `circuit_reset_delay`
  (30 s). A single successful flush resets the failure counter.
- **Heap cap** — the sender sets a `max_heap_size` of 100 MB; a pathological spike kills the
  process, which the supervisor restarts with a clean heap.
- **Entry size cap** — report maps are inspected with `limit: 50, printable_limit: 10_000`,
  so a single oversized log event cannot grow the batch arbitrarily.

Each shipped entry is a JSON object with `_timestamp` (ISO-8601), `level`, `log`,
`application`, `module`, `function`, `line`, `node`, `request_id`, and — when present — the
Google Cloud trace metadata `trace_id`/`span_id`.

## 0.1.44 hardening

The sender was hardened in 0.1.44 so a misbehaving OpenObserve endpoint can never take the
application down:

- **Async sends** — HTTP flushes run under `Voile.TaskSupervisor`
  (`Task.Supervisor.start_child`), never inside the logging path or the GenServer itself.
- **15-second safety timeout** — every flush arms a `@flush_timeout_ms` (15 s) timeout; if the
  task neither succeeds nor reports back, the flush is treated as a failure and stale results
  are ignored.
- **Buffer cap and drop accounting** — see the table above; a single warning is logged when
  the cap is first hit, and dropped totals are reported after recovery.
- **Circuit breaker** — opens after 5 consecutive failures (`circuit_threshold`), stays open
  for 30 s (`circuit_reset_delay`), then retries automatically.
- **`max_heap_size`** — 100 MB hard cap on the sender process heap.

## Production logging context

Log shipping composes with the production structured JSON logging
(`LoggerJSON.Formatters.GoogleCloud`, configured in `config/prod.exs`): the formatter
serialises each event with full metadata, and the OpenObserve handler then forwards the event
as a compact JSON object. In development the GoogleCloud formatter is not applied; the
OpenObserve handler formats messages itself and still works.

## Verifying the setup

1. Confirm the ingest URL is reachable from the Voile container
   (`curl -u '<user>:<pass>' <url>` returns an OpenObserve response).
2. Restart Voile and generate traffic.
3. Query the stream in the OpenObserve UI; log entries should appear within a few seconds
   (flush interval) or after ~100 entries (batch size).
4. If entries stop arriving while the app is healthy, check the application logs for
   `[OpenObserveSender]` warnings — "Circuit breaker opened" means OpenObserve was unreachable
   five times in a row and ingestion paused for 30 s.

## See also

- [Observability overview](index.md)
