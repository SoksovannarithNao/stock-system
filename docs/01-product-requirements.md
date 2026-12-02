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
Staff records an issue or a stock-count adjustment with a required reason. A high-risk adjustment is accepted and counted immediately but is queued for owner/admin approval. If the device is offline, the movement is stored locally and synced later.

### J4 — Check stock health
Owner opens the dashboard, sees low-stock products and recent movement activity, and filters by location.

### J5 — Use a second device
A second device signs in, performs a bootstrap download, and continues working. Changes from both devices merge into the same ledger.

### J6 — Back up or migrate
Owner exports an authenticated, passphrase-encrypted JSON backup, or exports products and stock levels as CSV for a spreadsheet. On a new device, the backup can be restored if the server is unavailable.

### J7 — Import a catalog
Owner downloads a CSV template, fills it in, imports it with a validation preview, and fixes row-level errors before committing.

## 6. Functional requirements

Priority: **MVP** (v1), **Next** (v1.x), **Later**.

### 6.1 Products and catalog

| ID | Requirement | Priority |
|---|---|---|
| FR-P1 | Create, edit, archive, and restore products | MVP |
| FR-P2 | Unique SKU per business; optional unique barcode. Offline duplicate codes are accepted with a `code_conflict` and a provisional unique code; stock is never rejected | MVP |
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
| FR-S3 | Movement fields: product, location, type, signed quantity, unit cost (optional), reason (adjustments and manual issues), reference, note, occurred-at; server-recorded actor/device/timestamp are shown from sync metadata, never written into the movement row | MVP |
| FR-S4 | Current balance per product/location is derived from movements and shown immediately | MVP |
| FR-S5 | Movement history per product with filters (type, date, location, actor) and visible flags | MVP |
| FR-S6 | Low-stock indicator based on reorder level | MVP |
| FR-S7 | Opening balance entry during onboarding/import | MVP |
| FR-S8 | Client-side negative-stock policy: warn and block by default; only owner/admin may override (see RBAC) | MVP |
| FR-S9 | Server accepts every real movement and flags business-rule problems instead of rejecting it | MVP |
| FR-S10 | Adjustments and manual issues require a reason code; `other` requires an explanatory note | MVP |
| FR-S11 | Stock-count mode that computes adjustment deltas | Next |
| FR-S12 | Transfer workflow with in-transit state | Next |
| FR-S13 | Barcode scanning to open a product or prefill a movement | Next |
| FR-S14 | High-risk adjustments (at/above business quantity or value threshold) are accepted and counted, then require non-creator owner/admin approval; a sole owner/admin may self-approve with a flag | MVP |
| FR-S15 | Rejected movements remain in local evidence, are excluded from balances and stock value, and appear in an issues view | MVP |
| FR-S16 | Offline duplicate SKU/barcode conflicts are accepted with a provisional unique code and surfaced for owner/admin merge or rename | MVP |

### 6.4 Dashboard and reporting

| ID | Requirement | Priority |
|---|---|---|
| FR-D1 | Dashboard: total active SKUs, total stock value, low-stock count, recent movements | MVP |
| FR-D2 | Stock value uses cost price (and optionally sale price); scaled quantity × cost is divided by `QTY_SCALE` exactly once | MVP |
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
| FR-O8 | Conflicts in editable master data are resolved by server-order LWW, recorded in the conflict log, and any stale edit is flagged for review | MVP |
| FR-O9 | Optional background sync on Android (best effort; not guaranteed by OS) | Next |
| FR-O10 | Device list with revoke/remote sign-out | MVP |
| FR-O11 | Remote wipe executes mandatorily once the server command reaches the device; it cannot be declined by the device user | MVP |
| FR-O12 | Bootstrap is non-destructive: it never truncates tables and never deletes unpushed movements | MVP |
| FR-O13 | Idempotency is scoped by `(business_id, op_id)`; the same ID in another business is a different operation | MVP |

### 6.6 Import and export

