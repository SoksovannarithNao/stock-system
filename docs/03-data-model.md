# 03 — Data Model

> Status: Draft v0.1 · 2026-12-02
> Related: [02 — Architecture](02-architecture.md), [04 — Offline Sync](04-offline-sync.md), [05 — Import & Export](05-import-export.md)

## 1. Modeling principles

1. **Client-generated IDs.** Every synced record gets a UUIDv7 on the device before it is saved. IDs are globally unique, time-sortable, and survive offline creation.
2. **The stock ledger is append-only.** `stock_movements` rows are inserted, never updated or deleted. Corrections are new movements.
3. **Balances are derived.** `stock_balances` is a cache computed from movements, not a separately editable value.
4. **Master data is soft-deleted.** Products, categories, and locations use `deleted_at` tombstones so deletes can propagate.
5. **Money and quantity are integers.** No floating point for values that affect totals. Money is stored in minor units; quantities in scaled integer units.
6. **Server sequence is the sync clock.** Business timestamps are for display and audit; sync ordering uses a server-assigned sequence.
7. **Tenant isolation is explicit on the server.** Every business-owned server row belongs to a `business_id`; the API derives it from the authenticated session, never from the client payload.

## 2. Scalar conventions

| Concept | Storage | Notes |
|---|---|---|
| IDs | `TEXT` (SQLite) / `UUID` (Postgres) | UUIDv7, generated client-side |
| Timestamps | ISO-8601 UTC strings (SQLite) / `timestamptz` (Postgres) | e.g. `2026-12-02T10:15:00.000Z` |
| Money | `INTEGER` minor units | `1250` = 12.50 in a 2-decimal currency |
| Quantity | `INTEGER` scaled ×1000 | `12000` = 12.000 units; `1500` = 1.500 kg |
| Quantity scale | `QTY_SCALE = 1000` | One constant shared by client, server, import/export |
| Booleans | `INTEGER` 0/1 (SQLite) / `boolean` | |
| JSON | `TEXT` (SQLite) / `jsonb` (Postgres) | Only for flexible settings/metadata |

### Why integers

Floating-point arithmetic produces drift in stock balances and totals (`0.1 + 0.2`). All quantities and monetary amounts are integers with a documented scale. Helper functions convert to/from display decimals at the UI and CSV boundaries.

## 3. Common sync columns

Unless stated otherwise, syncable master entities have:

| Column | Type | Description |
|---|---|---|
| `id` | UUID | Primary key, client-generated |
| `created_at` | timestamp | When the record was created on the device |
| `updated_at` | timestamp | Last edit time from the editing device; used for conflict policy |
| `deleted_at` | timestamp, null | Soft-delete tombstone |
| `version` | integer | Server-maintained revision; starts at 1; increments on every applied change |
| `origin_device_id` | UUID | Device that created the record |
| `updated_by` | UUID, null | User who last edited the record |

`stock_movements` intentionally has **no** `updated_at`, `deleted_at`, or `version`.

## 4. Entity catalog

```mermaid
erDiagram
    BUSINESS ||--o{ MEMBERSHIP : has
    USER ||--o{ MEMBERSHIP : joins
    BUSINESS ||--o{ DEVICE : owns
    BUSINESS ||--o{ LOCATION : has
    BUSINESS ||--o{ CATEGORY : has
    BUSINESS ||--o{ PRODUCT : has
    CATEGORY ||--o{ PRODUCT : groups
    PRODUCT ||--o{ STOCK_MOVEMENT : records
    LOCATION ||--o{ STOCK_MOVEMENT : records
    PRODUCT ||--o{ STOCK_BALANCE : has
    LOCATION ||--o{ STOCK_BALANCE : has
    USER ||--o{ STOCK_MOVEMENT : performs
    DEVICE ||--o{ STOCK_MOVEMENT : submits
```

### 4.1 `businesses`

| Column | Type | Rules |
|---|---|---|
| `id` | UUID | PK |
| `name` | text | Required |
| `currency_code` | text | ISO-4217, e.g. `USD` |
| `timezone` | text | IANA name, e.g. `Asia/Phnom_Penh` |
| `settings` | jsonb | Low-stock defaults, negative-stock policy, etc. |
| `created_at` / `updated_at` | timestamp | |

