# 03 — Data Model

> Status: Draft v0.1 · 2026-12-02
> Related: [02 — Architecture](02-architecture.md), [04 — Offline Sync](04-offline-sync.md), [05 — Import & Export](05-import-export.md)

## 1. Modeling principles

1. **Client-generated IDs.** Every synced record gets a UUIDv7 on the device before it is saved. IDs are globally unique, time-sortable, and survive offline creation.
2. **The stock ledger is append-only.** `stock_movements` rows are inserted, never updated or deleted. Corrections are new movements. Server acknowledgment metadata lives in a separate local table, not in the movement row.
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
| `created_at` | timestamp | **Server-assigned** creation time |
| `updated_at` | timestamp | **Server-assigned** time of the last accepted edit; used with server order for the edit rule |
| `deleted_at` | timestamp, null | Soft-delete tombstone, server-assigned |
| `version` | integer | Server-maintained revision; starts at 1; increments on every accepted change |
| `origin_device_id` | UUID | Device that created the record, verified against the authenticated device |
| `created_by` | UUID | Server-derived from the authenticated session |
| `updated_by` | UUID, null | Server-derived from the authenticated session |

Client-provided timestamps are advisory only. Business time is stored separately (`occurred_at` on movements). No client clock decides an edit winner, audit actor, or sync order.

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
| `version` | integer | Server-maintained; increments on accepted settings edits |
| `created_at` / `updated_at` | timestamp | Server-assigned |
| `updated_by` | UUID, null | Server-derived |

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

Each person has their own account. Shared logins are prohibited. The owner invites users and assigns roles through memberships.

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
| `remote_wipe_requested_at` | timestamp, null | Owner/admin request; execution is mandatory on next contact |
| `remote_wipe_confirmed_at` | timestamp, null | Server time when the device confirms local wipe |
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
| `sku` | text | Required; unique per business among non-deleted rows after sync conflict resolution |
| `requested_sku` | text, null | Original offline SKU when a duplicate was resolved |
| `barcode` | text, null | Unique per business when present after sync conflict resolution |
| `requested_barcode` | text, null | Original offline barcode when a duplicate was resolved |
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
| `reason_code` | text, null | Required for adjustments and manual issues; see reason codes |
| `note` | text, null | Free text; required when `reason_code = other` |
| `occurred_at` | timestamp | Business time supplied by the client; never authoritative for audit or sync |
| `content_hash` | text | SHA-256 over the immutable domain fields; excludes server metadata and flags |

The **server** ledger row also stores `recorded_by`, `device_id`, `recorded_at`, and `server_seq`. On the phone those values live in the local `movement_sync_status` table. The local movement row never receives them, so the ledger trigger does not need an exception and a sync acknowledgment cannot change the fact.

`content_hash` is computed over `id`, `product_id`, `location_id`, `type`, `quantity_delta`, `unit_cost_minor`, `currency_code`, `reference_type`, `reference_id`, `transfer_id`, `reason_code`, `note`, and `occurred_at`, in canonical field order with canonical UTC timestamp formatting. Server metadata, flags, rejection state, and sync status are excluded. A duplicate is identical only when the hash matches.

**Movement types and sign convention**

| Type | Sign | Reason required | Meaning |
|---|---|---|---|
| `opening` | + | No | Opening balance at setup/import; one per product/location |
| `receipt` | + | No | Stock received |
| `issue` | − | Yes | Stock issued/consumed; cannot bypass the reason rule |
| `adjustment_in` | + | Yes | Positive correction |
| `adjustment_out` | − | Yes | Negative correction |
| `sale` | − | Yes (`sale` or reference) | Sold (later) |
| `return_in` | + | No | Customer return (later) |
| `return_out` | − | Yes | Return to supplier (later) |
| `transfer_out` | − | No; `transfer_id` required | Leaves a location |
| `transfer_in` | + | No; `transfer_id` required | Arrives at a location |

Enforce the sign for typed movements in the service layer. `adjustment_in`/`adjustment_out` exist so the UI can express intent; the stored value is still signed.

**Reason code categories**

| Category | Codes |
|---|---|
| Adjustment | `count_correction`, `damaged`, `expired`, `theft_loss`, `data_entry_error`, `supplier_correction`, `other` |
| Issue | `sale`, `internal_use`, `supplier_return`, `damaged`, `expired`, `theft_loss`, `other` |

The server rejects an adjustment or manual issue without a valid code for its type. `other` requires a non-empty note.

**Reason code meanings**

