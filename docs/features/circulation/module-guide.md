# Circulation Module Family Guide

## Overview

The **Circulation** module family (`VoileWeb.Dashboard.Glam.Library.Circulation.*`) manages every loan activity of the library: checkouts, returns, renewals, reservations, requisitions, fines, and circulation history. It is served under **`/manage/glam/library/circulation/*`** and is one of the sub-sections of the GLAM › Library dashboard (together with the Ledger, Requisitions, and Read-on-Spot pages).

!!! note "Verified against the source"
    All routes in this guide are taken from `lib/voile_web/router.ex` and all schema fields, enums, and function signatures from `lib/voile/schema/library/*.ex`.

## Architecture

```
VoileWeb.Dashboard.Glam.Library
├── Index                                  # Library overview (/manage/glam/library)
└── Circulation
    ├── Index                              # Circulation dashboard
    ├── Report                             # Overview + Usability (Pemanfaatan) report
    ├── LoanReminderLive                   # Manual loan reminders
    ├── Transaction.{Index, Show}
    ├── Reservation.{Index, Show}
    ├── Requisition.{Index, Show}
    ├── Fine.{Index, Show}
    ├── CirculationHistory.{Index, Show}
    └── Components.{Components, Helpers}   # Shared modals, badges, helpers
```

Adjacent library pages (not under `/circulation`, but part of the same workflow):

- **Ledger** — `/manage/glam/library/ledger` (see [Ledger Implementation](ledger-implementation.md))
- **Read on Spot** — `/manage/glam/library/read_on_spot` (`index`, `scan`, `report`, `report/detail`)

## Route Map

```text
# Circulation dashboard
GET /manage/glam/library/circulation                          # Index
GET /manage/glam/library/circulation/report                   # Report (Overview + Usability tabs)
GET /manage/glam/library/circulation/loan_reminders           # LoanReminderLive

# Transactions
GET /manage/glam/library/circulation/transactions             # Transaction.Index :index
GET /manage/glam/library/circulation/transactions/checkout    # Transaction.Index :checkout
GET /manage/glam/library/circulation/transactions/:id/return  # Transaction.Index :return
GET /manage/glam/library/circulation/transactions/:id/renew   # Transaction.Index :renew
GET /manage/glam/library/circulation/transactions/:id         # Transaction.Show :show

# Reservations
GET /manage/glam/library/circulation/reservations             # Reservation.Index :index
GET /manage/glam/library/circulation/reservations/new         # Reservation.Index :new
GET /manage/glam/library/circulation/reservations/:id         # Reservation.Show :show

# Requisitions
GET /manage/glam/library/circulation/requisitions             # Requisition.Index :index
GET /manage/glam/library/circulation/requisitions/new         # Requisition.Index :new
GET /manage/glam/library/circulation/requisitions/:id         # Requisition.Show :show
GET /manage/glam/library/circulation/requisitions/:id/edit    # Requisition.Index :edit

# Fines
GET /manage/glam/library/circulation/fines                    # Fine.Index :index
GET /manage/glam/library/circulation/fines/new                # Fine.Index :new
GET /manage/glam/library/circulation/fines/:id                # Fine.Show :show
GET /manage/glam/library/circulation/fines/:id/payment        # Fine.Show :payment
GET /manage/glam/library/circulation/fines/:id/waive          # Fine.Show :waive

# Circulation history
GET /manage/glam/library/circulation/circulation_history      # CirculationHistory.Index :index
GET /manage/glam/library/circulation/circulation_history/:id  # CirculationHistory.Show :show
```

## Circulation Dashboard (`Index`)

**Route:** `/manage/glam/library/circulation`

- Circulation statistics cards (active transactions, overdue items, active reservations, outstanding fines) loaded from `Circulation.get_circulation_stats/2`.
- **Node filter** for super admins (`select_node` event); non–super admins are scoped to their own node.
- Quick action modals: **Quick Checkout**, **Quick Return** (with predicted fine preview), and **Member Lookup** (search members by identifier).
- Navigation cards to Transactions, Reservations, Requisitions, Fines, Circulation History, Report, and Loan Reminders.

## Transactions

### Transaction (schema `lib_transactions`)