One business per account in v1. The schema does not prevent multiple businesses later.

### 4.2 `users`

| Column | Type | Rules |
|---|---|---|
| `id` | UUID | PK |
| `email` | text | Unique, normalized lowercase |
| `password_hash` | text | Argon2id; never leaves the server |
| `display_name` | text | |
| `is_active` | boolean | |
| `created_at` / `updated_at` / `last_login_at` | timestamp | |

### 4.3 `memberships`

| Column | Type | Rules |
|---|---|---|
| `id` | UUID | PK |
| `business_id` | UUID | FK → businesses |
| `user_id` | UUID | FK → users |
| `role` | text | `owner`, `admin`, `staff`, `viewer` |
| `created_at` | timestamp | |

Unique `(business_id, user_id)`.

### 4.4 `devices`

| Column | Type | Rules |
|---|---|---|
| `id` | UUID | PK, generated on device |
| `business_id` | UUID | FK → businesses |
| `user_id` | UUID | FK → users |
| `name` | text | User-visible device name |
| `platform` | text | `android`, `ios` |
| `app_version` | text | |
| `last_seen_at` | timestamp | Updated on sync |
| `revoked_at` | timestamp, null | Set by owner/admin |
| `remote_wipe_requested_at` | timestamp, null | Optional remote wipe signal |
| `created_at` | timestamp | |

### 4.5 `locations`

| Column | Type | Rules |
|---|---|---|
| `id` | UUID | PK |
| `code` | text | Unique per business; e.g. `MAIN` |
| `name` | text | Required |
| `type` | text | `store`, `warehouse`, `other` |
| `address` | text, null | |
| `is_active` | boolean | Default true |

Plus common sync columns. v1 seeds a default location named "Main".

### 4.6 `categories`

| Column | Type | Rules |
|---|---|---|
| `id` | UUID | PK |
| `name` | text | Required |
| `parent_id` | UUID, null | Self-FK; no cycles |
| `sort_order` | integer | Default 0 |

Plus common sync columns.

### 4.7 `products`

| Column | Type | Rules |
|---|---|---|
| `id` | UUID | PK |
| `sku` | text | Required; unique per business among non-deleted rows |
| `barcode` | text, null | Unique per business when present |
| `name` | text | Required |
| `description` | text, null | |
| `category_id` | UUID, null | FK → categories |
| `unit` | text | Display unit: `pcs`, `kg`, `box`, etc. |
| `cost_price_minor` | integer | Default 0; ≥ 0 |
| `sale_price_minor` | integer | Default 0; ≥ 0 |
| `reorder_level` | integer | Scaled quantity; ≥ 0 |
| `is_active` | boolean | Default true |
| `image_path` | text, null | Local path; image sync is a later phase |

Plus common sync columns.

### 4.8 `stock_movements` (immutable ledger)

| Column | Type | Rules |
|---|---|---|
| `id` | UUID | PK; client-generated |
| `product_id` | UUID | FK → products; required |
| `location_id` | UUID | FK → locations; required |
| `type` | text | See movement types below |
| `quantity_delta` | integer | Signed, scaled; must not be 0 |
| `unit_cost_minor` | integer, null | Cost snapshot at time of movement |
| `currency_code` | text | Snapshot of business currency |
| `reference_type` | text, null | `import`, `transfer`, `count`, `manual`, `purchase`, `sale` |
| `reference_id` | text, null | External or internal reference |
| `transfer_id` | UUID, null | Groups the two halves of a transfer |
| `note` | text, null | Free text |
| `occurred_at` | timestamp | Business time; defaults to now |
| `created_by` | UUID | User ID |
| `device_id` | UUID | Originating device |
| `created_at` | timestamp | Device receipt time |
| `server_received_at` | timestamp, null | Server-assigned; server only |

**Movement types and sign convention**