| Code | Meaning |
|---|---|
| `count_correction` | Result of a physical stock count |
| `damaged` | Breakage, spoilage, or unusable stock |
| `expired` | Past expiry or shelf-life removal |
| `theft_loss` | Theft, shrinkage, or unexplained loss |
| `data_entry_error` | Correcting a prior entry mistake |
| `supplier_correction` | Supplier quantity or documentation correction |
| `sale` | Customer sale (issue) |
| `internal_use` | Internal consumption (issue) |
| `supplier_return` | Returned to supplier (issue) |
| `other` | Requires a non-empty note |

The server rejects an adjustment or manual issue without a valid `reason_code`. This is a validity rule, not a business-rule rejection: an unexplained adjustment or issue is not a valid movement.

**Adjustment approval**

Business settings define `adjustment_approval_threshold_qty` (scaled quantity) and `adjustment_approval_threshold_value_minor`. Either threshold being met makes the adjustment high-risk. Defaults are 100 units and 100 in business currency, whichever is lower.

High-risk adjustments are still accepted, counted, and returned with an `approval_required` flag. They require a separate `movement_approvals` record approved by an `owner` or `admin` who is not the creator. If the business has only one active owner/admin, that person may self-approve; the approval is flagged `self_approved`. A rejected adjustment is corrected by a new compensating movement; the original is never edited or deleted.

**Immutability enforcement**

- SQLite triggers reject `UPDATE` and `DELETE` on `stock_movements`.
- Server rejects mutation endpoints for movements.
- A correction is a compensating movement linked by `reference_id` or a note.
- Server acknowledgment metadata (`recorded_by`, `device_id`, `recorded_at`, `server_seq`) is stored in `movement_sync_status`, not written into `stock_movements`.

### 4.8.1 `movement_flags` (server)

Problems with an accepted movement are recorded as flags, never by rejecting the movement.

| Column | Type | Rules |
|---|---|---|
| `id` | UUID | PK |
| `movement_id` | UUID | FK → stock_movements; required |
| `code` | text | e.g. `negative_balance`, `clock_skew`, `transfer_incomplete`, `large_quantity`, `duplicate_pattern`, `archived_product`, `late_sync`, `large_balance_change`, `approval_required`, `self_approved` |
| `severity` | text | `info`, `warning`, `critical` |
| `detail` | jsonb, null | Context such as resulting balance or skew seconds |
| `created_at` | timestamp | Server time |
| `resolved_at` | timestamp, null | Server time |
| `resolved_by` | UUID, null | Server-derived user |
| `resolution_note` | text, null | |

Unique `(movement_id, code)` prevents duplicate flags on retry. Flags are returned with push results, included in movement history, and visible in an issues view.

### 4.8.2 `movement_approvals` (server)

| Column | Type | Rules |
|---|---|---|
| `id` | UUID | PK |
| `movement_id` | UUID | FK → stock_movements; unique |
| `status` | text | `pending`, `approved`, `rejected` |
| `required_role` | text | `owner` or `admin` |
| `approved_by` | UUID, null | Server-derived; must not be the creator unless self-approved |
| `approved_at` | timestamp, null | Server time |
| `note` | text, null | Required when rejected |
| `self_approved` | boolean | True only when the business has one active approver |

Only high-risk adjustments get a row. The movement remains counted while approval is pending so the ledger reflects reality. A rejected adjustment is reversed by a new movement with a reason code and a link to the approval.

### 4.9 `stock_balances` (derived cache)

| Column | Type | Rules |
|---|---|---|
| `product_id` | UUID | Composite PK |
| `location_id` | UUID | Composite PK |
| `quantity` | integer | Scaled quantity |
| `updated_at` | timestamp | |

`quantity = SUM(stock_movements.quantity_delta)` for the product/location pair, restricted to movements whose local `movement_sync_status.state` is `pending`, `accepted`, or `flagged`. `rejected` and `integrity_error` movements remain in the audit trail but are excluded. Rebuilt on demand and repaired by a consistency check. This table is local-only and may also be cached server-side for reporting; it is never the source of truth and is never pushed as an operation.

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
| `changed_by` | UUID, null | Server-derived from the authenticated session |
| `device_id` | UUID, null | Server-verified registered device |
| `changed_at` | timestamp | Server time |

Index on `(business_id, seq)`.

### 4.10.1 `conflict_log` (server)

| Column | Type | Rules |
|---|---|---|
| `id` | UUID | PK |
| `business_id` | UUID | Tenant scope |
| `entity` | text | Entity name |
| `entity_id` | UUID | Record ID |
| `kind` | text | `stale_edit`, `delete_edit`, `code_conflict` |
| `base_version` | integer, null | Client version at edit time |
| `server_version` | integer | Version before applying |
| `winning_version` | integer | Version after applying |
| `previous` | jsonb, null | Losing value retained |
| `winning` | jsonb, null | Applied value |
| `server_seq` | bigint | Ordering |
| `detected_at` | timestamp | Server time |
| `acknowledged_at` | timestamp, null | Client review acknowledgment |

