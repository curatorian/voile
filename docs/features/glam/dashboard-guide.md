# GLAM Dashboard Guide

The GLAM hub is the entry point for managing all four cultural-heritage
collection types — Gallery, Library, Archive, and Museum — in the v0.1.47
dashboard redesign. Each type has its own dashboard page built from the shared
`VoileWeb.DashboardComponents` design system.

## Where It Lives

- **Hub LiveView:** `lib/voile_web/live/dashboard/glam/index.ex`
  (module `VoileWeb.Dashboard.Glam.Index`)
- **Per-type LiveViews:** `lib/voile_web/live/dashboard/glam/{gallery,archive,museum,library}/index.ex`
  (modules `VoileWeb.Dashboard.Glam.{Gallery,Archive,Museum,Library}.Index`)
- **Design system:** `lib/voile_web/components/dashboard_components.ex`
  (`VoileWeb.DashboardComponents`)

## Routes

| Route | Module | Purpose |
|-------|--------|---------|
| `/manage/glam` | `Dashboard.Glam.Index` | GLAM hub with cross-type statistics |
| `/manage/glam/gallery` | `Dashboard.Glam.Gallery.Index` | Gallery collections & items |
| `/manage/glam/library` | `Dashboard.Glam.Library.Index` | Library overview (circulation, read-on-spot, requisitions, ledger) |
| `/manage/glam/archive` | `Dashboard.Glam.Archive.Index` | Archive collections & items |
| `/manage/glam/museum` | `Dashboard.Glam.Museum.Index` | Museum collections & items |

!!! note "Library is a real page"
    Unlike the other three types, Library (`/manage/glam/library`) is a full
    dashboard page of its own (library-wide statistics, quick checkout/return,
    links into circulation). The deeper library tools live under
    `/manage/glam/library/circulation/...`, `/manage/glam/library/read_on_spot/...`,
    `/manage/glam/library/requisitions/...` and `/manage/glam/library/ledger/...`.

## Navigation Context

The GLAM pages sit inside the dashboard v2 shell (see
[Dashboard guide](../dashboard/index.md)):

- The collapsible **sidebar** mirrors the router hierarchy — GLAM appears as a
  section with Gallery / Library / Archive / Museum entries beneath it.
- The **command palette** (Ctrl/Cmd+K) indexes the same navigation tree, so you
  can jump to any GLAM page by typing its name.

## The GLAM Hub (`/manage/glam`)

The hub renders:

- A `voile_glam_strip` of GLAM type tiles (collections and items per type)
- Stat cards (total collections, total items, published collections)
- A recent-collections `voile_activity_feed`
- Visitor statistics
- A node filter for super admins (statistics are re-computed for the selected
  node); non-super-admin users see their own node's data

## Per-Type Dashboards

Gallery, Archive, and Museum dashboards share the same layout:

- `voile_page_header` with the GLAM type tone (gallery pink/rose, library
  blue/indigo, archive amber/orange, museum purple/violet)
- Three `voile_stat_card` components (total collections, total items, published)
- A `voile_section_card` with quick actions (view collections, new collection,
  view items) linking into the catalog with the GLAM type preselected

The Library dashboard adds library-specific statistics and quick
checkout/return actions, plus entry points into circulation tools.

## DashboardComponents Used

The pages are composed almost entirely from `VoileWeb.DashboardComponents`
(`lib/voile_web/components/dashboard_components.ex`):

| Component | Purpose |
|-----------|---------|
| `voile_page_header` | Eyebrow + title + description + action buttons |
| `voile_glam_strip` / `voile_glam_tile` | GLAM type overview tiles |
| `voile_stat_card` | Single labelled statistic |
| `voile_section_card` | Titled content section |
| `voile_activity_feed` | Recent activity list |
| `voile_action_link` | Composite quick-action link (icon + label + arrow) |
| `voile_button` | Tone-matched action buttons |

## Statistics

Statistics come from `Voile.Dashboard.Stats` (`lib/voile/dashboard/stats.ex`):

- `Stats.get_glam_statistics/1` — collections/items per GLAM type, scoped to
  the user's node (or the node a super admin selects)
- `Stats.list_recent_collections/2` — recent collections for the activity feed

Collections are classified into GLAM types through their resource class
(`resource_class.glam_type`: `Gallery`, `Library`, `Archive`, `Museum`).

## Color Scheme

Each GLAM type has a distinct tone used across headers, stat cards, and
buttons:

| GLAM Type | Tone |
|-----------|------|
| Gallery | Pink/Rose |
| Library | Blue/Indigo |
| Archive | Amber/Orange |
| Museum | Purple/Violet |

## Quick Links from the Dashboards

Each per-type dashboard links into the catalog:

- View filtered collections: `/manage/catalog/collections?glam_type=<TYPE>`
- Create a new collection: `/manage/catalog/collections/new`
- View filtered items: `/manage/catalog/items?glam_type=<TYPE>`

## Troubleshooting

### Statistics show zero for a type
- Verify collections in the database have a `resource_class` whose `glam_type`
  matches the type (`Gallery`, `Library`, `Archive`, `Museum`)
- Verify the user's node has collections assigned; super admins can switch the
  node filter to "All Nodes"

### Library tools missing
- Circulation, read-on-spot, requisitions, and ledger pages live under
  `/manage/glam/library/...` — see the sidebar sub-entries
