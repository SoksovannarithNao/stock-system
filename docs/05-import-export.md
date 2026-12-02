# 05 — Import & Export

> Status: Draft v0.1 · 2026-12-02
> Related: [03 — Data Model](03-data-model.md), [07 — Security & Standards](07-security-and-standards.md)

## 1. Purpose

Users must be able to own and move their data without the backend:

- **Encrypted JSON backup** for full-fidelity device recovery and migration.
- **CSV import** for onboarding a catalog and opening stock from a spreadsheet.
- **CSV export** for analysis, sharing with an accountant, or moving to another system.

All import/export runs on the device and works offline. It does not require the server to be reachable.

## 2. Formats

| Format | Direction | Use case | Fidelity |
|---|---|---|---|
| Encrypted JSON backup (`.json`) | Export / import | Full local backup, device migration, disaster recovery | Complete domain data; authenticated and encrypted |
| Products CSV (`.csv`) | Export / import | Bulk catalog setup and editing | Products + categories + opening stock; not a backup |
| Balances CSV (`.csv`) | Export | Stock-level review | Current balances; not a backup |
| Movements CSV (`.csv`) | Export | Audit and analysis | Movement history; not a backup |
| Excel (`.xlsx`) | Import / export | Spreadsheet-friendly workflows | Phase 2 (later) |

CSV is UTF-8. Export uses comma separators, quoted fields when needed, and ISO-8601 timestamps. Import tolerates UTF-8 with or without BOM and both `\n` and `\r\n` line endings.

## 3. JSON backup

### 3.1 File shape

```json
{
  "format": "stock-system-backup",
  "schema_version": 2,
  "cipher": "xchacha20-poly1305",
  "kdf": {
    "name": "argon2id",
    "salt": "base64:...",
    "memory_kib": 65536,
    "iterations": 3,
    "parallelism": 1
  },
  "nonce": "base64:...",
  "ciphertext": "base64:...",
  "manifest": {
    "exported_at": "2026-12-02T10:30:00.000Z",
    "app_version": "0.2.0",
    "business_id": "0193f000-0000-7000-8000-000000000001",
    "counts": {
      "products": 0,
      "movements": 0
    },
    "content_hash": "sha256:9f2c..."
  }
}
```

### 3.2 Rules

- `format` and `schema_version` are required and checked before parsing data.
- The backup payload is encrypted and authenticated with a user-supplied passphrase using Argon2id key derivation and an AEAD cipher (XChaCha20-Poly1305). A plain SHA-256 checksum is **not** accepted as authenticity; it cannot prevent a rewritten backup.
- The canonical `manifest` is passed as AEAD associated data. After decryption, `counts` and `content_hash` are verified against the plaintext payload. Changing the ciphertext, nonce, or manifest makes authentication fail before any write.
- The passphrase is never stored in the backup, the app, or the server. Losing it makes the backup unrecoverable. The UI requires a passphrase of at least 12 characters, a confirmation entry, and an explicit warning that there is no recovery without it.
- The backup is written to a temporary file, read back, decrypted, and validated before it replaces the previous good backup.
- `stock_balances` is **not** included; balances are rebuilt from movements after import.
- Credentials, tokens, device secrets, sync outbox, and server logs are **never** included.
- Server-authoritative fields (`recorded_by`, `device_id`, `recorded_at`, `updated_at`) are preserved as historical values for local recovery, but the server never treats a restored value as authority. Restored movements are not pushed as new history.
- Attachments/images are excluded in v1; a later version may add a bundled archive with an explicit manifest.
- Decimal quantities and prices are exported as integers in their stored scale, so no precision is lost. Human-readable CSV exports convert to decimal strings.
- CSV exports are not full backups and are not accepted as a restore source. They may contain plaintext business data and therefore carry the normal sharing warning.

### 3.3 Restore modes

| Mode | Behavior | When to use |
|---|---|---|
| **Replace local** (default) | Authenticate, decrypt, validate into a staging database, create a safety backup, replace domain tables in one transaction, quarantine the current outbox, and force a snapshot on next sync | New device, reinstall, local recovery |
| **Merge by ID** | Insert missing records; skip identical; conflict on differing records | Advanced recovery; later phase |

