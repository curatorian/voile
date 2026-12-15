# Authorization System

A comprehensive Role-Based Access Control (RBAC) system with support for scoped permissions.

## Overview

The authorization system provides:

- **Role-Based Permissions**: Assign permissions to roles and roles to users
- **Direct User Permissions**: Grant or deny specific permissions to individual users
- **Scoped Permissions**: Apply permissions globally or to specific resources (collections, items)
- **Permission Hierarchy**: Explicit denials override role-based grants
- **Time-Based Permissions**: Support for expiring permissions and role assignments
- **Collection-Level Permissions**: Fine-grained control over collection access (owner, editor, viewer)

## Architecture

### Core Modules

- `VoileWeb.Auth.Authorization` - Core authorization logic (`can?/3`, `authorize!/3`, `authorize_any!/2`, …)
- `VoileWeb.UserAuth` - Session plug and `on_mount` hooks (`current_scope`-based)
- `VoileWeb.Auth.PermissionManager` - Manage roles and permissions
- `VoileWeb.Plugs.Authorization` - Plug for controller-wide authorization

!!! note "Legacy helpers"
    `VoileWeb.Auth.ControllerHelpers` and parts of `VoileWeb.Auth.LiveHelpers`
    read the old `assigns[:current_user]`, which is no longer assigned anywhere
    — the application standard is `current_scope` (see below). They are legacy
    code and should not be used in new work.

### The `current_scope` Standard

Since Phoenix 1.7-generated auth, the current user is carried in
`conn.assigns.current_scope` / `socket.assigns.current_scope`
(`VoileWeb.Auth.Authorization` is imported into controllers and LiveViews by
`VoileWeb` — see `lib/voile_web.ex`):

```elixir
# In a controller or LiveView (helpers auto-imported)
if can?(socket, "collections.update", scope: {:collection, id}) do
  # ...
end

user = current_user(socket)   # reads assigns.current_scope.user
```

For raising authorization in LiveView, use the imported
`authorize!/2,3` (LiveHelpers), which also reads `current_scope`; or call
`VoileWeb.Auth.Authorization.authorize!/3` directly.

### Database Schema

```
users
  └─ user_role_assignments (with scope and expiry)
       └─ roles
            └─ role_permissions
                 └─ permissions
  └─ user_permissions (direct grants/denials with scope and expiry)
       └─ permissions
  └─ collection_permissions (collection-level access)
       └─ collections
```

## Usage Examples

### Using the Authorization Plug

For controller-wide authorization, use the plug:

```elixir
defmodule VoileWeb.CollectionController do
  use VoileWeb, :controller

  # Require permission for all actions
  plug VoileWeb.Plugs.Authorization, permission: "collections.read"

  # Require permission for specific actions
  plug VoileWeb.Plugs.Authorization,
    permission: "collections.update"
    when action in [:edit, :update]

  # Require scoped permission (gets ID from params)
  plug VoileWeb.Plugs.Authorization,
    permission: "collections.delete",
    scope: {:collection, :id}
    when action in [:delete]

  def index(conn, _params) do
    # User already authorized by plug
    render(conn, :index)
  end
end
```

### In Controllers (Manual Checks)

```elixir
defmodule VoileWeb.CollectionController do
  use VoileWeb, :controller

  def edit(conn, %{"id" => id}) do
    # Authorize or raise error (reads conn.assigns.current_scope)
    authorize!(conn, "collections.update", scope: {:collection, id})

    # ... rest of action
  end

  def delete(conn, %{"id" => id}) do
    # Check permission conditionally
    if can?(conn, "collections.delete", scope: {:collection, id}) do
      # ... perform deletion
    else
      conn
      |> put_flash(:error, "You don't have permission to delete this collection")
      |> redirect(to: ~p"/collections")
    end
  end
end
```

### In LiveView

```elixir
defmodule VoileWeb.CollectionLive.Show do
  use VoileWeb, :live_view

  def mount(%{"id" => id}, _session, socket) do
    # Authorize on mount (reads socket.assigns.current_scope)
    authorize!(socket, "collections.read", scope: {:collection, id})

    {:ok, socket}
  end

  def handle_event("delete", _params, socket) do
    case VoileWeb.Auth.Authorization.can?(
           socket.assigns.current_scope.user,
           "collections.delete",
           scope: {:collection, socket.assigns.collection.id}
         ) do
      true ->
        # ... perform deletion
        {:noreply, socket}

      false ->
        {:noreply, put_flash(socket, :error, "You do not have permission")}
    end
  end
end
```

### In Templates

