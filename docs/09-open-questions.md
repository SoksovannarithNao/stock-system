# 09 — Open Questions & Decisions

> Status: Draft v0.1 · 2026-12-02
> Purpose: collect every decision that affects scaffolding, with options, a recommendation, and the impact of leaving it open.

## How to use this document

- **Blocking** items must be answered before Phase 1 (scaffold) or Phase 4 (sync).
- If you are happy with the recommendations, reply **"use the recommended defaults"** and I will record them and proceed.
- Answers get copied into the decision log at the bottom, with a date.

## A. Blocking decisions

### Q1 — Backend and sync strategy

| Option | What it means | Pros | Cons |
|---|---|---|---|
| **A. FastAPI + PostgreSQL + custom sync** (recommended) | Self-owned API, Postgres, outbox/change-feed protocol from [04](04-offline-sync.md) | Full control, no vendor bill, fits the ledger, exportable relational data | Most backend/sync work to build and test |
| B. Supabase + PowerSync | Managed Postgres/auth + managed sync engine | Fastest to a working multi-device demo, less custom sync code | Vendor dependency, cost, less control over conflict semantics |
| C. FastAPI + PostgreSQL + PowerSync | Self-owned API + managed sync layer | Less sync plumbing than A, keeps API control | Two systems to operate; PowerSync schema constraints |
| D. Firebase | Firestore + Firebase Auth | Fast auth/offline cache | NoSQL, weak ledger/reporting queries, lock-in, custom sync still needed |

**Recommendation:** A, with PowerSync kept as a documented fallback if sync becomes a schedule risk. The local-first app and data model are compatible with either.

**If undecided:** Phase 1–3 can proceed; Phase 4 cannot.

---

### Q2 — Platform priority

| Option | Notes |
|---|---|
| **A. Android first, iOS before public release** (recommended) | Faster iteration, easier device testing; Flutter keeps iOS viable |
| B. Android and iOS from day one | Requires Apple hardware/account early; doubles device testing |
| C. Android only for v1 | Simplest, but excludes iOS users |

**Recommendation:** A. Define the iOS release target before Phase 6.

---

### Q3 — User model for v1

| Option | Notes |
|---|---|
| **A. One owner account, multiple devices** (recommended) | Proves offline sync; roles modeled but staff UI is post-v1 |
| B. Owner + staff roles at launch | Useful for real shops; more auth/UI/testing work |
| C. Full roles (owner/admin/staff/viewer) at launch | Most complete, most scope |

**Recommendation:** A for the first release, with the RBAC schema and server checks in place so B/C do not require a redesign.

**Impact:** Movement `created_by` is always the owner in v1; device ID still distinguishes devices.

---

### Q4 — Locations

| Option | Notes |
|---|---|
| **A. Single default location in the UI, multi-location data model** (recommended) | Keeps MVP focused; no data migration later |
| B. Multi-location UI at launch | Adds location switchers, transfers, per-location reporting |
| C. Multi-location plus transfers at launch | Significantly larger scope |

**Recommendation:** A. Transfers are Phase 7.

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

### Q7 — Negative stock policy

| Option | Notes |
|---|---|
| **A. Warn and block by default, owner override** (recommended) | Prevents accidental overselling; remains usable offline with an explicit override |
| B. Allow with warning | Fewer interruptions; risk of misleading balances |
| C. Always block | Safest on paper, but offline merges can still produce negatives |

**Recommendation:** A. The server records merged negatives rather than rejecting valid offline work.

---

### Q8 — Currency and locale

| Option | Notes |
|---|---|
| **A. Business-configurable currency, English UI, USD default** (recommended) | Flexible enough for most users, no translation work in v1 |
| B. Fixed currency for your target market | Simpler, but locks the app to one market |
| C. Multiple currencies per business | Accounting complexity; out of scope |

**Recommendation:** A. Add Khmer or another locale when there is a concrete user need.

## B. Decisions needed during build

### Q9 — Conflict experience

| Option | Notes |
|---|---|
| **A. Auto last-write-wins for master data + conflict log** (recommended) | Simple, never blocks the user; movements are conflict-free |
| B. Always ask the user to resolve | Safer for edits, but disruptive and hard offline |
| C. Field-level three-way merge | Best quality, most implementation work |

**Recommendation:** A for v1; revisit C if users report lost edits.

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
| **A. OS encryption now; unencrypted backups with a warning; SQLCipher and encrypted backups next** (recommended) | Ships faster; documented accepted risk |
| B. Encrypted backups at launch | Better protection for exported files; adds password UX and crypto testing |
| C. SQLCipher + encrypted backups at launch | Strongest at-rest protection; meaningful extra work |

**Recommendation:** A for v1, with encryption promoted if the app will hold sensitive pricing or customer data.

---

### Q12 — Offline access grace period

| Option | Notes |
|---|---|
| **A. 14 days since last successful refresh, then read-only** (recommended) | Balances usability with revocation safety |
| B. Unlimited offline use until a sync fails | Most convenient, weakest revocation story |
| C. 24–72 hours | Tighter security, worse for intermittent connectivity |

**Recommendation:** A, configurable per business if needed.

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
| Users | One owner per business in v1, RBAC modeled (Q3-A) |
| Locations | Single default location UI, multi-location schema (Q4-A) |
| Auth | Email/password + rotating refresh tokens (Q5-A) |
| Barcode | Post-v1 (Q6-A) |
| Negative stock | Warn and block, owner override (Q7-A) |
| Currency/locale | Configurable currency, English UI, USD default (Q8-A) |
| Conflicts | LWW + conflict log (Q9-A) |
| Import | CSV + JSON (Q10-A) |
| Encryption | OS-level now; encrypted backups/SQLCipher next (Q11-A) |
| Offline grace | 14 days, then read-only (Q12-A) |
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
| 2026-12-02 | Q1 | _Pending_ | |
| 2026-12-02 | Q2 | _Pending_ | |
| 2026-12-02 | Q3 | _Pending_ | |
| 2026-12-02 | Q4 | _Pending_ | |

## E. Things deliberately left out of v1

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