```elixir
schema "lib_transactions" do
  field :transaction_type, :string   # loan | return | renewal | lost_item | damaged_item | cancel
  field :transaction_date, :utc_datetime
  field :due_date, :utc_datetime
  field :return_date, :utc_datetime
  field :renewal_count, :integer, default: 0
  field :notes, :string
  field :status, :string             # active | returned | overdue | lost | damaged | canceled
  field :fine_amount, :decimal, default: Decimal.new("0")
  field :is_overdue, :boolean, default: false

  belongs_to :item, Item
  belongs_to :member, User
  belongs_to :librarian, User       # staff who processed the transaction
  belongs_to :node, Node            # foreign key unit_id
  has_one :collection, through: [:item, :collection]
end
```

!!! warning "No legacy checkout fields"
    There are **no** `checkout_date`, `checked_out_by`, or `returned_by` fields. Use `transaction_date` for the checkout moment and `librarian_id` for the processing staff member.

### Checkout

**Route:** `/manage/glam/library/circulation/transactions/checkout`

Context function (positional arguments):

```elixir
Circulation.checkout_item(member_id, item_id, librarian_id, attrs \\ %{})
```

`attrs` may carry `:node` or `:node_id` to apply node-specific rules. The pipeline inside a single DB transaction:

1. Load the member together with its member type (`get_member_with_type/1`).
2. Validate the item is `available` and `active`.
3. Validate member eligibility — not suspended, concurrent-loan limit and fine limit from `LoanRuleResolver.resolve_rules(node, member_type)`.
4. Validate collection access against the member type's `allowed_collections`.
5. Create the transaction (`transaction_type: "loan"`, `status: "active"`, `unit_id` from the item) with a **holiday-aware due date**.
6. Flip the item's availability to `loaned` and stamp `last_circulated`.
7. Record a `loan` entry in circulation history.

**Due dates are holiday-aware and node-scoped.** The due date is computed with
`LibHoliday.business_days_add(Date.utc_today(), rules.max_days, unit_id)`:

- `unit_id` is always the **item's node**, so the loan period skips that node's holidays and weekly non-business days — regardless of any rule override.
- `rules` come from `LoanRuleResolver.resolve_rules(node, member_type)`: node-level values apply **only when the node has `override_loan_rules = true`** (configured at `/manage/settings/nodes/rules`), otherwise member-type values apply, otherwise system defaults.
- The due time is set to `23:59:59` of the computed business day.

### Return

**Route:** `/manage/glam/library/circulation/transactions/:id/return`

Context function:

```elixir
Circulation.return_item(transaction_id, librarian_id, attrs \\ %{})
```

`attrs` options: `:skip_holidays` (see [Fine Calculation](fine-calculation.md)), `:node`, `:node_id`. The return flow:

