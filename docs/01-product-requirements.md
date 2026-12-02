# 01 — Product Requirements

> Status: Draft v0.1 · 2026-12-02
> Scope: Product definition for the first usable release (v1).

## 1. Problem

Small businesses often track stock in notebooks, spreadsheets, or memory. Existing inventory apps assume constant connectivity, charge per user, or lock data inside a proprietary cloud. Shops and warehouses frequently have poor or intermittent internet, so a cloud-only app fails exactly when staff need it.

This product gives a small business a reliable mobile stock ledger that works with no connection, keeps data on the device, allows backup and import/export, and syncs across devices when the network is available.

## 2. Goals

1. Make core inventory operations fully usable offline.
2. Keep an accurate, auditable record of every stock change.
3. Sync the same business data across multiple devices without corrupting stock counts.
4. Let users own and move their data through CSV and full JSON backup/restore.
5. Keep the MVP small enough for a single developer to ship and maintain.

## 3. Non-goals (v1)

- Full accounting, invoicing, or tax reporting.
- E-commerce storefront or marketplace integration.
- Manufacturing/BOM, batch/expiry tracking, or serial-number tracking.
- Supplier/customer CRM and purchase-order workflows.
- Web admin dashboard (planned as a later phase).
- Multi-tenant SaaS billing.
- Real-time collaborative editing with live cursors.

## 4. Target users

| Persona | Context | Primary needs |
|---|---|---|
| **Owner / manager** | Runs a shop or small warehouse, often on the move | Know stock levels, review activity, control who can change data |
| **Store staff** | Receives, issues, and counts stock during the day | Fast stock in/out, search by name/SKU, works without internet |
| **Auditor / accountant** | Reviews records occasionally | Complete movement history, exportable data, no silent edits |

## 5. Primary user journeys

### J1 — Set up the catalog
Owner installs the app, signs in, creates a location, adds products (or imports a CSV), and sets reorder levels.

### J2 — Receive stock
Staff opens a product, records a receipt with quantity, optional cost, reference, and note. The balance updates immediately. The movement is queued for sync.

### J3 — Issue or adjust stock
Staff records an issue or a stock-count adjustment. If the device is offline, the movement is stored locally and synced later.

### J4 — Check stock health
Owner opens the dashboard, sees low-stock products and recent movement activity, and filters by location.

### J5 — Use a second device
A second device signs in, performs a bootstrap download, and continues working. Changes from both devices merge into the same ledger.

### J6 — Back up or migrate
Owner exports a full JSON backup, or exports products and stock levels as CSV for a spreadsheet. On a new device, the backup can be restored if the server is unavailable.

### J7 — Import a catalog
Owner downloads a CSV template, fills it in, imports it with a validation preview, and fixes row-level errors before committing.

## 6. Functional requirements

Priority: **MVP** (v1), **Next** (v1.x), **Later**.

### 6.1 Products and catalog

| ID | Requirement | Priority |
|---|---|---|
| FR-P1 | Create, edit, archive, and restore products | MVP |
| FR-P2 | Unique SKU per business; optional unique barcode | MVP |
| FR-P3 | Product fields: name, SKU, barcode, category, unit, cost price, sale price, reorder level, description, active flag | MVP |
| FR-P4 | Categories with optional parent category | MVP |
| FR-P5 | Search by name/SKU/barcode; filter by category and active state | MVP |
| FR-P6 | Product image attachment | Next |
| FR-P7 | Bulk edit and archive | Next |

### 6.2 Locations

| ID | Requirement | Priority |
|---|---|---|
| FR-L1 | One default location created during onboarding | MVP |
| FR-L2 | Data model and sync support multiple locations | MVP |
| FR-L3 | Create, rename, archive locations | Next |
| FR-L4 | Stock transfers between locations (paired movements) | Next |
| FR-L5 | Per-location access restrictions | Later |

### 6.3 Stock movements and balances

| ID | Requirement | Priority |
|---|---|---|
| FR-S1 | Record receipt, issue, and adjustment movements | MVP |
| FR-S2 | Movements are immutable; corrections create reversing or adjusting movements | MVP |
| FR-S3 | Movement fields: product, location, type, signed quantity, unit cost (optional), reference, note, occurred-at, actor, device | MVP |
| FR-S4 | Current balance per product/location is derived from movements and shown immediately | MVP |
| FR-S5 | Movement history per product with filters (type, date, location, actor) | MVP |
| FR-S6 | Low-stock indicator based on reorder level | MVP |
| FR-S7 | Opening balance entry during onboarding/import | MVP |
| FR-S8 | Negative-stock policy: warn and block by default, with an override permission | MVP |
| FR-S9 | Stock-count mode that computes adjustment deltas | Next |
| FR-S10 | Transfer workflow with in-transit state | Next |
| FR-S11 | Barcode scanning to open a product or prefill a movement | Next |

### 6.4 Dashboard and reporting

| ID | Requirement | Priority |
|---|---|---|
| FR-D1 | Dashboard: total active SKUs, total stock value, low-stock count, recent movements | MVP |
| FR-D2 | Stock value uses cost price (and optionally sale price) | MVP |
| FR-D3 | Simple movement summary by date range and location | Next |
| FR-D4 | Exportable reports (CSV/PDF) | Later |

