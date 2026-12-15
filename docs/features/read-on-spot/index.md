# Read On Spot

Read On Spot (introduced in 0.1.15) tracks items that are being **read or used
inside the library** without being borrowed — in-library reading, reference
use, and consultation of physical materials. Each scan records which item was
used, where, and by which staff member, giving libraries usage statistics that
circulation data alone cannot provide.

## Where to Find It

The module lives under the Library dashboard:

- **Module namespace:** `VoileWeb.Dashboard.Glam.Library.ReadOnSpotLive.{Index,Add,Report,ReportDetail}`
  (`lib/voile_web/live/dashboard/glam/library/read_on_spot/`)
- **Context:** `Voile.Schema.Library.Feats` (`lib/voile/schema/library/feats.ex`)
- **Schema:** `Voile.Schema.Library.ReadOnSpot` (`lib/voile/schema/library/read_on_spot.ex`)

## Pages

### Overview — `/manage/glam/library/read_on_spot`

The index page shows:

- **Today** and **This Month** counters (items scanned), scoped to the
  signed-in user's node; super admins see system-wide counts
- A live stream of the **10 most recent scans** with item, collection, node,
  location, and time
- Quick links to the scan page and the report page

### Scan — `/manage/glam/library/read_on_spot/scan`

The recording page (`ReadOnSpotLive.Add`):

- **Camera barcode scanner** (html5-qrcode) and a **manual entry** input —
  toggle between the two modes; manual entry matches barcode, item code,
  inventory code, or legacy item code (`Feats.find_item_by_barcode/1`)
- Context selection: node (super admins can pick any node) and location within
  the node, plus an optional manual `read_at` timestamp
- After selecting a matching item, the record is stored via
  `Feats.record_read_on_spot/1` and appears in the recent-records stream

### Report — `/manage/glam/library/read_on_spot/report`

Aggregation page (`ReadOnSpotLive.Report`):

- **Daily** and **monthly** aggregation of scans grouped by date/month, node,
  and location (`Feats.daily_report/2`, `Feats.monthly_report/2`)
- Node and location filters, plus date-range filters
- Paginated at **25 rows per page**

### Report Detail — `/manage/glam/library/read_on_spot/report/detail`

Drill-down from a report row (`ReadOnSpotLive.ReportDetail`):

- The individual records behind a selected day or month, including item code,
  barcode, title, author, node, location, and which staff member recorded it
- Paginated at **20 rows per page**

## Data Model

`Voile.Schema.Library.ReadOnSpot` (table `lib_read_on_spots`):

| Field | Meaning |
|-------|---------|
| `item_id` | The catalog item that was read (required) |
| `node_id` | Node where the reading happened (required) |
| `location_id` | Location/room within the node |
| `recorded_by_id` | Staff member who recorded the scan (required) |
| `read_at` | Optional reading timestamp; when omitted, `inserted_at` is used |
| `notes` | Free-text notes |

## Timestamp Semantics

Every count, list, and report query uses
`COALESCE(read_at, inserted_at)` as the effective reading time, so records
entered after the fact (backfilled `read_at`) and records entered on the spot
(insert time) aggregate consistently. Displayed timestamps are localised to
**Asia/Jakarta (WIB)** via `VoileWeb.Utils.FormatIndonesiaTime`.

## Quick Reference

| Task | Where |
|------|-------|
| Record a scan | `/manage/glam/library/read_on_spot/scan` |
| Today / month counts + recent scans | `/manage/glam/library/read_on_spot` |
| Daily & monthly aggregation | `/manage/glam/library/read_on_spot/report` |
| Drill into a day/month | `/manage/glam/library/read_on_spot/report/detail` |

Context functions (`Voile.Schema.Library.Feats`):

```elixir
Feats.record_read_on_spot(attrs)             # {:ok, record} | {:error, changeset}
Feats.list_read_on_spots(opts)               # opts: node_id, location_id, date_from, date_to, limit
Feats.count_today(node_id \\ nil)
Feats.count_this_month(node_id \\ nil)
Feats.daily_report(opts, pagination)         # {rows, total}, per_page default 25
Feats.monthly_report(opts, pagination)       # {rows, total}, per_page default 25
Feats.report_detail(opts)                    # {records, total}, per_page default 20
Feats.find_item_by_barcode(term)             # barcode / item_code / inventory_code / legacy_item_code
```
