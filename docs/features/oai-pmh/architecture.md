# OAI-PMH Architecture in Voile

## System Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                    External Harvesters                       │
│  (Digital Libraries, Aggregators, Research Platforms)        │
└────────────────────┬────────────────────────────────────────┘
                     │ HTTP GET/POST
                     │ /api/oai?verb=...
                     ▼
┌─────────────────────────────────────────────────────────────┐
│              Phoenix Router (Public API)                     │
│  Route: GET/POST /api/oai                                    │
└────────────────────┬────────────────────────────────────────┘
                     │
                     ▼
┌─────────────────────────────────────────────────────────────┐
│         OaiPmhController (HTTP Layer)                        │
│  - Parse verb & parameters                                   │
│  - Validate inputs                                           │
│  - Route to verb handlers                                    │
└────────────────────┬────────────────────────────────────────┘
                     │
                     ▼
┌─────────────────────────────────────────────────────────────┐
│         Voile.OaiPmh (Business Logic)                        │
│  - Query database (Items, Collections)                       │
│  - Set granularity: items | collections | collection:CODE    │
│  - Apply filters (date, set)                                 │
│  - Format metadata (Dublin Core, MARC21slim)                 │
│  - Generate resumption tokens                                │
└────────────────────┬────────────────────────────────────────┘
                     │
        ┌────────────┴────────────┐
        ▼                         ▼
┌──────────────┐         ┌──────────────────┐
│   Database   │         │  XmlBuilder      │
│              │         │                  │
│ - Items      │         │ - Build XML      │
│ - Collections│         │ - Apply schemas  │
│ - Nodes      │         │ - Format DC      │
└──────────────┘         └────────┬─────────┘
                                  │
                                  ▼
                         ┌──────────────────┐
                         │  XML Response    │
                         │  (OAI-PMH 2.0)   │
                         └──────────────────┘
```

## Data Flow

### Identify Request
```
User Request → OaiPmhController → Voile.OaiPmh.identify()
     ↓
Config + DB Query (min(items.updated_at) for earliestDatestamp)
     ↓
XmlBuilder.build_response()
     ↓
XML Response (repository info)
```

### ListRecords Request
```
User Request (with filters) → OaiPmhController
     ↓
Voile.OaiPmh.list_records([from: date, set: set_spec])
     ↓
Set-Granularity Routing:
   - set=nil / "items"            → item-level records
   - set="collections"            → collection-level records
   - set="collection:<CODE>"      → items of one collection
     ↓
Database Query:
   - Filter: collections.status = 'published'
   - Filter: items.updated_at >= from_date (or collections.updated_at for set=collections)
   - Filter: collection_code = set (for collection:CODE)
   - Paginate: LIMIT 50
     ↓
Format as Dublin Core (oai_dc) or MARC21slim (marc21) metadata
     ↓
Generate resumption token (if more results)
     ↓
XmlBuilder.build_response()
     ↓
XML Response (records + token)
```

## Component Responsibilities

### 1. OaiPmhController
- HTTP request handling
- Parameter validation
- Error code mapping
- Content-type headers

### 2. Voile.OaiPmh
- Business logic
- Database queries
- Metadata mapping
- Token management
- Date/set filtering

### 3. XmlBuilder
- XML generation
- Schema compliance
- Namespace handling
- Dublin Core formatting

## Database Schema

```
┌─────────────────┐
│   collections   │
│─────────────────│
│ id              │◄────┐
│ collection_code │     │
│ title           │     │
│ description     │     │
│ status          │     │ (only 'published' exposed)
│ updated_at      │     │
└─────────────────┘     │
                        │
┌─────────────────┐     │
│     items       │     │
│─────────────────│     │
│ id              │     │
│ item_code       │     │
│ inventory_code  │     │
│ barcode         │     │
│ collection_id   │─────┘
│ status          │
│ updated_at      │ (used for date filtering)
└─────────────────┘
```

## OAI Identifier Format

```
oai:{repository-id}:item:{item-id}
 │       │            │      │
 │       │            │      └─ UUID from items.id
 │       │            └──────── Resource type (always "item")
 │       └───────────────────── From config: oai_pmh_repository_id
 └───────────────────────────── OAI-PMH standard prefix

