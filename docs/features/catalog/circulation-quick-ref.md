# Catalog & Circulation Quick Reference

Compact reference for the catalog and circulation surfaces — real routes, real statuses, real function signatures. For full descriptions see the [Circulation Module Guide](../circulation/module-guide.md) and the [Catalog Module Guide](module-guide.md).

## Module Quick Links

### Catalog
- **Dashboard:** `VoileWeb.Dashboard.Catalog.Index`
- **Collections:** `VoileWeb.Dashboard.Catalog.CollectionLive.*`
- **Items:** `VoileWeb.Dashboard.Catalog.ItemLive.*`

### Circulation
- **Dashboard:** `VoileWeb.Dashboard.Glam.Library.Circulation.Index`
- **Transactions:** `VoileWeb.Dashboard.Glam.Library.Circulation.Transaction.*`
- **Reservations:** `VoileWeb.Dashboard.Glam.Library.Circulation.Reservation.*`
- **Requisitions:** `VoileWeb.Dashboard.Glam.Library.Circulation.Requisition.*`
- **Fines:** `VoileWeb.Dashboard.Glam.Library.Circulation.Fine.*`
- **History:** `VoileWeb.Dashboard.Glam.Library.Circulation.CirculationHistory.*`
- **Report:** `VoileWeb.Dashboard.Glam.Library.Circulation.Report`
- **Loan reminders:** `VoileWeb.Dashboard.Glam.Library.Circulation.LoanReminderLive`

## Route Quick Reference

### Catalog routes

```text
/manage/catalog                                # Overview
/manage/catalog/labels                         # Label printing (ItemLive.Labels)
/manage/catalog/collections                    # Collections list
/manage/catalog/collections/new                # New collection
/manage/catalog/collections/search             # Search collections
/manage/catalog/collections/add-item/:collection_id  # Add item to collection
/manage/catalog/collections/import             # Unified Import & Export
/manage/catalog/collections/review             # Collection review (queue)
/manage/catalog/collections/review/:id         # Review one collection
/manage/catalog/collections/submitted          # Member-submitted collections
/manage/catalog/collections/submitted/:id      # Edit submitted collection
/manage/catalog/collections/:id/edit           # Edit collection
/manage/catalog/collections/:id                # Collection details
/manage/catalog/collections/:id/show/edit      # Edit from detail page
/manage/catalog/collections/:id/attachments    # Collection attachments
/manage/catalog/items                          # Items list
/manage/catalog/items/new                      # New item
/manage/catalog/items/:id/edit                 # Edit item
/manage/catalog/items/:id                      # Item details
/manage/catalog/items/:id/show/edit            # Edit from detail page
/manage/catalog/attachments                    # Attachment list
/manage/catalog/attachments/:id/access         # Attachment access management
/manage/catalog/asset-vault                    # Asset vault
/manage/catalog/transfers                      # Transfer requests
/manage/catalog/transfers/:id                  # Transfer request detail
/manage/catalog/stock_opname                   # Stock opname (+ /new, /report, /:id, /:id/scan, /:id/review)
```

### Circulation routes

```text
/manage/glam/library/circulation                        # Dashboard
/manage/glam/library/circulation/report                 # Report (Overview + Usability)
/manage/glam/library/circulation/loan_reminders         # Manual reminders
/manage/glam/library/circulation/transactions           # Transactions list
/manage/glam/library/circulation/transactions/checkout  # Checkout
/manage/glam/library/circulation/transactions/:id/return # Return
/manage/glam/library/circulation/transactions/:id/renew # Renew
/manage/glam/library/circulation/transactions/:id       # Transaction detail
/manage/glam/library/circulation/reservations           # Reservations list
/manage/glam/library/circulation/reservations/new       # New reservation
/manage/glam/library/circulation/reservations/:id       # Reservation detail
/manage/glam/library/circulation/requisitions           # Requisitions list
/manage/glam/library/circulation/requisitions/new       # New requisition
/manage/glam/library/circulation/requisitions/:id       # Requisition detail
/manage/glam/library/circulation/requisitions/:id/edit  # Edit requisition
/manage/glam/library/circulation/fines                  # Fines list
/manage/glam/library/circulation/fines/new              # New fine
/manage/glam/library/circulation/fines/:id              # Fine detail
/manage/glam/library/circulation/fines/:id/payment      # Payment UI
/manage/glam/library/circulation/fines/:id/waive        # Waive UI
/manage/glam/library/circulation/circulation_history    # History list
/manage/glam/library/circulation/circulation_history/:id # History detail

/manage/glam/library/ledger                             # Ledger member search
/manage/glam/library/ledger/transact/:id                # Ledger transaction desk
/manage/glam/library/read_on_spot                       # Read-on-spot (+ /scan, /report, /report/detail)
```

## Context Function Signatures (verified)

