# Dashboard (v2 Shell)

The dashboard v2 shell (introduced in **0.1.47**, extended in **0.1.55**) is the
design system that wraps every staff page under `/manage`. It consists of the
`VoileWeb.DashboardComponents` component library, a set of v2 CSS tokens, and
the shared shell (sidebar, topbar, command palette, mobile navigation).

- **Components:** `lib/voile_web/components/dashboard_components.ex`
  (`VoileWeb.DashboardComponents` — 30+ `voile_*` components)
- **CSS tokens:** `assets/css/app.css` — the
  *"VOILE DASHBOARD REDESIGN v2"* additive token block (GLAM type colors, text
  tokens, layout tokens, motion tokens; it extends — and does not replace — the
  existing `--color-voile-*` set)
- **JS hooks:** `assets/js/hooks/` (`command_palette.js`, `DashboardMobileNav`, …)

## The Shell

### Sidebar

- **Collapsible sidebar** whose sections mirror the router hierarchy under
  `/manage` (catalog, glam, members, master, metaresource, settings, plugins…)
- Defined by `voile_sidebar/1` and the canonical `voile_dashboard_nav_sections/0`
  navigation tree — the same tree feeds the sidebar, the mobile drawer, and the
  command palette

### Command Palette

- Opens with **Ctrl/Cmd + K** (also via the topbar buttons)
- Live text filtering over the full navigation tree plus a
  **Quick actions** group (e.g. start a circulation transaction)
- Closes on backdrop click and Escape (`voile_command_palette/1`,
  `assets/js/hooks/command_palette.js`)

### Topbar

- **Sticky topbar** (`voile_topbar/1`) with breadcrumb, command-palette trigger,
  **locale switcher**, and the user dropdown (profile/settings/logout)

### Mobile navigation (0.1.55)

- **Bottom navigation bar** (`voile_bottom_nav/1`) for phones with the
  most-used destinations
- **Slide-in drawer** (`voile_mobile_drawer/1`, `DashboardMobileNav` hook) for
  tablets/small screens below `lg`, containing the full navigation tree and its
  own locale switcher; opens/closes with backdrop click and Escape

## Dashboard Home

The dashboard home (`/manage`, `VoileWeb.Dashboard.DashboardLive`) is the
role-aware landing page:

- **Async-loaded:** the shell paints first; data is loaded after the initial
  paint (`load_dashboard` message) so the first connected render is fast
- **Locale-aware greeting** with the local time of day computed in
  **Asia/Jakarta (WIB)** via `VoileWeb.Utils.FormatIndonesiaTime`
- **Role-aware node scoping:** super admins get an "All Nodes" view with a
  node filter; other staff see statistics scoped to their own node
- Plugin widgets are injected through the `:dashboard_widgets` hook
- Quick-action links into the most common workflows

## Component Library Highlights

| Component | Purpose |
|-----------|---------|
| `voile_sidebar` / `voile_dashboard_nav_sections` | Sidebar & canonical nav tree |
| `voile_topbar` | Sticky topbar (breadcrumb, palette trigger, locale, user menu) |
| `voile_command_palette` | Ctrl/Cmd+K overlay |
| `voile_bottom_nav` / `voile_mobile_drawer` | Mobile navigation |
| `voile_page_header` | Eyebrow + title + description + actions |
| `voile_stat_card` | Labelled statistic card |
| `voile_section_card` | Titled content section |
| `voile_metric_row` | Row of compact metrics |
| `voile_activity_feed` | Recent activity list |
| `voile_glam_strip` / `voile_glam_tile` | GLAM type overview tiles |
| `voile_table` | Branded table (row hover, actions column) |
| `voile_pagination` | Shared pagination controls |
| `voile_button` / `voile_action_link` | Actions |
| `voile_modal` / `voile_confirm_delete` | Overlays |
| `voile_flash_group` | Flash messages |
| `voile_locale_switcher` | Site language switcher |
| `voile_settings_shell` / `voile_settings_nav` | Settings section layout |
| `voile_empty_state` / `voile_search_insights` | Empty & insight states |

## Adopting the Shell in a New Page

1. Use the `:live_view_dashboard` LiveView flavour (mounts the shell layout).
2. Set `page_title` and a `breadcrumb` assign in `mount/3`.
3. Compose the body from `voile_page_header`, `voile_stat_card`,
   `voile_section_card`, and friends instead of hand-rolled markup.
4. Prefer v2 tokens/tone atoms (e.g. `tone={:glam_library}`) over hardcoded
   Tailwind colors so pages track the design system.

See the [GLAM dashboard guide](../glam/dashboard-guide.md) for a concrete
example of a section built entirely from these components.