### 6.5 Offline and sync

| ID | Requirement | Priority |
|---|---|---|
| FR-O1 | All MVP read/write flows work with no network | MVP |
| FR-O2 | Writes are committed locally before the UI confirms success | MVP |
| FR-O3 | Data survives app restart, crash, and device reboot | MVP |
| FR-O4 | Sync runs automatically on app start, connectivity recovery, after writes (debounced), and on manual refresh | MVP |
| FR-O5 | Sync status is visible: last synced, pending count, errors, conflicts | MVP |
| FR-O6 | Multiple devices signed into the same business share one ledger | MVP |
| FR-O7 | Duplicate pushes are idempotent and never double-count stock | MVP |
| FR-O8 | Conflicts in editable master data are resolved by policy and recorded for review | MVP |
| FR-O9 | Optional background sync on Android (best effort; not guaranteed by OS) | Next |
| FR-O10 | Device list with revoke/remote sign-out | Next |

### 6.6 Import and export

| ID | Requirement | Priority |
|---|---|---|
| FR-I1 | Export full JSON backup with schema version and checksum | MVP |
| FR-I2 | Restore JSON backup with validation and confirmation | MVP |
| FR-I3 | Import products and opening stock from CSV with dry-run preview and row-level errors | MVP |
| FR-I4 | Export products, balances, and movements to CSV | MVP |
| FR-I5 | Prevent duplicate rows on re-import using stable keys and import batch IDs | MVP |
| FR-I6 | Excel (.xlsx) import/export | Next |
| FR-I7 | Password-encrypted backup file | Next |

### 6.7 Authentication and access

| ID | Requirement | Priority |
|---|---|---|
| FR-A1 | Sign in, sign out, and persist session securely | MVP |
| FR-A2 | Short-lived access token with refresh flow | MVP |
| FR-A3 | Roles: owner, admin, staff, viewer; enforced server-side | MVP |
| FR-A4 | Offline grace period for an already-signed-in user | MVP |
| FR-A5 | Optional biometric/PIN app lock | Next |
| FR-A6 | Password reset and email verification | MVP |
| FR-A7 | OTP/2FA for owner accounts | Later |

### 6.8 Audit and settings

| ID | Requirement | Priority |
|---|---|---|
| FR-X1 | Every movement records actor, device, and timestamp | MVP |
| FR-X2 | Server-side audit log for master-data changes and role changes | MVP |
| FR-X3 | Settings: business name, currency, locale, low-stock defaults, sync controls | MVP |
| FR-X4 | Export/import activity history | Next |

## 7. Non-functional requirements

| Area | Requirement |
|---|---|
| **Offline** | 100% of MVP core flows work offline. No screen requires a live request to render. |
| **Latency** | Local reads/writes typically under 100 ms; product search under 200 ms for 10k products. |
| **Durability** | A confirmed write is committed to SQLite before UI confirmation. No loss on crash. |
| **Sync** | Idempotent, resumable, bounded batches (default 500 records). Partial failure never corrupts local data. |
| **Scale (v1 target)** | Up to 10k products, 100k movements, 4 devices, 10k sync operations/month. Design should not hard-cap at these numbers. |
| **Security** | TLS only; tokens in secure storage; no secrets in the app bundle; server-side authorization on every write. |
| **Privacy** | Collect minimal personal data. Exports contain business data, never credentials. |
| **Reliability** | Database migrations are forward-only and tested. Crash reporting enabled before release. |
| **Accessibility** | Minimum touch target 44 dp, semantic labels for icon actions, scalable text. |
| **Localization** | English first; all strings externalized for future translation. |
| **Platforms** | Android first. iOS builds supported by Flutter and targeted before public release. |

## 8. MVP definition

v1 is complete when a user can:

1. Sign in and create a business with a default location.
2. Add or import products.
3. Record receipts, issues, and adjustments fully offline.
4. See accurate balances, low-stock warnings, and movement history.
5. Export a full backup and re-import it on a clean install.
6. Sign in on a second device, sync, and see the same ledger.
7. Make concurrent offline changes on two devices and have them merge without double-counting stock.
8. See sync status and resolve or acknowledge any surfaced conflict.

## 9. Assumptions

- One business per installation/account in v1.
- One currency per business.
- The primary device is an Android phone; tablets are supported by responsive layout.
- Internet is intermittent rather than absent for weeks; sync should still tolerate long offline periods.
- The catalog is small-to-medium (thousands, not millions, of SKUs).
- Users are trusted staff; the role model prevents accidents, not a determined attacker with physical device access.

## 10. Success metrics

- Zero data-loss reports from offline writes in beta.
- 95% of sync operations complete within 5 seconds of connectivity on a normal mobile connection.
- No duplicate stock movements caused by retries in sync tests.
- A new user can complete onboarding and record the first movement in under 5 minutes.
- Backup export/import round-trips without data change.

## 11. Open product questions

Tracked in [09 — Open Questions](09-open-questions.md), including multi-user scope, multi-location scope, barcode timing, negative-stock policy, and platform priority.