Restore always requires an explicit confirmation that names the file and record counts, plus the backup passphrase. The app creates an authenticated safety backup of the current domain data first, and copies the current outbox into quarantine. It never clears the live tables before validation succeeds.

```text
BEGIN
  COPY current sync_outbox TO sync_outbox_quarantine
  DELETE FROM domain tables only
  INSERT validated locations, categories, products, movements, historical sync metadata
  REBUILD stock_balances from non-rejected movements
  PRESERVE sync_state identity fields; SET last_pull_cursor = snapshot_required
  APPEND local_audit_log('restore.complete', file_hash, counts)
COMMIT
```

If validation, insertion, or balance rebuild fails, the transaction rolls back and the live database is unchanged. A restore into a clean install has no outbox to quarantine. The restored backup's own outbox and cursor are never trusted. Quarantined operations are **not** auto-pushed, because their payloads may reference records the restore replaced; the user can inspect them after bootstrap and deliberately re-queue or discard them. Because `last_pull_cursor` is `snapshot_required`, the next online session bootstraps before pushing anything. A restore can therefore never rewrite server history with an old local cursor or a stale queued operation.

### 3.4 Orders and dependencies

Import in this order, all inside one transaction:

1. Business settings
2. Locations
3. Categories (parents before children)
4. Products
5. Stock movements (must reference existing products/locations)
6. `movement_sync_status` historical metadata (not authoritative)
7. Rebuild balances

If a referenced record is missing, the import fails with row-level errors before committing. There is no partial live-table swap.

### 3.5 Server relationship

A backup is a **local** recovery tool, not a server disaster-recovery mechanism. The server keeps its own PostgreSQL backups.

- Restoring on a device signed into an account with server data: restore locally for recovery/inspection, then set the cursor to `snapshot_required` and bootstrap. The server's snapshot is authoritative; the restore never rewrites server history.
- Restored movements and master records are **not** pushed to the server as new history in v1. A separate "import restored data into an empty business" migration flow is post-v1 and must be designed as a new business import, not a replay of old audit records.
- If the restored backup is newer than the local database but older than the server, the server wins after bootstrap. Conflicts are logged; nothing is silently overwritten.

## 4. Products CSV

### 4.1 Template columns

| Column | Required | Type | Notes |
|---|---|---|---|
| `sku` | Yes | text | Unique; matched on upsert |
| `name` | Yes | text | |
| `barcode` | No | text | Must be unique when present |
| `category` | No | text | Matched by name; optionally auto-created |
| `unit` | No | text | Default `pcs` |
| `cost_price` | No | decimal | e.g. `12.50`; max 2 decimal places for 2-decimal currencies |
| `sale_price` | No | decimal | e.g. `19.99` |
| `reorder_level` | No | decimal | Scaled to quantity units |
| `description` | No | text | |
| `is_active` | No | boolean | `true` / `false`; default true |
| `location_code` | No | text | Defaults to the business's default location |
| `opening_qty` | No | decimal | Creates an `opening` movement if non-zero |
| `opening_unit_cost` | No | decimal | Optional cost for the opening movement |

### 4.2 Example

```csv
sku,name,barcode,category,unit,cost_price,sale_price,reorder_level,description,is_active,location_code,opening_qty,opening_unit_cost
PEN-BLUE-01,Blue ballpoint pen,8850000000012,Pens,pcs,0.45,1.00,20,0.7mm blue ink,true,MAIN,150,0.45
PAPER-A4,A4 paper ream,8850000000029,Paper,pcs,3.20,4.50,10,500 sheets,true,MAIN,40,3.20
```

### 4.3 Import modes

| Mode | Behavior |
|---|---|
| **Create only** | Skip rows whose SKU already exists; report them |
| **Upsert by SKU** | Create missing products; update existing ones from the row |
| **Update prices/levels only** | Narrow bulk update; later phase |

`opening_qty` only applies when a product is newly created in the current import batch. Re-importing the same file must not create duplicate opening movements.

### 4.4 Duplicate handling