Every stale-base-version edit creates a `stale_edit` row. Duplicate business codes create a `code_conflict` row instead of rejecting the product, location, or its movements. The client receives `conflict_id` and `stale_edit: true` where applicable and must show the conflict in the review screen. Nothing is silently overwritten.

### 4.11 `sync_op_log` (server)

| Column | Type | Rules |
|---|---|---|
| `business_id` | UUID | Composite PK; tenant scope |
| `op_id` | UUID | Composite PK; idempotency key scoped per business |
| `device_id` | UUID | Device that submitted the operation |
| `payload_hash` | text | Hash of the submitted operation |
| `result` | jsonb | Stored response for duplicate requests |
| `applied_at` | timestamp | |

Primary key `(business_id, op_id)`. The same `op_id` reused in a different business is a different operation. Within one business, a duplicate must come from the same device and payload hash; otherwise it is an `integrity_error`, not a replay.

Retention: long enough to cover realistic retry windows (e.g. 90 days). Duplicate push returns the stored result.

### 4.12 `audit_log` (server)

| Column | Type | Rules |
|---|---|---|
| `id` | UUID | PK |
| `business_id` | UUID | |
| `user_id` | UUID, null | |
| `device_id` | UUID, null | |
| `action` | text | e.g. `product.update`, `role.change`, `device.revoke`, `movement.reject`, `movement.approve`, `import.complete`, `export.complete`, `restore.complete`, `auth.login_failed` |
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
| `payload_hash` | text | Canonical hash sent to the server |
| `created_at` | timestamp | Ordering within device (local monotonic order; not authoritative) |
| `attempts` | integer | Default 0 |
| `next_attempt_at` | timestamp, null | Backoff scheduler |
| `state` | text | `pending`, `in_flight`, `failed`, `dead_letter` |
| `last_error` | text, null | Last failure detail |

**`sync_outbox_quarantine`** — a copy of outbox operations set aside during a backup restore. It has the same columns as `sync_outbox` plus `quarantined_at` and `restore_batch_id`. Rows here are never sent automatically; the user must review and deliberately re-queue or discard them.

**`movement_sync_status`** — local, mutable metadata for an immutable movement:

| Column | Type | Description |
|---|---|---|
| `movement_id` | UUID | PK; FK → stock_movements |
| `state` | text | `pending`, `accepted`, `flagged`, `rejected`, `integrity_error` |
| `recorded_by` | UUID, null | Server-derived actor |
| `device_id` | UUID, null | Server-verified device |
| `recorded_at` | timestamp, null | Server time |
| `server_seq` | bigint, null | Server sequence |
| `reject_code` | text, null | Machine-readable rejection reason |
| `reject_message` | text, null | User-facing explanation |
| `updated_at` | timestamp | Local status-change time |

This table is the only place where acknowledgment metadata is written. The movement row is never updated. A rejected or integrity-error movement is excluded from balances and stock value but retained for audit and export.

**`sync_state`** — key/value: `device_id`, `user_id`, `business_id`, `last_pull_cursor`, `last_push_at`, `last_pull_at`, `last_successful_auth_at`, `offline_lease` (signed server lease), `last_server_time`, `last_monotonic_elapsed`, `boot_id`, `clock_tamper_detected`.

**`conflicts`** — `id`, `kind` (`stale_edit`, `delete_edit`, `code_conflict`), `entity`, `entity_id`, `base_version`, `server_version`, `winning_version`, `local_payload`, `server_payload`, `server_seq`, `detected_at`, `resolution` (`pending`, `keep_local`, `keep_server`, `merged`), `resolved_at`.

**`local_audit_log`** — `id`, `action`, `entity`, `entity_id`, `metadata`, `created_at`, `sync_state` (`pending`, `synced`). Import, export, restore, approval, and conflict-acknowledgment events are recorded here and synced as audit events, never as stock movements.

**`import_batches`** — `id`, `file_name`, `file_hash`, `format`, `mode`, `status`, `row_count`, `created_count`, `updated_count`, `skipped_count`, `error_count`, `created_at`, `completed_at`, `idempotency_key`.

## 5. Constraints and indexes

### Uniqueness

