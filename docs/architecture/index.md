# Architecture

This section provides an overview of VOILE's system architecture, data flow patterns, and design decisions.

## Overview

VOILE is built on the **Elixir/Phoenix** stack, leveraging the BEAM virtual machine for high concurrency, fault tolerance, and real-time capabilities. The application follows Phoenix conventions with LiveView for interactive UIs and Ecto for database interactions.

## Documentation

### Architecture Overview

Comprehensive documentation of the system architecture, including module families, data flow, and user journeys.

[Read the Architecture Overview →](overview.md)

**Key Topics:**

- System architecture layers
- Module family structure (Catalog, Circulation, etc.)
- Data flow diagrams
- Database relationships
- State management patterns
- Performance considerations

### Data Flow Diagrams

Visual diagrams showing how data flows through the system, including LiveView streams and attachment handling.

[View Data Flow Diagrams →](data-flow.md)

**Key Topics:**

- Client-server data flow
- Storage adapters (local vs. S3 presigned uploads)
- LiveView stream management for collections

## Technology Stack

### Backend

| Technology | Version | Purpose |
|------------|---------|---------|
| Elixir | ~> 1.18 | Programming language |
| Phoenix | ~> 1.8 | Web framework |
| Phoenix LiveView | - | Real-time UI |
| Ecto | - | Database wrapper |
| PostgreSQL | 14+ | Primary database |

**Background work** runs on custom supervised schedulers rather than a job queue:

- `Voile.Task.LoanReminderScheduler` (`lib/voile/task/loan_reminder_scheduler.ex`) — GenServer that checks loans due soon (default reminder days `3, 1`, configurable via `VOILE_LOAN_REMINDER_DAYS`) and enqueues reminder emails
- `Voile.Task.SuspensionExpiryScheduler` (`lib/voile/task/suspension_expiry_scheduler.ex`) — GenServer that automatically lifts expired suspensions daily
- `Voile.Notifications.EmailQueue` (`lib/voile/notifications/email_queue.ex`) — rate-limited, retrying async email queue with bounded size

### Observability

| Technology | Purpose |
|------------|---------|
| OpenTelemetry | Distributed traces, exported via OTLP/HTTP to the endpoint in `VOILE_OTEL_EXPORTER_ENDPOINT` |
| OpenObserve | Trace endpoint organization/auth via `VOILE_OPENOBSERVE_*`, plus log shipping when `VOILE_OPENOBSERVE_LOGS_URL` is set |

Both are wired in `config/runtime.exs` and activate only when the corresponding environment variables are set.

### Frontend

| Technology | Purpose |
|------------|---------|
| Phoenix LiveView | Interactive UI without JavaScript |
| Tailwind CSS | Utility-first CSS framework |
| DaisyUI | UI component library |
| esbuild | JavaScript bundling |

### Infrastructure

| Technology | Purpose |
|------------|---------|
| Podman/Docker | Containerization |
| S3-compatible storage | Attachment storage |
| SMTP/Gmail API | Email delivery |

## High-Level Architecture

```mermaid
flowchart TB
    subgraph Client
        Browser[Web Browser]
        Mobile[Mobile Browser]
    end
    
    subgraph Phoenix[Phoenix Application]
        Endpoint[Endpoint]
        Router[Router]
        LiveView[LiveView / Controllers]
        Contexts[Business Logic Contexts]
        Repo[Ecto Repo]
    end
    
    subgraph Storage
        DB[(PostgreSQL)]
        S3[(Object Storage)]
    end
    
    subgraph Background
        Schedulers[LoanReminder / SuspensionExpiry Schedulers]
        EmailQ[EmailQueue]
        Mailer[Email System]
    end
    
    Browser --> Endpoint
    Mobile --> Endpoint
    Endpoint --> Router
    Router --> LiveView
    LiveView --> Contexts
    Contexts --> Repo
    Repo --> DB
    Contexts --> S3
    Schedulers --> EmailQ
    EmailQ --> Mailer
```

## Key Design Patterns

### Dashboard v2 Design System

The dashboard UI is built on a shared design system in `VoileWeb.DashboardComponents` (`lib/voile_web/components/dashboard_components.ex`): semantic surface/tone tokens (e.g. `surface-card`, `tone-soft`), reusable stat cards, toolbars, and state components used across all dashboard LiveViews.

### LiveView Streams

VOILE uses Phoenix LiveView streams for efficient collection rendering:

- Append/prepend items without full re-renders
- Reset streams when filtering
- Stream-based pagination for large datasets

### Context-Based Architecture

Business logic is organized into contexts:

- `Voile.Schema.Catalog` - Collections, Items, Attachments
- `Voile.Schema.Library` - Circulation, Fines, Reservations
- `Voile.Schema.Accounts` - Users, Roles, Permissions
- `Voile.Schema.System` - Nodes, Settings, Configuration

### Multi-Tenant Design

VOILE supports multi-node (branch) deployments:

- Each node can have independent settings
- Items belong to specific nodes
- Users can be assigned to nodes
- Reports can be scoped by node

## Related Documentation

- [Catalog Module Guide](../features/catalog/module-guide.md) - Catalog architecture details
- [Circulation Module Guide](../features/circulation/module-guide.md) - Circulation architecture details