| ID | Requirement | Priority |
|---|---|---|
| FR-I1 | Export full JSON backup with schema version, manifest, and authenticated encryption | MVP |
| FR-I2 | Restore JSON backup with validation and confirmation; restore into a staging DB, quarantine the outbox, and require bootstrap before pushing | MVP |
| FR-I3 | Import products and opening stock from CSV with dry-run preview and row-level errors | MVP |
| FR-I4 | Export products, balances, and movements to CSV | MVP |
| FR-I5 | Prevent duplicate rows and opening stock on re-import using stable business keys and import batch fingerprints | MVP |
| FR-I6 | Excel (.xlsx) import/export | Next |
| FR-I7 | Optional recovery key or escrow path for a lost backup passphrase | Next |

### 6.7 Authentication and access

| ID | Requirement | Priority |
|---|---|---|
| FR-A1 | Sign in, sign out, and persist session securely | MVP |
| FR-A2 | Short-lived access token with refresh flow | MVP |
| FR-A3 | Each person has their own account; no shared logins | MVP |
| FR-A4 | Roles: owner, admin, staff, viewer; enforced server-side | MVP |
| FR-A5 | Owner can invite/deactivate users and assign roles | MVP |
| FR-A6 | Server-issued offline lease with clock-tamper detection; read-only when expired | MVP |
| FR-A7 | Optional biometric/PIN app lock | Next |
| FR-A8 | Password reset and email verification | MVP |
| FR-A9 | OTP/2FA for owner accounts | Later |

### 6.8 Audit and settings

| ID | Requirement | Priority |
|---|---|---|
| FR-X1 | Every movement records the server-derived actor, device, and authoritative timestamp | MVP |
| FR-X2 | Append-only audit log covering auth events, master-data create/update/delete/restore, users, roles/memberships, devices/wipe, settings, movement rejections, approvals, flags, conflicts, imports, exports, and restores | MVP |
| FR-X3 | Movement flags are durable, visible, and resolvable with a server-recorded actor/time | MVP |
| FR-X4 | Settings: business name, currency, locale, low-stock defaults, adjustment approval thresholds, negative-stock policy, sync controls | MVP |
| FR-X5 | Import, export, and restore activity history (local audit entry plus synced server audit event) | MVP |

## 7. Non-functional requirements

| Area | Requirement |
|---|---|
| **Offline** | 100% of MVP core flows work offline. No screen requires a live request to render. |
| **Latency** | Local reads/writes typically under 100 ms; product search under 200 ms for 10k products. |
| **Durability** | A confirmed write is committed to SQLite before UI confirmation. No loss on crash. |
| **Sync** | Idempotent, resumable, bounded batches (default 500 records). Partial failure never corrupts local data. Fixed order: bootstrap (non-destructive) → push oldest-first → pull by `server_seq`. `op_id` is scoped per business. |
| **Conflict rule** | Server-order last-write-wins for master data; losing values retained in a conflict log; stale overwrites and duplicate product codes are flagged. Valid stock movements are never edited or discarded; rejected movements are excluded from balances. |
| **Audit authority** | The server derives actor, device, and authoritative timestamps from the authenticated session and server clock. Client timestamps are advisory only. Audit coverage includes auth, master data, roles, devices, settings, approvals/rejections, imports, exports, and restores. |
| **Scale (v1 target)** | Up to 10k products, 100k movements, 4 devices, 10k sync operations/month, 50k rows per atomic CSV import. Design should not hard-cap ordinary queries at these numbers. |
| **Security** | TLS only; tokens in secure storage; no secrets in the app bundle; server-side authorization on every write; no shared user accounts; encrypted backups; mandatory remote wipe; server-anchored offline lease. |
| **Privacy** | Collect minimal personal data. Exports contain business data, never credentials. |
| **Reliability** | Database migrations are forward-only and tested. Crash reporting enabled before release. |
| **Accessibility** | Minimum touch target 44 dp, semantic labels for icon actions, scalable text. |
| **Localization** | English first; all strings externalized for future translation. |
| **Platforms** | Android first. iOS builds supported by Flutter and targeted before public release. |

## 8. MVP definition

