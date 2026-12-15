# Visitor Management - Quick Start Guide

## Overview

The Visitor Management System allows you to track visitors (check-in and check-out), collect feedback during check-out, and generate comprehensive reports. It's designed for libraries, museums, and other public institutions that need to monitor visitor traffic and satisfaction.

## Quick Setup (5 minutes)

### 1. Run Migrations

```bash
cd voile
mix ecto.migrate
```

The system uses your existing `mst_locations` table for room/location data.

Note: the Visitor Management system was refactored to use the existing `mst_locations` master data instead of a separate `visitor_rooms` table. See the "Refactoring notes" section below for important migration and API changes. No additional seeding is needed - the system uses your existing location data.

### 2. Configure Locations (Use Existing Master Data)

Ensure your `mst_locations` table has locations configured.

### 3. Access the Features

#### For Visitors (Public - No Login Required)

| Page | URL | Purpose |
|------|-----|---------|
| Check-In | `/visitor` | Register a visit |
| Check-Out | `/visitor/checkout` | End a visit (with optional feedback) |

#### For Staff/Admin (Login Required)

| Page | URL | Purpose |
|------|-----|---------|
| Statistics | `/manage/visitor/statistics` | Visitor and survey statistics |
| Statistics by Location | `/manage/visitor/statistics/node` | Per-node, per-location matrix |
| Visitor Logs | `/manage/visitor/logs` | Raw check-in/check-out entries |
| Logs CSV Export | `/manage/visitor/logs/export` | Download logs as CSV |
| Surveys | `/manage/visitor/surveys` | Survey submissions from check-out |

#### Manage Locations

Use your existing master data management interface to manage locations that appear in the visitor system.

## Key Features

### 🎯 Public Visitor Check-In

1. Select your location (node)
2. Choose the location you're visiting
3. Enter your ID/name with built-in virtual keyboard
4. Tap "Check In"

### 🚪 Public Visitor Check-Out

1. Go to `/visitor/checkout`
2. Select the node and location
3. Enter the identifier you used at check-in
4. Tap "Check Out"
5. Optionally leave a star rating and comment

### 📊 Statistics Dashboard (Staff/Admin)

Filterable by:

- Date range
- Location/Node
- Specific location

Statistics shown:

- Total visitors
- Unique visitors
- Average rating
- Visitors by location
- Visitors by origin/type
- Rating distribution
- Daily visitor trends

### 🗺️ Statistics by Location (Staff/Admin)

- Open `/manage/visitor/statistics/node`
- View the matrix of visits grouped by node and location
- Compare footfall across locations within each node

### ⚙️ Location Management

Locations come from the existing master data (`mst_locations`).

## Usage Examples

### Configure a Location for Visitors

1. Go to your master locations management interface
2. Find or create a location in `mst_locations`
3. Set these fields:
   - **node_id:** The library branch/node
   - **location_name:** Name shown to visitors (e.g., "Main Lobby")
   - **description:** Optional description
   - **is_active:** Set to `true` to make it visible to visitors
4. Save the location

### View Today's Visitors

1. Go to `/manage/visitor/statistics`
2. Set date range to today
3. Optionally filter by location or node
4. View the statistics and charts

### Check In a Visitor (Kiosk Mode)

1. Navigate to `/visitor` on a tablet/kiosk
2. Tap your location (node)
3. Tap the location you're visiting
4. Use the virtual keyboard to enter your ID or name
5. (Optional) Select where you're from
6. Tap "Check In"

### Check Out a Visitor (Kiosk Mode)

1. Navigate to `/visitor/checkout` on the kiosk
2. Tap the node and location
3. Enter the identifier used at check-in
4. Tap "Check Out"
5. (Optional) Leave a star rating and comment

## Common Visitor Origins

The system includes these default visitor types:

You can use these to segment your visitor data in reports.

## Data Structure

### Visitor Log Entry
```elixir
%{
  visitor_identifier: "12345" or "John Doe",
  visitor_origin: "Student",
  location_id: 1,
  node_id: 1,
  check_in_time: ~U[2024-02-04 12:30:00Z],
  check_out_time: ~U[2024-02-04 15:00:00Z],
  ip_address: "192.168.1.100",
  user_agent: "Mozilla/5.0..."
}
```

### Survey Entry (submitted at check-out)
```elixir
%{
  rating: 5,
  comment: "Great facilities and helpful staff!",
  location_id: 1,
  node_id: 1,
  survey_type: "general"
}
```

## Tips & Best Practices

### For Kiosk Deployments
1. Use a tablet in landscape mode
2. Enable kiosk mode in your browser to prevent navigation
3. Mount the tablet at an accessible height
4. Consider adding clear signage directing visitors to check in
5. Use the virtual keyboard for easier touch input
6. Point check-in at `/visitor` and check-out at `/visitor/checkout`

### For Data Analysis
1. Review statistics weekly to identify trends
2. Monitor average ratings to gauge satisfaction
3. Check visitor distribution across locations for space planning
4. Read comments regularly to identify improvement areas
5. Use the statistics-by-location page to compare locations
6. Export logs periodically with the CSV export for long-term analysis

### For Location Setup
1. Name locations clearly and consistently
2. Set logical display orders (entrance → interior spaces)
3. Keep active locations relevant (deactivate unused spaces)
4. Update descriptions seasonally if needed
5. Group similar locations across nodes for consistency

## Troubleshooting

**Q: I don't see any locations when trying to check in**
- Ensure `is_active` is `true` for locations in `mst_locations`
- Verify the node has at least one active location

**Q: Statistics showing zero visitors**
- Check the date range filter
- Verify visitors actually checked in during the period

**Q: Virtual keyboard not responding**
- Check browser console for JavaScript errors
- Ensure Phoenix LiveView is properly connected

**Q: Can't manage visitor locations**
- Locations are managed through the existing master data interface, not a dedicated visitor page

## Refactoring notes

- Migration file: `priv/repo/migrations/20260204162521_refactor_visitor_to_use_locations.exs`
- What changed:
  - `visitor_room_id` columns were renamed to `location_id` in `visitor_logs` and `visitor_surveys`
  - The `visitor_rooms` table and associated schema/UI were removed
  - LiveViews and context functions now use `Master.list_locations(node_id: ..., is_active: true)`
- After pulling latest code, run the migration:

```bash
mix ecto.migrate
```

- Verify locations in `mst_locations` have `node_id`, `location_name`, and `is_active = true`.

## Next Steps

1. ✅ Verify locations in `mst_locations` are configured
2. ✅ Test the check-in flow at `/visitor`
3. ✅ Test the check-out flow at `/visitor/checkout`
4. ✅ Review the statistics dashboard
5. ✅ Check the statistics-by-location matrix
6. 📝 Share the visitor URLs with your staff
7. 📊 Set up regular reporting schedules
8. 🔄 Adjust location configurations as needed

## Need More Help?

- Read the full documentation: [Visitor Management index](index.md)
- Contact your system administrator

---

**Happy Tracking! 📊📚**
