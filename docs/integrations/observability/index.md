# Observability and Monitoring

As of **0.1.30**, PromEx has been removed and Voile no longer pushes metrics to any external
metrics backend. Observability today is based on **structured logging** with optional
**distributed tracing**. All integrations are opt-in and controlled by environment variables —
when nothing is set, Voile runs with zero observability overhead.

## What is supported today

| Capability | Configuration | Destination |
|------------|---------------|-------------|
| Structured JSON logging (production) | Enabled by default in production (`config/prod.exs`) | Google Cloud Logging |
| Log shipping to OpenObserve | `VOILE_OPENOBSERVE_LOGS_URL` | OpenObserve JSON ingest API |
| OpenTelemetry trace export | `VOILE_OTEL_EXPORTER_ENDPOINT` | Any OTLP/HTTP endpoint (e.g. OpenObserve) |
| Local in-app metrics | Always on | Phoenix LiveDashboard at `/dashboard` |

## Structured JSON logging

In production (`config/prod.exs`) the default OTP logger handler is replaced with a structured
JSON formatter:

```elixir
config :logger, :default_handler, formatter: {LoggerJSON.Formatters.GoogleCloud, metadata: :all}
```

This emits every log line as a single JSON object in the
[Google Cloud Logging structured log format](https://cloud.google.com/logging/docs/structured-logging),
carrying the full OTP logger metadata (module, function, line, request id, trace id, ...).

Because log entries are JSON objects on stdout, they are picked up automatically by:

- **Google Cloud Logging** — deploy the app to GKE/Cloud Run/Compute Engine with the Ops agent
  and logs appear as queryable, structured records (severity, source location, trace, span).
- **Container runtimes** (Podman/Docker/k3s) — `podman logs` and `kubectl logs` return
  machine-parseable JSON instead of plain text.

In development the formatter is not applied; logs are plain text.

## OpenObserve log shipping

Setting `VOILE_OPENOBSERVE_LOGS_URL` attaches the
`Voile.Logger.OpenObserveHandler` OTP logger handler, which batches log events and ships them
to OpenObserve's `_json` ingest endpoint over HTTP.

```bash
VOILE_OPENOBSERVE_LOGS_URL="https://<host>/api/<org>/<stream>/_json"
VOILE_OPENOBSERVE_AUTH="<username>:<password>"
```

The sender is a hardened GenServer with batching, a buffer cap, a circuit breaker and a heap
limit — see the [OpenObserve integration guide](openobserve.md) for the full knob list and
behaviour.

## OpenTelemetry traces

Setting `VOILE_OTEL_EXPORTER_ENDPOINT` (in `config/runtime.exs`) configures the
`opentelemetry_exporter` application to export spans over OTLP/HTTP (protobuf):

```bash
VOILE_OTEL_EXPORTER_ENDPOINT="https://<host>/<otlp-traces-endpoint>"
VOILE_OPENOBSERVE_AUTH="<username>:<password>"   # sent as Basic auth on trace exports
VOILE_OPENOBSERVE_ORG="default"                  # optional, defaults to "default"
```

```elixir
config :opentelemetry_exporter,
  otlp_protocol: :http_protobuf,
  otlp_endpoint: System.get_env("VOILE_OTEL_EXPORTER_ENDPOINT"),
  otlp_headers: [
    {"Authorization", "Basic " <> Base.encode64(System.get_env("VOILE_OPENOBSERVE_AUTH", ""))},
    {"organization", System.get_env("VOILE_OPENOBSERVE_ORG", "default")}
  ]

config :opentelemetry, :processors,
  otel_batch_processor: %{exporter: {:opentelemetry_exporter, %{}}}
```

When the endpoint is not set, traces are explicitly disabled
(`config :opentelemetry, traces_exporter: :none`).

!!! note
    `VOILE_OPENOBSERVE_AUTH` and `VOILE_OPENOBSERVE_ORG` are shared between trace export and
    (for auth) log shipping. See the OpenObserve guide for the exact `user:pass` format.

## Local metrics (LiveDashboard)

Voile still collects local telemetry metrics (`lib/voile_web/telemetry.ex`) and renders them in
the built-in [Phoenix LiveDashboard](https://hexdocs.pm/phoenix_live_dashboard/Phoenix.LiveDashboard.html)
at `/dashboard`. These metrics exist only inside the running node — there is no Prometheus
endpoint and no external metrics push. Use OpenObserve (logs + traces) if you need external
monitoring.

## What is no longer supported

- **PromEx** was removed in 0.1.30. `Voile.PromEx` does not exist, and
  `VOILE_OPENOBSERVE_METRICS_URL` has no effect — remove it from your environment.
- There is no Prometheus `/metrics` scrape endpoint.

## Future tools

Support for additional observability backends (Prometheus/Grafana, Loki, Datadog, New Relic)
may be added in the future. OpenTelemetry trace export already covers any OTLP-compatible
backend.

## Getting started

1. Provision an OpenObserve instance (or any OTLP endpoint for traces).
2. Set the environment variables from the
   [OpenObserve integration guide](openobserve.md).
3. Restart Voile and verify logs and/or traces arrive in your backend.

## See also

- [OpenObserve integration](openobserve.md)
- [Deployment](../../deployment/index.md)