- `products (business_id, sku)` unique where `deleted_at IS NULL`. If this constraint would be violated by an offline-created duplicate, the server accepts the later product with `code_conflict`, stores its original in `requested_sku`, and assigns `sku = requested_sku + '--' + short(id)`. Stock and movements are never rejected for this collision.
- `products (business_id, barcode)` unique where `barcode IS NOT NULL AND deleted_at IS NULL`. A conflicting barcode is moved to `requested_barcode`, set to null on the later product, flagged `code_conflict`, and resolved by an owner/admin rename.
- `locations (business_id, code)` unique where `deleted_at IS NULL`; offline code collisions use the same accept-and-flag pattern.
- `memberships (business_id, user_id)` unique.
- `sync_op_log (business_id, op_id)` primary key.

### Checks

- `quantity_delta <> 0` on movements.
- `cost_price_minor >= 0`, `sale_price_minor >= 0`, `reorder_level >= 0`.
- `role IN ('owner','admin','staff','viewer')`.
- `adjustment_in`, `adjustment_out`, `issue`, `sale`, and `return_out` require a valid `reason_code` for their type; `other` requires a non-empty note.
- `content_hash` is present and matches the canonical immutable movement fields.
- `movement_sync_status.state IN ('pending','accepted','flagged','rejected','integrity_error')`.
- High-risk adjustments have a `movement_approvals` row; `approved_by` is not the creator unless `self_approved` is true.
- Transfer pairs are validated when both halves are present: same product, quantity sum zero, same `transfer_id`, one `transfer_out` and one `transfer_in`. A lone half is accepted and flagged, never rejected.

### Query indexes

- Products: `(sku)`, `(barcode)`, `(category_id)`, `(is_active, deleted_at)`, name search index.
- Movements: `(product_id, occurred_at DESC)`, `(location_id, occurred_at DESC)`, `(transfer_id)`.
- Movement sync status: `(state)`, `(recorded_at)`.
- Movement flags: `(movement_id)`, `(code, resolved_at)`.
- Approvals: `(status, movement_id)`.
- Conflict log: `(business_id, server_seq)`, `(entity_id, detected_at)`.
- Balances: PK `(product_id, location_id)`.
- Outbox: `(state, next_attempt_at, created_at)`.
- Change log: `(business_id, seq)`. The server change-feed query always filters by `business_id`.

## 6. Balance calculation

```
balance_scaled(product, location) =
  SUM(m.quantity_delta)
  FROM stock_movements m
  JOIN movement_sync_status s ON s.movement_id = m.id
  WHERE m.product_id = ?
    AND m.location_id = ?
    AND s.state IN ('pending', 'accepted', 'flagged')
```

```
stock_value_minor(product) =
  SUM(balance_scaled * cost_price_minor) / QTY_SCALE
```

The division by `QTY_SCALE` is mandatory: balances are stored ×1000, while cost is per whole unit. Round half-up once per product after summing the exact numerator.

Rules:

- The cached balance is updated in the same local transaction as the movement insert or its sync-status change.
- A background integrity check can recompute all balances and compare; mismatches are repaired and logged.
- A negative resulting balance is **always accepted** by the server and recorded with a `negative_balance` flag. The client may warn or block by default, but the server never rejects a real movement for making stock negative.
- Stock value uses the product's current cost in v1. A movement-weighted method can replace it later without changing the scale rule.

### Worked example

| Movement | Type | Delta | Balance |
|---|---|---:|---:|
| Opening | `opening` | +10,000 (10 units) | 10 |
| Receipt | `receipt` | +2,000 (2 units) | 12 |
| Issue | `issue` | −3,000 (3 units) | 9 |
| Count correction | `adjustment_out` | −1,000 (1 unit) | 8 |

## 7. Sync metadata rules

- `version` is assigned by the server. A client-created record starts with `version = 0` locally and becomes `1` after the server applies the insert.
- Master-data edits are applied in **server acceptance order**. The newest accepted edit increments `version` and wins.
- Edits send `base_version`. If it does not match the server's current version, the server records a conflict and retains the previous value in the conflict log, but a later valid edit still wins because the server's acceptance order is the rule.
- Deletes set `deleted_at` and bump `version`; they are not physical deletes until retention cleanup. An edit that arrives after the tombstone is rejected as a conflict and retained for review; only an explicit restore creates a live record again.
- `updated_at`, `updated_by`, and `changed_at` are server-assigned. Client clocks never decide a winner. `occurred_at` is business time only, and clocks more than 5 minutes off are flagged.
- A stale edit (`base_version` older than the server's current `version`) is applied in server order, creates a `stale_edit` row in `conflict_log`, returns `stale_edit: true` and `conflict_id`, and appears in the review screen. It is never silent.
- Stock movements have no version and never compete. All real movements are kept. A movement rejected by the server is retained locally in `movement_sync_status` as rejected and excluded from balances.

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

Binding rules for movement acceptance, server-recorded identity/time, adjustment reasons, and the edit/sync order live in [00 — Firm Rules](00-firm-rules.md).
