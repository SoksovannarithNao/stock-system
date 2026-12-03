# 09 — Open Questions & Decisions

> Status: Draft v0.1 · 2026-12-02
> Purpose: collect every decision that affects scaffolding, with options, a recommendation, and the impact of leaving it open.

## How to use this document

- **Blocking** items must be answered before Phase 1 (scaffold) or Phase 4 (sync).
- If you are happy with the recommendations, reply **"use the recommended defaults"** and I will record them and proceed.
- Answers get copied into the decision log at the bottom, with a date.

## Binding rules (already decided)

The four rules in [00 — Firm Rules](00-firm-rules.md) are fixed and are not open for alternative designs:

1. Real stock movements are always accepted and flagged; business-rule problems are not rejections.
2. The server records actor, device, and authoritative timestamps; client identity/time is advisory.
3. Every person has their own account; adjustments require a reason code.
4. Master data is server-order last-write-wins; sync follows one fixed order.

## A. Blocking decisions

### Q1 — Backend and sync strategy (decided: A)

| Option | What it means | Pros | Cons |
|---|---|---|---|
| **A. FastAPI + PostgreSQL + custom sync** (recommended) | Self-owned API, Postgres, outbox/change-feed protocol from [04](04-offline-sync.md) | Full control, no vendor bill, fits the ledger, exportable relational data | Most backend/sync work to build and test |
| B. Supabase + PowerSync | Managed Postgres/auth + managed sync engine | Fastest to a working multi-device demo, less custom sync code | Vendor dependency, cost, less control over conflict semantics |
| C. FastAPI + PostgreSQL + PowerSync | Self-owned API + managed sync layer | Less sync plumbing than A, keeps API control | Two systems to operate; PowerSync schema constraints |
| D. Firebase | Firestore + Firebase Auth | Fast auth/offline cache | NoSQL, weak ledger/reporting queries, lock-in, custom sync still needed |

**Recommendation:** A, with PowerSync kept as a documented fallback if sync becomes a schedule risk. The local-first app and data model are compatible with either.

**Decision (2026-12-02):** A — FastAPI + PostgreSQL + custom sync. The firm rules (accept-and-flag movements, server-derived actor/time, server-order LWW, fixed sync order) are custom semantics that a managed sync engine would have to be bent to fit; owning the protocol keeps them enforceable in one place. PowerSync (option C) stays the documented fallback if Phase 4 overruns its time box.

---

### Q2 — Platform priority (decided: A)

| Option | Notes |
|---|---|
| **A. Android first, iOS before public release** (recommended) | Faster iteration, easier device testing; Flutter keeps iOS viable |
| B. Android and iOS from day one | Requires Apple hardware/account early; doubles device testing |
| C. Android only for v1 | Simplest, but excludes iOS users |

**Recommendation:** A. Define the iOS release target before Phase 6.

**Decision (2026-12-02):** A — build and test on Android first; ship iOS before the public release. No platform-specific code without an iOS equivalent planned, so iOS stays a packaging and testing step, not a rewrite.

---

### Q3 — User model for v1 (decided)

**Decision:** Per-person accounts at launch. No shared logins. Roles: `owner`, `admin`, `staff`, `viewer`, enforced server-side. The owner invites/deactivates users and assigns roles. Devices belong to the signed-in person.

**Impact:** v1 includes user invitations, role assignment, and user deactivation. Stock movements always resolve to a real person, not a shared account.

---

### Q4 — Locations (decided: A)

| Option | Notes |
|---|---|
| **A. Single default location in the UI, multi-location data model** (recommended) | Keeps MVP focused; no data migration later |
| B. Multi-location UI at launch | Adds location switchers, transfers, per-location reporting |
| C. Multi-location plus transfers at launch | Significantly larger scope |

**Recommendation:** A. Transfers are Phase 7.

**Decision (2026-12-02):** A — one default location in the UI; every movement and balance still carries `location_id`, so multi-location and transfers in Phase 7 need no data migration. The server rejects `transfer_*` movement types until transfers ship.

---

### Q5 — Authentication method

