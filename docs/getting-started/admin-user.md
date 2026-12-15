# Admin User Setup - Quick Reference

## Default Admin Users

After running `mix ecto.setup` (or `mix ecto.reset`), the seed pipeline creates
two administrator accounts:

### Login Credentials
- **Email**: `admin@voile.id`
- **Username**: `admin`
- **Password**: `super_long_password`
- **Member Type**: `Administrator`
- **Role**: `super_admin` (41 permissions)

A second account, `reviewer@voile.id` (same password), is also created with the
`super_admin` role.

## ⚠️ Security Warning

**CHANGE THE PASSWORD IMMEDIATELY** after first login!

The default password is for development purposes only and should NEVER be used in production.

## What Happens During Seeding

Seeds run through the `ecto.setup` Mix alias — authorization seeds run before
the master seeds (see [Seeds Setup](seeds-setup.md)):

1. **Permissions Created** (39 seeded via `PermissionManager.seed_default_permissions/0`)
   - Collections, Items, Metadata, Users, Roles, System, Circulation, Members

2. **Roles Created** (9 total via `PermissionManager.seed_default_roles/0`)
   - super_admin, admin, editor, contributor, viewer,
     librarian, archivist, gallery_curator, museum_curator

3. **Member Types Created** (6 total)
   - Administrator, Staff, Member (Org), Member (Verified), Member (Affirmation), Guest

4. **Admin Users Created** (`priv/repo/seeds/master.exs`)
   - `admin@voile.id` and `reviewer@voile.id`
   - Both automatically assigned the `super_admin` role
   - Member type: Administrator

## Verify Setup

After seeding, verify in IEx:

```elixir
# Start IEx
iex -S mix

# Check admin user exists
alias Voile.Repo
alias Voile.Schema.Accounts.User
alias VoileWeb.Auth.Authorization

user = Repo.get_by(User, email: "admin@voile.id")
user = Repo.preload(user, [:user_role_assignments, :roles])

# Should show super_admin role
IO.inspect(user.roles, label: "Admin Roles")

# Check permissions
Authorization.can?(user, "system.settings")
# => true

Authorization.can?(user, "collections.delete")
# => true
```

## Troubleshooting

### Admin user created but no role assigned

If you see this message:
```
⚠️  super_admin role not found. Please run authorization seeds first.
```

**Solution**: The authorization seeds must run BEFORE `master.exs`. This is
already configured in the `ecto.setup` alias in `mix.exs` — the runner script
(`authorization_seeds_runner.exs`) executes three steps before `master.exs`.
Running the alias again fixes it.

### Role already assigned

If you see:
```
ℹ️  Admin user already has super_admin role
```

This is normal when running seeds multiple times. The seeds are idempotent.

## Adding More Admins

To create additional admin users with super_admin role:

```elixir
# In IEx
alias Voile.Repo
alias Voile.Schema.Accounts.{User, Role}
alias VoileWeb.Auth.Authorization

# Create new user
{:ok, new_admin} = %User{}
|> User.registration_changeset(%{
  email: "newadmin@example.com",
  username: "newadmin",
  fullname: "New Admin",
  password: "another_super_long_password",
  user_type_id: admin_member_type_id,
  node_id: 20
}, hash_password: true)
|> Repo.insert()

# Assign super_admin role
super_admin = Repo.get_by(Role, name: "super_admin")
{:ok, _} = Authorization.assign_role(new_admin.id, super_admin.id)
```

## Related Files

All seed scripts live under `priv/repo/seeds/`:

- `seeds.exs` — vocabularies and system settings
- `metadata_resource_class.exs` — metadata resource classes
- `authorization_seeds_runner.exs` — runs `Voile.Repo.Seeds.AuthorizationSeeds.run/0`
- `glam_metadata_seeds.exs` — GLAM metadata standards
- `metadata_properties.exs` — metadata properties
- `master.exs` — member types, admin users, locations

The full pipeline is wired into the `ecto.setup` alias in `mix.exs` — see
[Seeds Setup](seeds-setup.md).