v1 is complete when a user can:

1. Sign in with a personal account, create a business with a default location, and invite a staff member.
2. Add or import products.
3. Record receipts, issues, and adjustments fully offline; every adjustment and manual issue requires a reason, and high-risk adjustments require recorded approval.
4. See accurate balances, low-stock warnings, movement history, and any server flags.
5. Export an authenticated, passphrase-encrypted full backup and re-import it on a clean install.
6. Sign in on a second device, sync, and see the same ledger.
7. Make concurrent offline changes on two devices and have them merge without double-counting stock; the last server-accepted master-data edit wins, stale overwrites and duplicate product codes are flagged and reviewable, and the losing value is retained.
8. Have a negative-stock or clock-skew movement accepted and clearly flagged rather than rejected; a movement the server rejects is removed from local balances and shown in an issues view.
9. See sync status and review or acknowledge any surfaced conflict, flag, rejection, or approval request.

## 9. Assumptions

- One business per installation/account in v1.
- One currency per business.
- The primary device is an Android phone; tablets are supported by responsive layout.
- Internet is intermittent rather than absent for weeks; sync should still tolerate long offline periods.
- The catalog is small-to-medium (thousands, not millions, of SKUs).
- Users are trusted staff; the role model prevents accidents, not a determined attacker with physical device access.
- Each person has a personal account; devices are registered to that person.

## 10. Success metrics

- Zero data-loss reports from offline writes in beta.
- 95% of sync operations complete within 5 seconds of connectivity on a normal mobile connection.
- No duplicate stock movements caused by retries in sync tests.
- Every rejected movement is excluded from balances and visible in the issues view.
- Every accepted negative-stock, clock-skew, or incomplete-transfer movement is visible in the flags view.
- A new user can complete onboarding and record the first movement in under 5 minutes.
- Backup export/import round-trips without data change.

## 11. Open product questions

Tracked in [09 — Open Questions](09-open-questions.md), including backend approach, platform priority, multi-location scope, barcode timing, and hosting region. The four binding rules are recorded in [00 — Firm Rules](00-firm-rules.md). Encrypted backups and the server-anchored offline lease are now design requirements, not open questions.

## 12. Acceptance tests for the resolved design rules

These tests are required before the affected feature is considered done.

| Test | Expected result |
|---|---|
| Sync an accepted movement | Server metadata is written to `movement_sync_status`; the immutable movement row and `content_hash` do not change |
| Server rejects a queued movement | Local status becomes `rejected`; balance and stock value exclude it; evidence remains in the issues view |
| Two offline devices create the same SKU/barcode | Both products exist; the later one gets `code_conflict` and a provisional code; its movements are accepted by product ID |
| Staff logs an unexplained manual issue | Rejected as invalid, exactly like an unexplained adjustment |
| Staff creates a high-risk adjustment | Accepted, counted, flagged `approval_required`; staff cannot approve it |
| Long-offline edit based on an old `base_version` | Server-order LWW still applies, but a `stale_edit` conflict and review item are produced |
| Phone clock is wound back during offline grace | App becomes read-only immediately; grace is not extended |
| Owner/admin sends a remote wipe | Device cannot decline; local business data, credentials, and keys are wiped and confirmed to the server |
| Re-import a re-saved CSV | No duplicate opening movement; at most one opening per product/location |
| Import 50,000 rows with one bad row | No partial commit; all rows roll back with row-level errors |
| Restore a tampered backup | AEAD authentication fails before any write; live data is unchanged |
| Restore a valid backup with pending outbox | Domain tables replace in one transaction, outbox is quarantined, cursor becomes `snapshot_required`, and no old operation is auto-pushed |
| Bootstrap with unpushed movements | Local rows and outbox survive; server snapshot merges; no ledger trigger is bypassed |
| Reuse an `op_id` in another business | Treated as a new operation under `(business_id, op_id)` |
| Compute stock value for 10 units at 12.50 | Result is 125.00, not 125,000.00 |
| Pull an import/export/restore event | Server audit log contains the event with server-derived actor, device, and time |