| Option | Notes |
|---|---|
| **A. Email + password with JWT refresh** (recommended) | Standard, works offline after first login, straightforward backend |
| B. Email magic link | No password to manage, but requires network for every login and email deliverability work |
| C. Social sign-in (Google/Apple) | Convenient, adds provider setup and review requirements |
| D. Phone OTP | Common in some markets, adds SMS cost and provider dependency |

**Recommendation:** A. Add Apple sign-in later if iOS requires it for other social options.

---

### Q6 — Barcode scanning

| Option | Notes |
|---|---|
| **A. Post-v1 (Phase 7)** (recommended) | Manual SKU/barcode search is enough for the core loop |
| B. In v1 | Valuable for shops, but adds camera permissions, testing, and UX scope |

**Recommendation:** A, unless barcode scanning is the primary daily workflow. Data model already stores barcodes.

---

### Q7 — Negative stock policy (client UX)

The server rule is fixed: every real movement is accepted, and a negative result is flagged `negative_balance`. This question is only about the client's default behavior before submission.

| Option | Notes |
|---|---|
| **A. Warn and block by default, owner/admin override** (recommended) | Prevents accidental overselling; the override still sends a valid movement that the server will record and flag |
| B. Allow with warning | Fewer interruptions; more risk of misleading balances |
| C. Always block | Safest on paper, but cannot prevent negatives created by offline merges; the server still accepts those |

**Recommendation:** A for the client. The server never rejects a real movement because it makes stock negative.

---

### Q8 — Currency and locale

| Option | Notes |
|---|---|
| **A. Business-configurable currency, English UI, USD default** (recommended) | Flexible enough for most users, no translation work in v1 |
| B. Fixed currency for your target market | Simpler, but locks the app to one market |
| C. Multiple currencies per business | Accounting complexity; out of scope |

**Recommendation:** A. Add Khmer or another locale when there is a concrete user need.

## B. Decisions needed during build

### Q9 — Conflict review experience

The winner rule is fixed: server-order last-write-wins for master data, with the previous value retained. This question is only about how much review UI to build.

| Option | Notes |
|---|---|
| **A. Automatic resolution + conflict log/review screen** (recommended) | Never blocks sync; users can inspect what was overwritten |
| B. Prompt during sync before applying | Disruptive, hard offline, and unnecessary for the fixed rule |
| C. Field-level three-way merge suggestions | Extra convenience; does not change the winner rule |

**Recommendation:** A for v1. The rule itself is not open: the last server-accepted master-data edit wins; phone clocks never decide.

---

### Q10 — Import formats at launch

| Option | Notes |
|---|---|
| **A. CSV + JSON backup** (recommended) | Covers bulk setup, analysis, and recovery |
| B. Add Excel (`.xlsx`) at launch | Friendlier for non-technical users; extra parsing/formatting work |

**Recommendation:** A. Add Excel after the CSV workflow is stable.

---

### Q11 — Backup and local database encryption

| Option | Notes |
|---|---|
| **A. OS encryption + encrypted, authenticated backups now; SQLCipher next** (recommended) | Protects exported files without delaying local DB encryption work |
| B. OS encryption only; unencrypted backups with a warning | Ships faster, but a stolen backup exposes all business data |
| C. SQLCipher + encrypted backups at launch | Strongest at-rest protection; meaningful extra work |

**Recommendation:** A. Backups are passphrase-encrypted and authenticated (Argon2id + AEAD) in v1; SQLCipher remains a later milestone.

---

### Q12 — Offline access grace period

| Option | Notes |
|---|---|
| **A. Server-issued 14-day offline lease, then read-only; clock rollback expires it immediately** (recommended) | Balances usability with revocation safety; the phone clock cannot extend it |
| B. Unlimited offline use until a sync fails | Most convenient, weakest revocation story |
| C. 24–72 hours | Tighter security, worse for intermittent connectivity |

**Recommendation:** A. The lease is server-signed and checked against a monotonic clock and a stored server-time checkpoint; changing the phone clock cannot extend grace. The period is configurable per business.

---

### Q13 — Hosting and region

