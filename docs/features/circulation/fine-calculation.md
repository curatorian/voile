# Fine Calculation — Holiday-Aware Overdue Fines

## Overview

The fine system supports two counting modes, and since v0.1.x the choice is **automatic** based on the library's calendar configuration:

1. **Business days mode** — excludes the node's holidays and weekly non-business days from overdue counting.
2. **All days mode** — counts every calendar day, including holidays and weekends.

The mode is decided automatically: `Voile.Schema.Library.Circulation.should_skip_holidays_in_fines?/1` checks whether **any** holidays or weekly schedules are configured for the item's node. If none are configured, the library is assumed to be open every day and **all calendar days are counted**; otherwise only business days are counted.

```elixir
Circulation.should_skip_holidays_in_fines?(unit_id \\ nil)
# true  → count all calendar days (no holidays/schedules configured)
# false → count business days only (holidays/schedules exist)

# Internal helpers
Circulation.has_any_holidays_configured?(unit_id \\ nil)     # active entries with schedule_type == "holiday"
Circulation.has_weekly_schedule_configured?(unit_id \\ nil)  # active entries with schedule_type == "schedule"
```

Configuration lives in the holidays table (`lib_holidays`):

- **Holidays & weekly schedule UI:** `/manage/settings/holidays` (with a bulk importer at `/manage/settings/holidays/import`).
- **Node loan-rule overrides:** `/manage/settings/nodes/rules` — a node applies its own `max_days`, `fine_per_day`, `max_fine`, etc. only when `override_loan_rules` is enabled for that node.

## How It Works

### Transaction schema functions

Three functions are available in `Voile.Schema.Library.Transaction`:

```elixir
# 1. Business days only (excludes holidays/non-business days)
Transaction.days_overdue(transaction)
# Returns: 7 (if 7 business days late) — scoped to the transaction's unit_id

# 2. All calendar days (includes everything)
Transaction.calendar_days_overdue(transaction)
# Returns: 10 (if 10 total days late)

# 3. Flexible calculation with flag
Transaction.calculate_days_overdue(transaction, skip_holidays)
# skip_holidays = false (default): business days
# skip_holidays = true:            all calendar days
```

`days_overdue/1` uses `LibHoliday.business_days_between/3` with the transaction's `unit_id`, so the same holiday calendar that drives due dates also drives overdue counting. These two sections (`days_overdue`, `calendar_days_overdue`) are accurate as documented — `days_overdue` counts business days for the item's node, `calendar_days_overdue` counts `Date.diff(today, due_date)` unconditionally.

### Circulation context functions

```elixir
alias Voile.Schema.Library.Circulation

# Calculate days for fine with option
days = Circulation.calculate_days_for_fine(transaction, skip_holidays: true)
# Returns total days when skip_holidays: true
# Returns business days when skip_holidays: false (default)

# Calculate fine amount with option
amount = Circulation.calculate_fine_amount(transaction, member_type, skip_holidays: true)
```

## Rate Resolution: LoanRuleResolver

The per-day rate and cap used at **return time** come from `Voile.Schema.Library.LoanRuleResolver.resolve_rules(node, member_type)`:

```elixir
rules = LoanRuleResolver.resolve_rules(node, member_type)
# 1. node rules, only if node.override_loan_rules == true
# 2. otherwise member-type rules
# 3. otherwise system defaults (fine_per_day 5000, max_fine 100000, IDR)
```

Fallback rate: when `fine_per_day` is `nil` or `0`, the effective daily rate is **1000 currency units per day** (`Decimal.new("1000")` in `calculate_fine_amount/3` and in the member-type normalization). A `max_fine` of `nil` or `0` means **no cap** — the full `days_overdue × fine_per_day` amount applies; any positive `max_fine` caps the fine (`Decimal.min/2`).

## Invocation: `return_item/3`

The entry point takes exactly **three** arguments; all options go inside the attrs map:

```elixir
Circulation.return_item(transaction_id, librarian_id, attrs \\ %{})
```

- `attrs[:skip_holidays]` — `true` forces all-days counting, `false` forces business-day counting. **Omitted**: the automatic mode from `should_skip_holidays_in_fines?/1` decides.
- `attrs[:node]` / `attrs[:node_id]` — for node-aware rule resolution; otherwise the item's node is used.

```elixir
# Automatic holiday mode (recommended)
{:ok, transaction} = Circulation.return_item(transaction_id, librarian_id, %{})

# Force all-calendar-day counting
{:ok, transaction} = Circulation.return_item(transaction_id, librarian_id, %{skip_holidays: true})

# Force business-day counting (holidays excluded)
{:ok, transaction} = Circulation.return_item(transaction_id, librarian_id, %{skip_holidays: false})
```

!!! warning "Arity"
    `return_item/4` (a fourth, separate `skip_holidays` argument) does **not** exist. The old keyword form `return_item(id, librarian_id, %{}, skip_holidays: true)` raises an error. `skip_holidays` belongs **inside** the attrs map.

## Fine Description

The created fine's `description` records which mode was used:

- **Business days mode:** `"Late return fine - 7 business days overdue at 5000/day (holidays excluded)"`
- **All days mode:** `"Late return fine - 10 calendar days overdue at 1000/day (all days counted)"`

The rate shown is the resolved `fine_per_day` from `LoanRuleResolver`.

## Scenario Example

**Scenario:** a book was due on Monday, October 1, 2025 and is returned on Monday, October 15, 2025. The node has two holidays plus weekends configured as non-business days.

- **Calendar days:** 14
- **Business days:** 10

| Mode | Calculation | Fine |
|------|-------------|------|
| `skip_holidays: false` (auto, holidays configured) | 10 × fine_per_day | e.g. Rp 50,000 at 5,000/day |
| `skip_holidays: true` | 14 × fine_per_day | e.g. Rp 70,000 at 5,000/day |

If the node has **no** holiday/schedule entries at all, the automatic mode counts all 14 calendar days without needing an explicit flag.

## Testing

```elixir
alias Voile.Schema.Library.{Transaction, Circulation}
alias Voile.Schema.Master.MemberType

transaction = Repo.get(Transaction, transaction_id)
member_type = Repo.get(MemberType, member_type_id)

# Check the automatic mode for a node
Circulation.should_skip_holidays_in_fines?(unit_id)
# → true when that node has no active holidays or weekly schedules

# Business days mode
business_days = Transaction.calculate_days_overdue(transaction, false)

# All days mode
all_days = Transaction.calculate_days_overdue(transaction, true)
```

## Notes

- Holidays are stored per node (`unit_id`) with system-wide entries as fallback (`unit_id: nil`); lookups are cached in ETS for 1 hour (`LibHoliday`).
- The `max_fine` cap from `LoanRuleResolver.resolve_rules/2` is respected in both modes.
- Fines are created automatically on return of overdue items (`fine_type: "overdue"`, `fine_status: "pending"`); payment handling is covered in the [Circulation Module Guide](module-guide.md#payment-and-waiver).