```heex
<%= if can?(@socket, "collections.update", scope: {:collection, @collection.id}) do %>
  <.button navigate={~p"/collections/#{@collection.id}/edit"}>
    Edit Collection
  </.button>
<% end %>
```

## Permission Naming Convention

Permissions follow the format: `resource.action`

### Collection Permissions
- `collections.create` - Create new collections
- `collections.read` - View collections
- `collections.update` - Edit collections
- `collections.delete` - Delete collections
- `collections.publish` - Publish collections
- `collections.archive` - Archive collections

### Item Permissions
- `items.create` - Create new items
- `items.read` - View items
- `items.update` - Edit items
- `items.delete` - Delete items
- `items.export` - Export items
- `items.import` - Import items

### Metadata Permissions
- `metadata.edit` - Edit metadata fields
- `metadata.manage` - Manage metadata schemas

### User Management Permissions
- `users.create` - Create new users
- `users.read` - View users
- `users.update` - Edit users
- `users.delete` - Delete users
- `users.manage_roles` - Manage user roles

### System Permissions
- `system.settings` - Manage system settings
- `system.audit` - View audit logs
- `system.backup` - Perform system backups

### Other Seeded Permissions
The seed pipeline (`PermissionManager.seed_default_permissions/0`) also seeds:
`transfer_requests.create/read/update/delete/review`, the full
`circulation.*` set (`checkout`, `return`, `renew`, `view_transactions`,
`manage_reservations`, `manage_fines`, `view_history`), `members.lookup`,
and `roles.create/update/delete`. Two additional permission names —
`roles.read` and `metadata.delete` — are referenced by the `super_admin` role
definition but are not created by the permission seeder; those grants only
attach if the permissions already exist in the database. See the
[RBAC Guide](rbac-guide.md) for the full inventory.

## Permission Scopes

### Global Scope
Applies everywhere in the system:

```elixir
Authorization.can?(user, "collections.create")
# or explicitly:
Authorization.can?(user, "collections.create", scope: :global)
```

### Collection Scope
Applies to a specific collection:

```elixir
Authorization.can?(user, "items.update", scope: {:collection, collection_id})
```

### Item Scope
Applies to a specific item:

```elixir
Authorization.can?(user, "items.delete", scope: {:item, item_id})
```

## Default Roles

### Super Admin
Full system access with all permissions.

### Admin
Administrative access without system settings.

### Editor
Can manage collections and items:
- Create, read, update collections
- Full CRUD on items
- Edit metadata
- Export/import items

### Contributor
Can create and edit own content:
- Read collections
- Create, read, update own items
- Export items

### Viewer
Read-only access:
- Read collections
- Read items
- Export items

Four GLAM curator roles also exist — `librarian`, `archivist`,
`gallery_curator`, and `museum_curator` — see the
[GLAM RBAC guide](rbac-complete-guide.md).

## Account Suspension

Manual suspension is enforced on every access path:

- **At login** — `VoileWeb.UserAuth.log_in_user/3` rejects suspended users with
  the suspension reason before creating a session. The Google OAuth and PAuS
  SSO callbacks perform the same check before session creation.
- **Per request** — the `fetch_current_scope_for_user` plug logs suspended
  users out mid-session and flashes the reason.
- **Per LiveView mount** — `mount_current_scope/2` denies suspended users a
  scope, disconnecting their socket access.

## SSO Login Paths

In addition to password login, the `/login` page offers:

- **Google OAuth** — `/auth/google`, always available when configured
- **PAuS ID (Universitas Padjadjaran SSO)** — `/auth/paus`, shown only when the
  `sso_paus_enabled` system setting is enabled

Both flows provision users automatically and are subject to the suspension
check. Details: [SSO Login](sso.md).

## Login IP Capture

`log_in_user/3` records the client IP in `last_login_ip` at every login
(introduced in 0.1.54). Behind a reverse proxy, the real client IP is taken
from `X-Forwarded-For` (or the RFC 7239 `Forwarded` header) only when the
immediate peer is a configured trusted proxy range (Docker bridge, private
networks, localhost); forwarded headers from untrusted sources are ignored,
and both IPv4 and IPv6 are handled.

## Collection-Level Permissions

In addition to role-based permissions, users can be granted collection-specific access:

### Owner Level
- Full control over collection
- Can delete collection and items
- Maps to: `collections.delete`, `items.delete`

### Editor Level
- Can modify collection and items
- Cannot delete
- Maps to: `collections.update`, `items.update`, `items.create`, `metadata.edit`

### Viewer Level
- Read-only access
- Can export data
- Maps to: `collections.read`, `items.read`, `items.export`

## Managing Permissions

### Seeding Default Permissions and Roles

