# Getting Started

Welcome to VOILE! This section will guide you through setting up and configuring your development environment.

## Prerequisites

Before you begin, make sure you have the following installed:

- **Elixir** `v1.18.0` or later
- **Erlang/OTP** `27.1` or later
- **PostgreSQL** `14` or newer

!!! note
    No Node.js is required — frontend assets are compiled with Mix-managed
    `esbuild` and `tailwind` (installed automatically by `mix assets.setup`).

## Setup Guides

### 1. Environment Setup

Set up your development environment with the correct configuration files and environment variables.

[Read the Environment Setup Guide →](environment-setup.md)

### 2. Admin User Setup

Create your first administrator account and understand the default credentials.

[Read the Admin User Guide →](admin-user.md)

### 3. Seeds Setup

Populate the database with initial data including permissions, roles, and sample content.

[Read the Seeds Setup Guide →](seeds-setup.md)

## Quick Start

For the fastest setup, run these commands:

```bash
# Clone the repository
git clone https://github.com/curatorian/voile.git
cd voile

# Full setup: dependencies, database (create + migrate + seed), assets,
# and Swagger spec generation
mix setup

# Start the Phoenix server
mix phx.server
```

`mix setup` runs the complete seed pipeline (`mix ecto.setup` — permissions,
roles, metadata, and master data) and also generates
`priv/static/swagger.json` via `phx.swagger.generate` for the API docs UI
(available at `/api/swagger` in development).

Then visit [`http://localhost:4000`](http://localhost:4000) in your browser.

## Logging In

After seeding, you can log in with:

- **Email**: `admin@voile.id`
- **Password**: `super_long_password`

A second seeded account, `reviewer@voile.id` (same password), also has the
`super_admin` role.

!!! warning
    **Change the default password immediately** after your first login!

!!! note
    The login page can also offer single sign-on: **Google** OAuth and
    **PAuS ID** (Universitas Padjadjaran SSO). The PAuS button appears only
    when the `sso_paus_enabled` system setting is enabled — see
    [SSO Login](../authentication/sso.md).

## Next Steps

After completing the setup:

1. [Explore the Architecture](../architecture/overview.md) to understand the system design
2. [Review the Catalog Module](../features/catalog/module-guide.md) to manage collections
3. [Configure Authentication](../authentication/auth-system.md) for proper access control

## Troubleshooting

If you encounter issues during setup:

1. Ensure all prerequisites are installed correctly
2. Check that PostgreSQL is running and accessible
3. Verify your environment variables are set correctly
4. Review the terminal output for specific error messages

For more help, check the [Reference](../reference/quick-reference.md) section.