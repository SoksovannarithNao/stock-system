# 05 — Import & Export

> Status: Draft v0.1 · 2026-12-02
> Related: [03 — Data Model](03-data-model.md), [07 — Security & Standards](07-security-and-standards.md)

## 1. Purpose

Users must be able to own and move their data without the backend:

- **JSON backup** for full-fidelity device recovery and migration.
- **CSV import** for onboarding a catalog and opening stock from a spreadsheet.
- **CSV export** for analysis, sharing with an accountant, or moving to another system.

All import/export runs on the device and works offline. It does not require the server to be reachable.

## 2. Formats

| Format | Direction | Use case | Fidelity |
|---|---|---|---|
| JSON backup (`.json`) | Export / import | Full local backup, device migration, disaster recovery | Complete domain data |
| Products CSV (`.csv`) | Export / import | Bulk catalog setup and editing | Products + categories + opening stock |
| Balances CSV (`.csv`) | Export | Stock-level review | Current balances |
| Movements CSV (`.csv`) | Export | Audit and analysis | Movement history |
| Excel (`.xlsx`) | Import / export | Spreadsheet-friendly workflows | Phase 2 (later) |

CSV is UTF-8. Export uses comma separators, quoted fields when needed, and ISO-8601 timestamps. Import tolerates UTF-8 with or without BOM and both `\n` and `\r\n` line endings.

## 3. JSON backup

### 3.1 File shape

```json
{
  "format": "stock-system-backup",
  "schema_version": 1,
  "exported_at": "2026-12-02T10:30:00.000Z",
  "app_version": "0.1.0",
  "app_build": 1,
  "device_id": "0193f0c2-7d10-7c3a-9e4e-2b1d4a9f0001",
  "business": {
    "id": "0193f000-0000-7000-8000-000000000001",
    "name": "Corner Shop",
    "currency_code": "USD",
    "timezone": "Asia/Phnom_Penh",
    "settings": {}
  },
  "tables": {
    "locations": [],
    "categories": [],
    "products": [],
    "stock_movements": []
  },
  "checksum": "sha256:9f2c..."
}
```

### 3.2 Rules

- `format` and `schema_version` are required and checked before parsing data.
- `checksum` is SHA-256 over the canonical JSON of `tables` (keys sorted, no insignificant whitespace). The importer must verify it before writing.
- `stock_balances` is **not** included; balances are rebuilt from movements after import.
- Credentials, tokens, device secrets, sync outbox, and server logs are **never** included.
- Attachments/images are excluded in v1; a later version may add a bundled archive with an explicit manifest.
- Decimal quantities and prices are exported as integers in their stored scale, so no precision is lost. Human-readable CSV exports convert to decimal strings.
- The file is pretty-printed for inspectability; size is not a primary concern for the scale target.

### 3.3 Restore modes

| Mode | Behavior | When to use |
|---|---|---|
| **Replace local** (default) | Verify, confirm, back up the current DB, clear domain tables, import all rows, rebuild balances | New device, reinstall, local recovery |
| **Merge by ID** | Insert missing records; skip identical; conflict on differing records | Advanced recovery; later phase |

Restore always requires an explicit confirmation that names the file and record counts. The app creates a safety backup of the current state first.

### 3.4 Orders and dependencies

Import in this order, all inside one transaction for supported file sizes:

1. Business settings
2. Locations
3. Categories (parents before children)
4. Products
5. Stock movements (must reference existing products/locations)

If a referenced record is missing, the import fails with row-level errors before committing.

### 3.5 Server relationship

A backup is a **local** recovery tool, not a server disaster-recovery mechanism. The server keeps its own PostgreSQL backups.

- Restoring on a device that is signed into an account with server data: restore locally, then sync. Server bootstrap is the authoritative shared copy.
- Restoring to an empty account/server: the restored records are local. A later "upload restored data" mode can queue them for sync; this is not part of the first MVP and must be designed carefully to avoid conflicts.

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

### 4.5 Opening stock idempotency

Opening movements created by import use deterministic IDs derived from:

```
UUIDv5(namespace = business_id, key = "import-opening:" + file_hash + ":" + row_number + ":" + sku)
```

Re-importing the same file therefore produces the same movement IDs, which the sync layer and local database treat as duplicates. A different file with the same opening quantities still creates new movements; that is intentional because it is a different import.

## 5. Export formats

### 5.1 Products CSV

Columns: `sku, name, barcode, category, unit, cost_price, sale_price, reorder_level, description, is_active, created_at, updated_at`.

Prices are decimal strings; quantities decimal. Archived products are included with `is_active=false` and an `archived` flag if needed.

### 5.2 Balances CSV

Columns: `sku, product_name, location_code, quantity, unit, cost_price, stock_value, reorder_level, below_reorder, updated_at`.

`below_reorder` is `true`/`false`. Stock value uses the product's current cost price in v1; document the valuation method chosen.

### 5.3 Movements CSV

Columns: `movement_id, occurred_at, type, sku, product_name, location_code, quantity_delta, unit, unit_cost, reference_type, reference_id, note, created_by, device_id, created_at`.

Export can be filtered by date range, location, and product. Large exports stream to a file rather than building one string in memory.

### 5.4 CSV safety on export

Spreadsheet applications execute cells beginning with `=`, `+`, `-`, `@`, tab, or carriage return. Export prefixes such a cell with a single quote (`'`) or wraps/escapes it according to the chosen strategy, so opening the file cannot trigger formula execution. Normal negative quantities must remain numeric; the escaping rule applies to text fields only.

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
8. **Execute** with progress (rows processed / total) and a cancel action between chunks.
9. **Result**: summary, error CSV, and a link to view imported/updated records.
10. **Sync**: imported records enqueue outbox operations so they reach the server.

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

## 8. Error handling

- Errors are collected per row; the dry run never commits.
- The import aborts before writing if any structural error exists.
- In commit phase, the import is all-or-nothing for up to 10,000 rows. Larger imports are processed in chunks with an import batch record; if a chunk fails, the batch is marked failed and the user can retry from the last committed chunk (later phase).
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
| Sensitive data in backups | Exclude tokens/credentials; warn that backups contain business data |
| Accidental data loss on restore | Safety backup, explicit confirmation, dry-run summary |
| Duplicate opening stock | Deterministic movement IDs and file fingerprint |
| Interrupted import | Transaction boundaries; batch status; no partial product/movement mismatch |

Backups are unencrypted in v1. The UI must state this clearly. Password-encrypted backups (`.ssbackup`, AES-256-GCM with Argon2id key derivation) are planned for the next phase.

## 10. Round-trip guarantees

- Export → import into a clean local database → export again produces the same domain data (ignoring export timestamp, device ID, and ordering).
- Quantities and prices survive the trip without precision loss.
- Movement IDs and timestamps are preserved.
- Balances recalculated after import match the pre-export balances exactly.

These guarantees are covered by automated tests, including files with Unicode names, quoted commas, newlines inside notes, and negative quantities.

## 11. Open questions

- Is Excel required for launch, or is CSV enough?
- Should category and location auto-creation be allowed during import?
- What is the maximum realistic catalog size for a single import?
- Do users need scheduled/automatic backups to a cloud folder?
