# Seeds Setup

## The Seed Pipeline

Seeding is wired into the `ecto.setup` Mix alias in `mix.exs`:

```elixir
"ecto.setup": [
  "ecto.create",
  "ecto.migrate",
  "run priv/repo/seeds/seeds.exs",
  "run priv/repo/seeds/metadata_resource_class.exs",
  "run priv/repo/seeds/authorization_seeds_runner.exs",
  "run priv/repo/seeds/glam_metadata_seeds.exs",
  "run priv/repo/seeds/metadata_properties.exs",
  "run priv/repo/seeds/master.exs"
]
```

So the full pipeline, in order:

| # | Script | What it seeds |
|---|--------|---------------|
| 1 | `seeds.exs` | Metadata vocabularies (Dublin Core, BIBO, FOAF, …) and system settings (`app_name`, `app_contact_email`, theme colors, storage adapter, …) |
| 2 | `metadata_resource_class.exs` | Metadata resource classes |
| 3 | `authorization_seeds_runner.exs` | Loads `Voile.Repo.Seeds.AuthorizationSeeds` and calls `run/0` — seeds all default permissions (39) and roles (9) |
| 4 | `glam_metadata_seeds.exs` | GLAM metadata standards (28 vocabularies across Gallery, Library, Archive, Museum) |
| 5 | `metadata_properties.exs` | Metadata properties for the seeded vocabularies |
| 6 | `master.exs` | Member types (6), the default admin users (`admin@voile.id`, `reviewer@voile.id`), and locations |

Ordering matters: authorization seeds run **before** `master.exs`, because the
master seeds assign the `super_admin` role to the admin users.

## Usage

```bash
# Create, migrate, and run the full seed pipeline
mix ecto.setup

# Drop everything and start over
mix ecto.reset

# Re-run just one step
mix run priv/repo/seeds/master.exs
```

!!! note
    `mix setup` runs `deps.get`, `ecto.setup`, asset setup/build, and Swagger
    spec generation — the fastest way to bootstrap a fresh checkout.

## Authorization Seeds

`authorization_seeds_runner.exs` is a thin runner so `mix run` can execute the
`.ex` module. The module `Voile.Repo.Seeds.AuthorizationSeeds` provides:

```elixir
Voile.Repo.Seeds.AuthorizationSeeds.run()                  # permissions + roles
Voile.Repo.Seeds.AuthorizationSeeds.seed_permissions()     # 39 default permissions
Voile.Repo.Seeds.AuthorizationSeeds.seed_roles()           # 9 default roles
Voile.Repo.Seeds.AuthorizationSeeds.assign_super_admin("user@example.com")
Voile.Repo.Seeds.AuthorizationSeeds.list_permissions()     # grouped listing
Voile.Repo.Seeds.AuthorizationSeeds.list_roles()           # roles with permission counts
```

Everything is idempotent — running the seeds again updates existing roles with
the current permission lists instead of duplicating them. See
[Admin User Setup](admin-user.md) for credentials and
[RBAC Guide](../authentication/rbac-guide.md) for the permission and role model.

## GLAM Metadata Seeds

`glam_metadata_seeds.exs` seeds 28 GLAM metadata standards (dcterms, MODS,
ISAD(G), CIDOC CRM, SPECTRUM, LIDO, …). For production-scale inserts there is
also `priv/repo/seeds/glam_metadata_seed_inserts.sql` — 24 vocabularies and 353
properties with production ID offsets, ready to paste into a SQL client.

## Notes

1. **Idempotent**: all seeds are safe to run multiple times. Permissions and
   roles are created-or-updated, never duplicated.
2. **User assignments are preserved**: re-running seeds does not reset user
   role assignments.
3. **Custom roles are unaffected**: only the 9 built-in roles are managed by
   the authorization seeds.
4. `priv/repo/seeds/pustakawan.exs` exists in the repository but is **not**
   part of the `ecto.setup` pipeline — it is a standalone script that creates
   role-based test accounts per node.