- Duplicate SKUs within the file: error the later rows; do not silently overwrite.
- Duplicate barcodes within the file: error the later rows.
- Existing SKU in create-only mode: skipped with a reason.
- Existing SKU in upsert mode: update fields present in the row. Empty optional cells mean "leave unchanged" rather than "clear", unless a later explicit "replace values" flag is added.
- Re-importing a file with the same fingerprint: warn that this batch was already imported; require an override to proceed.
- The fingerprint is SHA-256 over the **normalized parsed rows** (headers, values, business_id, mode), not raw file bytes. Re-saving the same data with different quoting, line endings, or column order produces the same fingerprint; a genuinely different file does not.

### 4.5 Opening stock idempotency

Opening movements created by import use deterministic IDs derived from the **stable business key**, never from the file hash or row position:

```
UUIDv5(namespace = business_id, key = "opening:" + product_id + ":" + location_id)
```

`product_id` is resolved before the movement is created: the existing product's ID on upsert, or the new client-generated UUID when the row creates it. There is at most one `opening` movement per product/location, so re-importing, re-saving, reordering, or splitting the same catalog cannot add opening stock twice. A deliberate later re-count is an `adjustment_in`/`adjustment_out` with a reason, not another opening. The file fingerprint is used only to warn about re-importing the same batch.

## 5. Export formats

### 5.1 Products CSV

Columns: `sku, name, barcode, category, unit, cost_price, sale_price, reorder_level, description, is_active, created_at, updated_at`.

Prices are decimal strings; quantities decimal. Archived products are included with `is_active=false` and an `archived` flag if needed.

### 5.2 Balances CSV

Columns: `sku, product_name, location_code, quantity, unit, cost_price, stock_value, reorder_level, below_reorder, updated_at`.

`below_reorder` is `true`/`false`. Stock value uses the product's current cost price in v1. Quantities are scaled ×1000 and cost is per whole unit, so the value must divide by `QTY_SCALE`:

```
stock_value_minor = round_half_up(SUM(quantity * cost_price_minor) / QTY_SCALE)
```

Without the division the value is 1000× too high.

### 5.3 Movements CSV

Columns: `movement_id, occurred_at, type, sku, product_name, location_code, quantity_delta, unit, unit_cost, reason_code, reference_type, reference_id, note, recorded_by, device_id, recorded_at, flags`.

Export can be filtered by date range, location, and product. Large exports stream to a file rather than building one string in memory.

### 5.4 CSV safety on export

Spreadsheet applications execute cells beginning with `=`, `+`, `-`, `@`, tab, or carriage return. Export prefixes such a cell with a single quote (`'`) or wraps/escapes it according to the chosen strategy, so opening the file cannot trigger formula execution. Normal negative quantities must remain numeric; the escaping rule applies to text fields only.

Every export writes an `export.complete` audit entry in `local_audit_log` with the format, row counts, and a file hash — never the exported business data. Every restore attempt writes `restore.complete` or `restore.failed` with the file hash and counts. These local audit entries sync as audit events when the device is online.

## 6. Import UX flow

1. **Choose file** via the system file picker. Accept only `.csv` and `.json`.
2. **Detect type** from extension and header/schema, not extension alone.
3. **Parse in a background isolate** with streaming where possible.
4. **Dry run**: validate everything, write nothing.
5. **Preview**:
   - Total rows, new records, updates, skipped, errors.
   - First 20 errors with row number, column, and message.
   - Option to export the full error report as CSV.
6. **Choose mode** (create-only/upsert/replace for backup).
7. **Confirm** with an explicit summary. For replace, require typing a confirmation or a second dialog and create a safety backup first.
8. **Execute** with progress (rows processed / total); cancel is allowed before the commit point and rolls back cleanly.
9. **Result**: summary, error CSV, a link to view imported/updated records, and an `import.complete` entry in `local_audit_log`.
10. **Sync**: imported records enqueue outbox operations so they reach the server; the audit entry syncs as an audit event, never as a movement.

## 7. Validation rules

### 7.1 Structural

- Required headers present; unknown headers ignored with a warning.
- File size limit: 10 MB for CSV, 100 MB for JSON backup (configurable).
- Row limit: 50,000 rows per CSV import.
- Maximum field length: 10,000 characters (description); shorter limits for codes/names.
- Encoding: UTF-8 (BOM allowed); reject binary or invalid sequences with a clear error.
- JSON: depth limit, array size limit, no duplicate object keys in the top-level schema.