| Type | Sign | Meaning |
|---|---|---|
| `opening` | + | Opening balance at setup/import |
| `receipt` | + | Stock received |
| `issue` | − | Stock issued/consumed |
| `adjustment_in` | + | Positive correction |
| `adjustment_out` | − | Negative correction |
| `sale` | − | Sold (later) |
| `return_in` | + | Customer return (later) |
| `return_out` | − | Return to supplier (later) |
| `transfer_out` | − | Leaves a location |
| `transfer_in` | + | Arrives at a location |

Enforce the sign for typed movements in the service layer. `adjustment_in`/`adjustment_out` exist so the UI can express intent; the stored value is still signed.

**Immutability enforcement**

- SQLite triggers reject `UPDATE` and `DELETE` on `stock_movements`.
- Server rejects mutation endpoints for movements.
- A correction is a compensating movement linked by `reference_id` or a note.

### 4.9 `stock_balances` (derived cache)

| Column | Type | Rules |
|---|---|---|
| `product_id` | UUID | Composite PK |
| `location_id` | UUID | Composite PK |
| `quantity` | integer | Scaled quantity |
| `updated_at` | timestamp | |

`quantity = SUM(stock_movements.quantity_delta)` for the product/location pair. Rebuilt on demand and repaired by a consistency check. This table is local-only and may also be cached server-side for reporting; it is never the source of truth and is never pushed as an operation.

### 4.10 `change_log` (server)

| Column | Type | Rules |
|---|---|---|
| `seq` | bigserial | Monotonic per business; cursor source |
| `business_id` | UUID | Tenant scope |
| `entity` | text | `product`, `category`, `location`, `stock_movement`, ... |
| `entity_id` | UUID | Record ID |
| `op` | text | `upsert`, `delete` |
| `version` | integer | Record version after apply |
| `payload` | jsonb, null | Change payload or null for deletes |
| `changed_by` | UUID, null | User |
| `device_id` | UUID, null | Originating device |
| `changed_at` | timestamp | Server time |

Index on `(business_id, seq)`.

### 4.11 `sync_op_log` (server)

| Column | Type | Rules |
|---|---|---|
| `op_id` | UUID | PK; idempotency key |
| `business_id` | UUID | Tenant scope |
| `device_id` | UUID | |
| `result` | jsonb | Stored response for duplicate requests |
| `applied_at` | timestamp | |

Retention: long enough to cover realistic retry windows (e.g. 90 days). Duplicate push returns the stored result.

### 4.12 `audit_log` (server)

| Column | Type | Rules |
|---|---|---|
| `id` | UUID | PK |
| `business_id` | UUID | |
| `user_id` | UUID, null | |
| `device_id` | UUID, null | |
| `action` | text | e.g. `product.update`, `role.change`, `device.revoke` |
| `entity` | text, null | |
| `entity_id` | UUID, null | |
| `before` | jsonb, null | |
| `after` | jsonb, null | |
| `ip` | text, null | |
| `created_at` | timestamp | |

Never updated or deleted by application code.

### 4.13 Local-only tables

**`sync_outbox`**

| Column | Type | Description |
|---|---|---|
| `op_id` | UUID | PK; idempotency key |
| `entity` | text | Entity name |
| `entity_id` | UUID | Affected record |
| `op` | text | `insert`, `update`, `delete` |
| `base_version` | integer, null | Version the client edited from |
| `payload` | json | Full record snapshot for the operation |
| `created_at` | timestamp | Ordering within device |
| `attempts` | integer | Default 0 |
| `next_attempt_at` | timestamp, null | Backoff scheduler |
| `state` | text | `pending`, `in_flight`, `failed`, `dead_letter` |
| `last_error` | text, null | Last failure detail |

**`sync_state`** — key/value: `device_id`, `user_id`, `business_id`, `last_pull_cursor`, `last_push_at`, `last_pull_at`, `last_successful_auth_at`.

**`conflicts`** — `id`, `entity`, `entity_id`, `local_payload`, `server_payload`, `detected_at`, `resolution` (`pending`, `keep_local`, `keep_server`, `merged`), `resolved_at`.

**`import_batches`** — `id`, `file_name`, `file_hash`, `format`, `mode`, `status`, `row_count`, `created_count`, `updated_count`, `skipped_count`, `error_count`, `created_at`, `completed_at`.