| Option | Notes |
|---|---|
| **A. Managed PostgreSQL + small container host near the main user base** (recommended) | Low ops burden, predictable cost, backups handled |
| B. Self-managed VPS for both API and Postgres | Cheapest, most operational responsibility |
| C. Serverless API + managed Postgres | Scales to zero, but cold starts and connection limits need care |

**Recommendation:** A. Pick the region based on where the first users are.

---

### Q14 — Scale target

| Assumption | Proposed target |
|---|---|
| Products | 10,000 |
| Movements | 100,000 |
| Devices per business | 4 |
| Sync operations per month | 10,000 |
| CSV import rows | 50,000 |

**Recommendation:** design and test to these numbers; do not optimize for millions before there is demand.

---

### Q15 — Background sync

| Option | Notes |
|---|---|
| **A. Foreground sync is primary; Android background sync post-v1** (recommended) | Honest about OS limits; less platform work |
| B. Implement background sync in v1 | Convenient, but iOS is opportunistic and testing is harder |

**Recommendation:** A. Users can always open the app or pull to refresh.

---

### Q16 — Who can export data

| Option | Notes |
|---|---|
| **A. Owner and admin only** (recommended) | Limits accidental leakage of pricing and stock data |
| B. All roles including staff/viewer | Convenient, weaker data governance |

**Recommendation:** A.

## C. Recommended defaults (summary)

If you want me to proceed without answering each item:

| Decision | Default |
|---|---|
| Backend | FastAPI + PostgreSQL, custom sync (Q1-A) |
| Platforms | Android first, iOS before public release (Q2-A) |
| Users | Per-person accounts, owner/admin/staff/viewer at launch (Q3 — decided) |
| Locations | Single default location UI, multi-location schema (Q4-A) |
| Auth | Email/password + rotating refresh tokens (Q5-A) |
| Barcode | Post-v1 (Q6-A) |
| Negative stock | Client warns and blocks by default; owner/admin override; server accepts and flags (Q7-A) |
| Adjustments | Reason required for adjustments and manual issues; high-risk adjustments require owner/admin approval |
| Duplicate codes | Accept both products; later one gets a provisional unique code and a `code_conflict` for review |
| Audit | Fixed coverage includes auth, master data, roles, devices, settings, approvals/rejections, imports, exports, and restores |
| Currency/locale | Configurable currency, English UI, USD default (Q8-A) |
| Conflicts | Server-order LWW + conflict log/review (Q9-A) |
| Import | CSV + JSON (Q10-A) |
| Encryption | OS-level local DB now; encrypted, authenticated backups in v1; SQLCipher next (Q11-A) |
| Offline grace | 14-day server-issued lease with clock-tamper detection (Q12-A) |
| Hosting | Managed Postgres + small container host (Q13-A) |
| Scale | 10k products / 100k movements / 4 devices (Q14) |
| Background sync | Post-v1 (Q15-A) |
| Export rights | Owner/admin (Q16-A) |

## D. Decision log

Record confirmed answers here so later work has one source of truth.

| Date | ID | Decision | Confirmed by |
|---|---|---|---|
| 2026-12-02 | Scope | Inventory/stock management, not trading or POS | User |
| 2026-12-02 | Mode | Offline-first mobile app with local data, import/export, and sync when online | User |
| 2026-12-02 | Phase | Planning documents only; no application code yet | User |
| 2026-12-03 | Phase | Phase 1 foundation scaffolded in `app/`: Flutter + Drift schema v1, no product screens or sync yet | User approved |
| 2026-12-02 | R1 | Server always accepts real stock movements and flags problems | User |
| 2026-12-02 | R2 | Server records actor and authoritative time, not the phone | User |
| 2026-12-02 | R3 | Per-person accounts; stock adjustments require a reason | User |
| 2026-12-02 | R4 | Server-order LWW for edits; one fixed sync order | User |
| 2026-12-02 | Q3 | Per-person accounts with roles at launch | User (R3) |
| 2026-12-02 | Q7 | Server accept-and-flag fixed by R1; client warns/blocks by default and only owner/admin may override | User (R1); design fix |
| 2026-12-02 | Q9 | Server-order LWW fixed by R4; automatic resolution with conflict-log review is the design | User (R4); design fix |
| 2026-12-02 | Q1 | FastAPI + PostgreSQL + custom sync; PowerSync as fallback | User delegated to Claude |
| 2026-12-02 | Q2 | Android first, iOS before public release | User delegated to Claude |
| 2026-12-02 | Q4 | Single default location UI, multi-location data model; transfers Phase 7 | User delegated to Claude |
| 2026-12-02 | Q11 | Encrypted, authenticated backups in v1; SQLCipher remains next | Doc review (design fix) |
| 2026-12-02 | Backups | Encrypted, authenticated backups in v1; restore via staging DB; outbox quarantined and cursor reset | Doc review |
| 2026-12-02 | Offline grace | Server-issued lease; clock rollback cannot extend it | Doc review |
| 2026-12-02 | Audit | Fixed coverage including imports, exports, and restores | Doc review |
| 2026-12-02 | Approval | High-risk adjustments require owner/admin approval | Doc review |