1. Resolve the node (explicit `:node`/`:node_id` → item's node → only if `override_loan_rules`).
2. Require the transaction to be `active`.
3. If overdue, prepare the fine using `LoanRuleResolver` rules and the automatic holiday mode (`should_skip_holidays_in_fines?/1`, overridable with `:skip_holidays` in attrs).
4. Complete the transaction (`return_date`, `status: "returned"`, `librarian_id`, and `fine_amount` when applicable).
5. Flip the item's availability to `available`.
6. Record a `return` history entry and create the prepared fine.

### Renew

**Route:** `/manage/glam/library/circulation/transactions/:id/renew`

```elixir
Circulation.renew_transaction(transaction_id, librarian_id, attrs \\ %{})
```

Renewal is validated against the member type (`can_renew`, `max_renewals`), outstanding fines, and manual suspension; the new due date extends from the current due date by the resolved `max_days` (holiday-aware via the item's `unit_id`).

### Transaction detail

**Route:** `/manage/glam/library/circulation/transactions/:id` — full record with member, librarian (with roles), item, and collection preloaded.

## Reservations

### Reservation (schema `lib_reservations`)

```elixir
schema "lib_reservations" do
  field :reservation_date, :utc_datetime
  field :expiry_date, :utc_datetime
  field :notification_sent, :boolean, default: false
  field :status, :string              # pending | available | picked_up | expired | cancelled
  field :priority, :integer, default: 1
  field :notes, :string
  field :pickup_date, :utc_datetime
  field :cancelled_date, :utc_datetime
  field :cancellation_reason, :string

  belongs_to :item, Item
  belongs_to :member, User
  belongs_to :collection, Collection  # collection-level reservations
  belongs_to :processed_by, User
end
```

!!! warning "No `fulfilled` status"
    The status enum is `pending | available | picked_up | expired | cancelled`. There is **no** `fulfilled` value — a fulfilled reservation is recorded as `picked_up`.

### Lifecycle

```mermaid
stateDiagram-v2
    [*] --> pending
    pending --> available: mark_reservation_available
    pending --> expired: expiry_date passed
    pending --> cancelled: cancel_reservation
    available --> picked_up: fulfill_reservation (creates checkout)
    available --> expired: expiry_date passed
    available --> cancelled: cancel_reservation
    picked_up --> [*]
    expired --> [*]
    cancelled --> [*]
```

Key behaviors:

- New reservations start as `pending` with a **7-day pickup expiry** (`expiry_date`) and the member type's `priority_level` (fallback `1`).
- `mark_reservation_available(reservation_id, processed_by_id)` moves `pending → available` and resets `notification_sent` to `false`.
- `fulfill_reservation(reservation_id, librarian_id, attrs)` converts an `available` reservation into a checkout (`checkout_item/4`) and marks it `picked_up`.
- `cancel_reservation(reservation_id, reason)` stamps `cancelled_date` and `cancellation_reason`.
- `expire_old_reservations/0` batch-expires stale `pending`/`available` reservations whose `expiry_date` has passed.
- Eligibility checks honor manual suspension, outstanding fines, `can_reserve`, and `max_reserves` from the member type.
- Creating a reservation broadcasts a staff notification (`Voile.Notifications.ReservationNotifier`).

Routes: index (`/reservations`), new (`/reservations/new`), detail (`/reservations/:id`). Both **item-level** and **collection-level** reservations are supported (a collection-level reservation shows "any available" item).

## Fines

### Fine (schema `lib_fines`)

```elixir
schema "lib_fines" do
  field :fine_type, :string        # overdue | lost_item | damaged_item | processing
  field :amount, :decimal
  field :paid_amount, :decimal, default: Decimal.new("0")
  field :balance, :decimal         # computed: amount - paid_amount (unless supplied)
  field :fine_date, :utc_datetime
  field :payment_date, :utc_datetime
  field :fine_status, :string      # pending | partial_paid | paid | waived
  field :description, :string
  field :waived, :boolean, default: false
  field :waived_date, :utc_datetime
  field :waived_reason, :string
  field :payment_method, :string
  field :receipt_number, :string

  belongs_to :member, User
  belongs_to :item, Item
  belongs_to :transaction, Transaction
  belongs_to :processed_by, User
  belongs_to :waived_by, User
  has_many :payments, Payment
end
```

Default amounts when none is supplied (Indonesian context, IDR): `overdue` uses the member type's `fine_per_day` (fallback Rp 5,000), `lost_item` Rp 50,000, `damaged_item` Rp 25,000, `processing` Rp 10,000.

### Payment methods

`Fine.changeset/2` validates `payment_method` against:

```text
cash | credit_card | debit_card | bank_transfer | online | ewallet |
qris | qr_code | virtual_account | retail_outlet
```

!!! info "Xendit online payments"
    The value `"online"` is the umbrella for gateway payments. Online payment links are created through **`Client.Xendit`** (`lib/client/xendit.ex`) via `Circulation.create_payment_link_for_fine/3`, which inserts a `Payment` record (`lib_payments`, gateway `"xendit"`, currency `IDR`) and stores the Xendit checkout URL. Xendit webhooks land on the public endpoint `POST /webhooks/xendit/payment` and are processed by `Circulation.handle_payment_webhook/1`. Payment statuses: `pending | paid | failed | expired | cancelled`.

### Payment and waiver

```elixir
Circulation.pay_fine(fine_id, payment_amount, payment_method, processed_by_id, receipt_number \\ nil)
Circulation.waive_fine(fine_id, reason, waived_by_id)
```

- `pay_fine/5` supports **partial payments**: it accumulates `paid_amount`, recomputes `balance`, and promotes the status `pending → partial_paid → paid`. `payment_date` is stamped when fully paid; `receipt_number` records the reference.
- `waive_fine/3` sets `waived: true`, `waived_status: "waived"`, and stamps `waived_date`, `waived_reason`, and `waived_by_id`.
- Routes: list (`/fines`), new manual fine (`/fines/new`), detail (`/fines/:id`), payment UI (`/fines/:id/payment`), waive UI (`/fines/:id/waive`).

For the full rate and cap logic, see [Fine Calculation](fine-calculation.md).

## Report Page (Overview + Usability)

**Route:** `/manage/glam/library/circulation/report` — `VoileWeb.Dashboard.Glam.Library.Circulation.Report`.

The Report page has two tabs.

### Overview tab

Circulation statistics scoped by node and optional year/month filter row:

- Per-status transaction counts (`active`, `returned`, `overdue`, `lost`, `damaged`, `canceled`).
- Per-status reservation counts (`pending`, `available`, `picked_up`, `expired`, `cancelled`).
- Per-status fine counts plus totals (`total_amount`, `total_paid`, outstanding `balance`).
- Backed by `Circulation.get_detailed_circulation_stats(node_id, year: …, month: …)`.

The shared **filter row** (super admin: node select; year select; month select — month stays disabled until a year is chosen) is used by both tabs.

### Usability (Pemanfaatan) tab

Added in v0.1.55. It answers "how much is the library being used?" through `Voile.get_usability_stats/2` (a defdelegate to `Voile.Schema.Library.Circulation.get_usability_stats/2`):

```elixir
Voile.get_usability_stats(node_id \\ nil, opts \\ [])
# opts: [year: integer, month: integer, limit: integer]
```

- **Filter row:** node, year, month (independent of the Overview tab filters).
- **Summary cards:** *Total Loans*, *Unique Borrowers* (distinct members with loans), *Library Visits* (visitor log check-ins).
- **Rankings** (each capped at the top **50** rows, `limit` default 50):
  - **Most Loaned Titles** — collections ranked by loan count.
  - **Most Active Members** — members ranked by loan count.
  - **Most Frequent Visitors** — visitors ranked by check-in count (from `VisitorLog`).
- Each ranking is its own paginated table at **5 rows per page**, with independent pagination per ranking (`collections`, `members`, `visitors`).
- Loans are filtered by `transaction_date`, visits by `check_in_time`, both within the selected year/month period.

## Loan Reminders

**Route:** `/manage/glam/library/circulation/loan_reminders` — `VoileWeb.Dashboard.Glam.Library.Circulation.LoanReminderLive`.

A staff tool for manually reminding members with active loans:

- Lists members with active loans via `Circulation.list_members_with_active_loans_paginated/3`, showing each member's active loan count and earliest/latest due dates.
- Search (name, email, identifier), sort by name / loan count / due date, and pagination (10 per page).
- Node filter for super admins; staff are scoped to their own node.
- **View member's active loans** (`view_loans` event) via `Circulation.list_member_active_transactions/1`.
- **Send reminder** — queues an email per member through `Voile.Notifications.LoanReminderEmail` / `EmailQueue`.

## Requisitions

Schema `lib_requisitions` (context functions in `Circulation`):

- Request types: `purchase_request | interlibrary_loan | digitization_request | reference_question`.
- Statuses: `submitted | reviewing | approved | rejected | fulfilled | cancelled` (no "ordered"/"received" states).
- Priorities: `low | normal | high | urgent`.
- Staff actions: `assign_requisition/2` (sets `reviewing`), `approve_requisition/2`, `reject_requisition/3`, `fulfill_requisition/1` (only from `approved`, stamps `fulfilled_date`).
- Routes: `/requisitions`, `/requisitions/new`, `/requisitions/:id`, `/requisitions/:id/edit`.

## Circulation History

Schema `lib_circulation_histories` records every event (`loan`, `return`, `renewal`, `item_status_change`, …) with `event_date`, `member_id`, `item_id`, `transaction_id`, `reservation_id`, `fine_id`, `processed_by_id`, `description`, and `ip_address`.

- Routes: `/circulation_history` and `/circulation_history/:id`.
- Listing helpers: `list_circulation_history_paginated_with_filters/3`, `…_by_node/4` (node-scoped), `get_item_history/1`, `get_member_history/1`, `count_history_by_date/1`, `count_history_by_date_and_type/2`.

## Batch / Maintenance Operations

- `Circulation.process_overdue_items/0` — marks active transactions past due as `is_overdue` and creates `overdue` fines per member-type rules.
- `Circulation.expire_old_reservations/0` — batch-expires stale reservations.
- `Circulation.process_auto_renewals/0` — auto-renews transactions due within 2 days for member types with `can_renew` and remaining renewals.

## Related Documentation

- [Ledger Implementation](ledger-implementation.md) — the single-page transaction desk
- [Fine Calculation](fine-calculation.md) — holiday modes, rates and caps
- [Catalog Module Guide](../catalog/module-guide.md) — items & collections that circulate