Example: oai:library.university.edu:item:550e8400-e29b-41d4-a716-446655440000
```

## Set Specification Format

```
collection:{collection-code}
     │            │
     │            └─ From collections.collection_code
     └────────────── Static prefix

Example: collection:BK001
```

## Set Granularity

Three documented setSpec values control the record granularity (the first two are virtual top-level sets advertised by ListSets):

| setSpec | Records returned | Identifier pattern |
|---------|------------------|--------------------|
| `items` (default) | Item-level records | `oai:{repo-id}:item:{item-id}` |
| `collections` | Collection-level records | `oai:{repo-id}:collection:{collection_code}` |
| `collection:CODE` | Items of one collection | `oai:{repo-id}:item:{item-id}` |

Omitting the `set` argument harvests item-level records, same as `set=items`.

## Resumption Token Structure

```json
{
  "offset": 100,                // Database offset
  "cursor": 1,                  // Current page number
  "timestamp": 1705320600,      // Token creation time
  "metadataPrefix": "oai_dc",   // Selective-harvest args (since v0.1.51)
  "from": "2024-01-01T00:00:00Z",
  "until": null,
  "set": "collection:BK001"
}
```

The `metadataPrefix`/`from`/`until`/`set` keys are included only when the original request supplied them, and are carried forward so a **token-only** continuation request reproduces the original harvest.

Encoded as Base64 → `eyJvZmZzZXQiOjEwMCwi...`

Expires after 60 minutes. Expired or malformed tokens **silently reset** to a fresh token (`fresh_token/1`) instead of raising `badResumptionToken` — the request succeeds but restarts the list.

## Request/Response Flow

### Example: Harvesting All Records

```
1. Initial Request:
   GET /api/oai?verb=ListRecords&metadataPrefix=oai_dc

2. Response:
   - 50 records (page 1)
   - <resumptionToken cursor="0" completeListSize="250">ABC123</resumptionToken>

3. Next Request:
   GET /api/oai?verb=ListRecords&resumptionToken=ABC123

4. Response:
   - 50 records (page 2)
   - <resumptionToken cursor="1" completeListSize="250">DEF456</resumptionToken>

5. Continue until no resumptionToken returned
```

## Security & Access Control

```
┌─────────────────────────────────────┐
│  OAI-PMH Endpoint (/api/oai)        │
│  - Public (no authentication)       │
│  - Rate limiting recommended        │
└─────────────────────────────────────┘
           │
           ▼
┌─────────────────────────────────────┐
│  Data Filtering                     │
│  - Only published collections       │
│  - No draft/archived collections    │
│  - Items with status != "active"    │
│    are emitted as soft deletes      │
│    (status="deleted" headers)       │
└─────────────────────────────────────┘
```

## Performance Optimization

### Database Indexes
```sql
-- Required for date-based harvesting
CREATE INDEX idx_items_updated_at ON items(updated_at);

-- Required for filtering published collections
CREATE INDEX idx_collections_status ON collections(status);

-- Required for set filtering
CREATE INDEX idx_collections_collection_code ON collections(collection_code);
```

### Query Patterns
- Offset-based pagination (LIMIT/OFFSET)
- Selective preloading (only when needed)
- WHERE clause filtering at DB level
- Efficient date range queries

## Error Handling

```
User Request
    │
    ▼
Validation
    │
    ├─ Valid ──────────► Process Request ──► XML Response
    │
    └─ Invalid ────────► Map Error Code ───► Error XML
                            │
                            ├─ badArgument
                            ├─ badVerb
                            ├─ cannotDisseminateFormat
                            ├─ idDoesNotExist
                            └─ noRecordsMatch
```

Notes:

- **Expired/invalid resumption tokens** do not produce `badResumptionToken`; `decode_resumption_token/1` silently resets to a **fresh token** (`fresh_token/1`), so the request proceeds from the first page.
- **`noSetHierarchy` is never emitted** — `ListSets` is always available (the two virtual granularity sets `items`/`collections` are always advertised).
- `earliestDatestamp` (Identify) is derived from `min(items.updated_at)` at request time, keeping it consistent with the datestamp values used for `from`/`until` selective harvesting.