## E. Applied design corrections (2026-12-02)

These resolve the review findings. They are recorded here so later work can see why the documents differ from the first draft.

| Finding | Resolution | Where |
|---|---|---|
| Local triggers blocked storing server actor/time | Server metadata lives in `movement_sync_status`; the immutable movement row is never updated | 00 R2, 03 §4.8, 04 §5.1 |
| Bootstrap could delete unpushed movements | Bootstrap is insert-or-merge; it never truncates or deletes local movements/outbox | 00 R4, 04 §6.3 |
| Rejected movements stayed in balances forever | Rejection sets local status `rejected`, excluded from balances/stock value, retained as evidence | 00 R1, 03 §4.9, 04 §8 |
| Offline duplicate product codes had no rule | Later duplicate accepted with `code_conflict` and provisional unique code; movements unaffected | 00 R4, 03 §5, 04 §7 |
| Staff bypassed adjustment reasons via `issue`; no approval threshold | Manual issues require issue reasons; high-risk adjustments accepted, flagged, and approved separately | 00 R3, 03 §4.8, 07 §4 |
| Restore could rewrite history via plain checksum, table clearing, or undefined outbox | AEAD-authenticated encrypted backup; staging validation; one transaction; outbox quarantine; `snapshot_required` | 05 §3, 07 §8 |
| Audit scope conflicted and omitted import/export/restore | One fixed audit list covers auth, master data, roles, devices, settings, movements, approvals, imports, exports, restores | 01 FR-X2, 07 §9 |
| Negative-stock override permission was missing | RBAC grants override only to owner/admin | 01 FR-S8, 07 §4 |
| Long-offline edit could overwrite silently | Every stale `base_version` creates `stale_edit` and a review item | 00 R4, 03 §4.10.1, 04 §7 |
| Stock value was 1000× too high | `SUM(scaled balance × cost) / QTY_SCALE`, rounded once | 03 §6, 05 §5.2 |
| Import atomicity contradicted the 50k row limit | v1 is atomic up to 50,000 rows; no chunked partial commit | 05 §7–8 |
| Re-saving a CSV re-added opening stock | Opening ID is derived from business + product + location, not file hash or row | 03 §4.8, 05 §4.5 |
| `op_id` was not scoped per business | Idempotency key is `(business_id, op_id)` | 03 §4.11, 04 §4 |
| Clock rollback extended offline grace | Server-signed lease plus wall-clock checkpoint, monotonic elapsed, and boot ID | 04 §10, 07 §3 |
| Remote wipe could be declined | Wipe is mandatory once received; no veto; device confirms after execution | 04 §10, 07 §3, §10 |

## F. Things deliberately left out of v1

Recorded here so they do not creep back in unnoticed:

- Accounting, invoicing, tax reports.
- Purchase orders, suppliers, customers.
- Batch/serial/expiry tracking.
- Multi-warehouse transfers.
- Barcode scanning.
- Web admin console.
- Multi-tenant self-service signup and billing.
- Real-time collaboration.
- Scheduled cloud backups.
- Excel import/export.