## 5. Constraints and indexes

### Uniqueness

- `products (business_id, sku)` unique where `deleted_at IS NULL`.
- `products (business_id, barcode)` unique where `barcode IS NOT NULL AND deleted_at IS NULL`.
- `locations (business_id, code)` unique where `deleted_at IS NULL`.
- `memberships (business_id, user_id)` unique.
- `sync_op_log (op_id)` primary key.

### Checks

- `quantity_delta <> 0` on movements.
- `cost_price_minor >= 0`, `sale_price_minor >= 0`, `reorder_level >= 0`.
- `role IN ('owner','admin','staff','viewer')`.
- Transfer pairs: same product, quantity sum zero, same `transfer_id`, one `transfer_out` and one `transfer_in`.

### Query indexes

- Products: `(sku)`, `(barcode)`, `(category_id)`, `(is_active, deleted_at)`, name search index.
- Movements: `(product_id, occurred_at DESC)`, `(location_id, occurred_at DESC)`, `(created_at)`, `(transfer_id)`.
- Balances: PK `(product_id, location_id)`.
- Outbox: `(state, next_attempt_at, created_at)`.
- Change log: `(business_id, seq)`.

## 6. Balance calculation

```
balance(product, location) =
  SUM(quantity_delta)
  FROM stock_movements
  WHERE product_id = ? AND location_id = ?
```

Rules:

- The cached balance is updated in the same local transaction as the movement insert.
- A background integrity check can recompute all balances and compare; mismatches are repaired and logged.
- Negative balances are allowed only when the business policy permits them. The UI warns; the server records the resulting negative state rather than rejecting a movement that was valid offline.
- Stock value = `SUM(balance × cost_price_minor)` per product, using the product's current cost or a movement-weighted cost (decide in reporting phase).

### Worked example

| Movement | Type | Delta | Balance |
|---|---|---:|---:|
| Opening | `opening` | +10,000 (10 units) | 10 |
| Receipt | `receipt` | +2,000 (2 units) | 12 |
| Issue | `issue` | −3,000 (3 units) | 9 |
| Count correction | `adjustment_out` | −1,000 (1 unit) | 8 |

## 7. Sync metadata rules

- `version` is assigned by the server. A client-created record starts with `version = 0` locally and becomes `1` after the server applies the insert.
- Edits send `base_version`. If it does not match the server's current version, the server reports a conflict.
- Deletes set `deleted_at` and bump `version`; they are not physical deletes until retention cleanup.
- `updated_at` is the editing device's timestamp and is used for conflict policy. The server also stores `server_received_at` and `change_log.changed_at` for ordering and audit.
- Devices with clocks more than 5 minutes ahead/behind the server are flagged; their `updated_at` is still stored but conflicts are surfaced rather than silently resolved.

## 8. Data retention

| Data | Retention |
|---|---|
| Stock movements | Indefinite by default; export/archive tooling later |
| Master-data tombstones | At least 90 days after delete |
| `change_log` | 90 days or 1,000,000 rows per business, whichever is greater |
| `sync_op_log` | 90 days |
| `audit_log` | 1 year minimum; configurable |
| Local conflicts | Until resolved; resolved kept 90 days |
| Import batches | 1 year or until user clears history |

If a device's cursor is older than the retained `change_log`, the server responds with `snapshot_required` and the device bootstraps.

## 9. Migration strategy

- **Client:** Drift `schemaVersion` with stepwise, tested migrations. A migration must never drop user data silently. Before a major migration, prompt an automatic backup export.
- **Server:** Alembic migrations, forward-only, reviewed and backed up before deploy.
- **Backup schema:** versioned independently from the database schema (`schema_version` in the JSON file). The importer supports the current and previous backup versions.
- **Sync payloads:** include a `schema_version`; unsupported clients stop syncing and prompt an update instead of guessing.

## 10. Open data-model questions

- Multi-location UI in v1 or only the default location?
- Should product cost use moving average, latest cost, or simple current cost for valuation?
- Are fractional quantities needed for all products, or only some units?
- Do we need serial/batch/expiry tracking in the near future? (It changes the ledger shape.)
