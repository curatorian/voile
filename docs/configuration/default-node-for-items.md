# Default Node ID Configuration

The system setting `default_node_id` provides a fallback node/location wherever
a user (or PAuS account) has no node assigned — for example super admins, or
staff accounts imported from PAuS.

## Setting Up

### Option 1: App Profile Settings Page

The Dashboard → Settings → App Profile page exposes the setting as a form
field (`app_profile_settings_live.ex` saves it as `default_node_id`).

### Option 2: Database or Console

The setting is not inserted by any migration or seed — it only exists once it
has been saved. Create/update it via the database:

```sql
UPDATE settings
SET setting_value = 'YOUR_NODE_ID_HERE'
WHERE setting_name = 'default_node_id';
```

Replace `YOUR_NODE_ID_HERE` with your desired node ID.

### Option 3: Update via Elixir Console

For an insert-or-update from the console:

```elixir
# In iex -S mix or mix run
Voile.Repo.insert!(
  %Voile.Schema.System.Setting{
    setting_name: "default_node_id",
    setting_value: "20"  # Change this to your node ID
  },
  on_conflict: {:replace, [:setting_value, :updated_at]},
  conflict_target: :setting_name
)
```

## How It Works

The setting name in code is **`default_node_id`** and is read everywhere via
`Voile.Schema.System.get_setting_value("default_node_id")`. It currently
drives:

1. **Item creation fallback** — when a user without a `node_id` (like
   super_admin) tries to add an item to a collection
   (`lib/voile_web/live/dashboard/catalog/collection_live/index.ex`):
   - The system checks if the user has a `node_id`
   - If not, it reads the `default_node_id` setting
   - If the setting exists, it uses that node ID as the item's fallback node
   - If the setting doesn't exist, it shows an error message

2. **User registration/import defaults** —
   `lib/voile/schema/accounts.ex` assigns the default node to users who have
   no `node_id` (`maybe_assign_default_node/1`), and falls back to it (then
   to node `1`) when registering users without one.

3. **PAuS staff/default node resolution** —
   `lib/voile_web/auth/user_auth_paus.ex` maps PAuS accounts to a node; staff
   accounts and unmatched student faculty groups land on the node configured
   by `default_node_id`.

4. **Read-on-spot forms** — the read-on-spot Add/Report pages preselect the
   default node for super admins without an assigned node.

This allows each instance to configure their own fallback node according to
their needs.

## Finding Your Node IDs

To see available node IDs in your system:

```elixir
# In iex -S mix
Voile.Schema.System.list_nodes() |> Enum.map(&{&1.id, &1.name})
```

Or via SQL:

```sql
SELECT id, name FROM nodes;
```