```elixir
# In seeds.exs or migration
alias VoileWeb.Auth.PermissionManager

# Create all default permissions
PermissionManager.seed_default_permissions()

# Create all default roles with associated permissions
PermissionManager.seed_default_roles()
```

### Assigning Roles to Users

```elixir
alias VoileWeb.Auth.Authorization

# Global role assignment
{:ok, assignment} = Authorization.assign_role(user_id, role_id)

# Scoped role assignment (e.g., editor for specific collection)
{:ok, assignment} = Authorization.assign_role(
  user_id,
  role_id,
  scope_type: "collection",
  scope_id: collection_id
)

# Temporary role assignment (expires after 30 days)
{:ok, assignment} = Authorization.assign_role(
  user_id,
  role_id,
  expires_at: DateTime.utc_now() |> DateTime.add(30, :day)
)
```

### Granting Direct Permissions

```elixir
# Grant a specific permission
{:ok, user_perm} = Authorization.grant_permission(user_id, permission_id)

# Grant scoped permission
{:ok, user_perm} = Authorization.grant_permission(
  user_id,
  permission_id,
  scope_type: "collection",
  scope_id: collection_id
)

# Explicitly deny a permission (overrides role permissions)
{:ok, user_perm} = Authorization.deny_permission(user_id, permission_id)
```

### Revoking Access

```elixir
# Revoke a role assignment
Authorization.revoke_role(user_id, role_id)

# Revoke a scoped role
Authorization.revoke_role(
  user_id,
  role_id,
  scope_type: "collection",
  scope_id: collection_id
)
```

### Querying Permissions

```elixir
# Get all permissions for a user
permissions = Authorization.get_user_permissions(user_id)

# Get user's roles
role_assignments = PermissionManager.list_user_roles(user_id)

# Get direct permissions
user_permissions = PermissionManager.list_user_direct_permissions(user_id)

# Check if user can perform action
can_edit = Authorization.can?(user, "collections.update", scope: {:collection, id})
```

## Permission Resolution Order

When checking permissions, the system follows this hierarchy:

1. **Explicit Denials** - Direct user permissions with `granted: false`
2. **Explicit Grants** - Direct user permissions with `granted: true`
3. **Role-Based Permissions** - Permissions inherited from assigned roles
4. **Collection-Level Permissions** - Fine-grained collection access
5. **Default** - If none of the above apply, permission is denied

This allows for flexible permission management where:
- Explicit denials always win (can revoke specific permissions from admins)
- Direct grants override role permissions
- Collection-level permissions provide fine-grained control

## Expiring Permissions

Both role assignments and direct permissions support expiration:

```elixir
# Temporary access (expires in 7 days)
expires_at = DateTime.utc_now() |> DateTime.add(7, :day)

Authorization.assign_role(user_id, role_id, expires_at: expires_at)
Authorization.grant_permission(user_id, permission_id, expires_at: expires_at)
```

Expired permissions are automatically excluded from authorization checks.

## Testing

```elixir
# In your tests
defmodule MyAppWeb.MyControllerTest do
  use VoileWeb.ConnCase
  
  setup do
    user = insert_user()
    permission = insert_permission("collections.read")
    grant_permission(user.id, permission.id)
    
    {:ok, user: user}
  end
  
  test "authorized user can view collection", %{user: user} do
    conn = build_conn() |> assign(:current_scope, Voile.Schema.Accounts.Scope.for_user(user))
    # ... test
  end
end
```

See `test/voile_web/auth/authorization_test.exs` for comprehensive test examples.

## Best Practices

1. **Check permissions at the boundary** - Authorize in controllers/LiveViews, not in business logic
2. **Use scoped permissions** - Apply permissions to specific resources when possible
3. **Deny explicitly when needed** - Use explicit denials for exceptions to role permissions
4. **Assign roles over direct permissions** - Prefer role-based access for easier management
5. **Use collection-level permissions** - For fine-grained collection access control
6. **Set expiration dates** - For temporary access grants
7. **Check permissions in templates** - Show/hide UI elements based on user permissions
8. **Test permission logic** - Write tests to verify authorization rules

## Error Handling

When authorization fails, the system raises `Authorization.UnauthorizedError`:

```elixir
defmodule VoileWeb.FallbackController do
  use VoileWeb, :controller
  
  def call(conn, {:error, %Authorization.UnauthorizedError{} = error}) do
    conn
    |> put_flash(:error, error.message)
    |> redirect(to: ~p"/")
  end
end
```

In LiveView, use the safe `authorize/3` function for graceful error handling:

```elixir
case authorize(socket, permission, opts) do
  {:ok, socket} -> 
    # ... proceed
  {:error, reason} -> 
    # ... handle error
end
```