### 7.2 Field-level

- SKU, name, location code: non-empty after trimming.
- SKU length 1–100; name 1–200; barcode 1–100.
- Prices: valid non-negative decimal, at most the currency's decimal places; reject `NaN`, `Infinity`, exponents outside range, and values above a sane maximum.
- Quantities: valid decimal, scaled to `QTY_SCALE`; reject more precision than the app supports.
- `is_active`: accepted values `true/false/1/0/yes/no` (normalized) or a clear error.
- Dates: ISO-8601; accept a date-only value for movement date and interpret it in the business timezone.
- Category: matched case-insensitively; auto-create only when the user enables it.
- Location: must exist unless auto-create is enabled; default location otherwise.

### 7.3 Cross-field and referential

- Product SKU unique within the file.
- Barcode unique within the file and against existing products.
- Opening quantity requires a valid product and location.
- Transfer movements in an imported file must be valid pairs (not supported in MVP CSV; transfers are app-only).
- Movement references must exist after earlier rows are applied.
- Imported adjustments (not in MVP CSV) require a valid `reason_code`; the importer applies the same rule as the app.

## 8. Error handling

- Errors are collected per row; the dry run never commits.
- The import aborts before writing if any structural error exists.
- In the commit phase, the import is all-or-nothing for the full supported limit of 50,000 rows: validate and write in one transaction, and roll back every row if any row fails. Chunked or resumable imports above 50,000 rows are not part of v1; they must never silently partially commit.
- Error CSV columns: `row_number, column, value, error_code, message`.
- User-facing messages are actionable, e.g. "Barcode 885... is already used by SKU PEN-RED-02", not "constraint violation".

## 9. Security and robustness

| Risk | Control |
|---|---|
| Formula injection in exported CSV | Prefix dangerous text cells; never execute formulas |
| Malicious import file | Strict parser, size/row/field limits, no code or macro execution, no zip support in MVP |
| Path traversal via file name | Use app-owned directories and sanitized names; never trust a path from file content |
| Huge file exhausts memory | Stream rows; enforce limits; run in isolate |
| Malformed numbers | Integer parsing with bounds; reject NaN/infinity |
| SQL injection | Parameterized queries through Drift/SQLAlchemy |
| Sensitive data in backups | Encrypted and authenticated; exclude tokens/credentials; warn that backups contain business data |
| Accidental data loss on restore | Safety backup, explicit confirmation, dry-run summary |
| Duplicate opening stock | One stable opening ID per product/location; normalized file fingerprint |
| Interrupted import | Single-transaction rollback; no partial product/movement mismatch |
| Tampered or rewritten backup | AEAD authentication fails; a plain checksum is never treated as authenticity |
| Restore rewrites history | Validate in staging, then replace live domain tables only inside one rollback-safe transaction; server bootstrap remains authoritative |
| Pending outbox across restore | Quarantined, never auto-pushed into a replaced dataset; cursor set to `snapshot_required` |
| Import/export/restore not audited | Append a local audit entry and sync it as an audit event (never as a stock movement) |

Backups are encrypted and authenticated in v1 (XChaCha20-Poly1305 with Argon2id key derivation, JSON envelope). The passphrase is never stored in the backup, the app, or the server, so the UI must state that losing it makes the backup unrecoverable and that a plain checksum detects corruption only, not tampering.

## 10. Round-trip guarantees

- Export → decrypt/import into a clean local database → export again produces the same domain data (ignoring export timestamp, nonce, device ID, and ordering).
- Quantities and prices survive the trip without precision loss.
- Movement IDs and timestamps are preserved.
- Balances recalculated after import match the pre-export balances exactly.

These guarantees are covered by automated tests, including files with Unicode names, quoted commas, newlines inside notes, and negative quantities.

## 11. Open questions

- Is Excel required for launch, or is CSV enough?
- Should category and location auto-creation be allowed during import?
- The v1 import cap is 50,000 rows (Q14); validate the atomic transaction on low-end devices during Phase 3.
- Do users need scheduled/automatic backups to a cloud folder?