```elixir
alias Voile.Schema.Library.Circulation

# Transactions (positional args)
Circulation.checkout_item(member_id, item_id, librarian_id, attrs \\ %{})
Circulation.return_item(transaction_id, librarian_id, attrs \\ %{})   # attrs: :skip_holidays, :node, :node_id
Circulation.renew_transaction(transaction_id, librarian_id, attrs \\ %{})

# Reservations
Circulation.create_reservation(member_id, item_id, librarian_id, attrs \\ %{})  # item-level
Circulation.create_reservation(member_id, item_id)                              # simplified
Circulation.create_collection_reservation(member_id, collection_id, attrs \\ %{})
Circulation.fulfill_reservation(reservation_id, librarian_id, attrs \\ %{})
Circulation.mark_reservation_available(reservation_id, processed_by_id)
Circulation.cancel_reservation(reservation_id, reason \\ nil)

# Fines
Circulation.pay_fine(fine_id, payment_amount, payment_method, processed_by_id, receipt_number \\ nil)
Circulation.waive_fine(fine_id, reason, waived_by_id)
Circulation.create_fine(attrs \\ %{})
Circulation.delete_fine(fine)

# Online payments (Xendit)
Circulation.create_payment_link_for_fine(fine_id, processed_by_id, opts \\ [])
Circulation.handle_payment_webhook(webhook_payload)

# Stats & queries
Circulation.get_circulation_stats(node_id \\ nil, opts \\ [])
Voile.get_usability_stats(node_id \\ nil, opts \\ [])   # Report › Usability tab
Circulation.list_overdue_transactions(limit \\ 500)
Circulation.list_member_active_transactions(member_id)
Circulation.list_member_unpaid_fines(member_id)
Circulation.get_member_outstanding_fine_amount(member_id)
Circulation.count_active_transactions(node_id)
Circulation.count_overdue_transactions(node_id)
Circulation.count_active_reservations(node_id)
Circulation.sum_outstanding_fines(node_id)
```

## Status Enums (verified from schemas)

### Collection (`status`) — `draft | pending | published | archived`
Access levels — `public | private | restricted`

### Item
- `status` — `active | inactive | lost | damaged | discarded`
- `availability` — `available | loaned | reserved | reference_only | non_circulating | maintenance | conservation | in_processing | exhibition | restricted | in_transit | missing | quarantine`
- `condition` — `excellent | good | fair | poor | damaged`

### Transaction (`status`) — `active | returned | overdue | lost | damaged | canceled`
Transaction types — `loan | return | renewal | lost_item | damaged_item | cancel`

### Reservation (`status`) — `pending | available | picked_up | expired | cancelled`
(no `fulfilled` value)

### Requisition (`status`) — `submitted | reviewing | approved | rejected | fulfilled | cancelled`
Types — `purchase_request | interlibrary_loan | digitization_request | reference_question`

### Fine (`fine_status`) — `pending | partial_paid | paid | waived`
Fine types — `overdue | lost_item | damaged_item | processing`
Payment methods — `cash | credit_card | debit_card | bank_transfer | online | ewallet | qris | qr_code | virtual_account | retail_outlet`

## REST API v1 Surface

All `/api/v1/*` routes require authentication (API token via `?token=` query parameter or `Authorization: Bearer` header) and pass through a rate limiter (100 req/min unauthenticated, 1000 req/min authenticated).

```text
GET   /api                                  # API info
GET   /api/oai                              # OAI-PMH endpoint (public, no auth)

# /api/v1
resources  /collections                     # CRUD (except new/edit)
resources  /items                           # CRUD (except new/edit)
resources  /fines                           # CRUD (except new/edit)
resources  /users                           # index, show
resources  /circulation_history             # CRUD (except new/edit)
GET        /circulation/:identifier             # Member circulation summary
GET        /circulation/:identifier/transactions
GET        /circulation/:identifier/history
GET        /circulation/:identifier/fines
GET        /collection_types
GET        /collection_types/details
GET        /digital-collections
GET        /digital-collections/:id
GET        /units
resources  /tokens                          # API token management
POST       /tokens/:token_id/rotate         # Rotate token
```

There is no `/api/catalog/*` or `/api/circulation/checkout` endpoint — checkouts and returns happen through the dashboard LiveViews (see [Circulation Module Guide](../circulation/module-guide.md)).

## Common Errors & Solutions

| Error | Cause | Solution |
|-------|-------|----------|
| "Item is loaned" | Item availability is not `available` | Return the item first, or place a reservation |
| "Member not eligible" | Too many active loans or outstanding fines exceed `max_fine` | Check the member's loans and fines |
| "Cannot renew" | `max_renewals` reached, `can_renew` false, or fines over the limit | Review the member type policy |
| "Member type does not have access to this collection" | Collection not in the member type's `allowed_collections` | Update the member type's collection access |

## Related Documentation

- [Circulation Module Guide](../circulation/module-guide.md) — complete circulation documentation
- [Catalog Module Guide](module-guide.md) — complete catalog documentation
- [Fine Calculation](../circulation/fine-calculation.md) — holiday modes, rates, caps
- [Ledger Implementation](../circulation/ledger-implementation.md) — transaction desk
