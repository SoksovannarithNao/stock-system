# Stock System

Working title for an **offline-first inventory and stock management mobile app**.

> **Status: Phase 1 (Foundation).** The Flutter app scaffold is in [`stock_system/`](stock_system/README.md). Product, architecture, data, and delivery documents are in [`docs/`](docs/).

## What it is

A mobile app for small businesses to track products, stock levels, and stock movements. It works fully offline, stores data locally on the device, can import/export its data, and syncs with a server when an internet connection is available.

## Core principles

1. **Offline by default.** Every core flow (products, stock in/out, adjustments, search, reports) works without a network. The app never blocks on a request.
2. **Local data is the working copy.** The UI reads from the local database, not directly from the network. Sync runs in the background.
3. **The stock ledger is append-only.** Stock changes are recorded as immutable movements. Corrections are new movements, not edits. This makes multi-device sync safe.
4. **Sync is eventual, not magical.** Conflicts are detected, resolved by one server-order rule, and surfaced to the user when judgment is needed.
5. **Data is portable.** Users can export an authenticated, passphrase-encrypted full backup and import/export CSV files without depending on the backend.
6. **The server owns identity, time, and sync order.** The phone can propose; the server records who changed what, when, and in which order.

## Firm rules

These four rules are binding for v1 and override any conflicting detail elsewhere in the docs. Full definitions are in [00 — Firm Rules](docs/00-firm-rules.md).

1. **Real stock movements are always accepted and flagged.** The server records negative stock, clock skew, incomplete transfers, and suspicious patterns as flags instead of rejecting the movement.
2. **The server records who and when.** Actor, device, and authoritative timestamps come from the authenticated session and server clock, never from client-supplied values.
3. **Every person has their own account; adjustments and manual issues need a reason.** No shared logins. `adjustment_in` / `adjustment_out` and manual `issue` movements require a reason code. A high-risk adjustment is accepted and counted, then approved by an owner/admin other than its creator.
4. **One edit rule and one sync order.** Master data is server-order last-write-wins with a conflict log; stale edits and offline duplicate codes are flagged, never silently overwritten. Sync is bootstrap (if needed) → push oldest-first (parents before children) → pull ascending by `server_seq` → push again if unblocked. Bootstrap merges and never deletes unpushed work.

## Documentation map

| Document | Purpose |
|---|---|
| [00 — Firm Rules](docs/00-firm-rules.md) | Binding invariants for movement acceptance, identity/time, accounts, conflicts, and sync order |
| [01 — Product Requirements](docs/01-product-requirements.md) | Problem, users, scope, functional and non-functional requirements |
| [02 — Architecture](docs/02-architecture.md) | System topology, components, data flow, failure modes |
| [03 — Data Model](docs/03-data-model.md) | Entities, fields, relationships, constraints, sync metadata |
| [04 — Offline Sync](docs/04-offline-sync.md) | Outbox push, change-feed pull, conflicts, retries, edge cases |
| [05 — Import & Export](docs/05-import-export.md) | Encrypted backup format, restore semantics, CSV templates, validation and import UX |
| [06 — Tech Stack](docs/06-tech-stack.md) | Proposed stack, alternatives, and decision records |
| [07 — Security & Standards](docs/07-security-and-standards.md) | Threat model, auth, RBAC, data protection, testing gates |
| [08 — Roadmap](docs/08-roadmap.md) | Phased delivery plan with exit criteria |
| [09 — Open Questions](docs/09-open-questions.md) | Decisions needed before scaffolding and defaults if you want me to choose |

## Proposed architecture at a glance

| Area | Proposal |
|---|---|
| Client | Flutter (Dart), Android first, iOS supported by Flutter |
| Local database | Drift on SQLite (reactive queries, migrations) |
| State management | Riverpod |
| Sync model | Local-first outbox + server change feed, client-generated UUIDv7 IDs, server-order last-write-wins |
| Backend | FastAPI + PostgreSQL + SQLAlchemy + Alembic |
| Auth | Email/password with short-lived access token + rotating refresh token |
| Import/export | CSV (interchange) + versioned, authenticated, passphrase-encrypted JSON backup (full fidelity) |
| Hosting | Dockerized API + managed PostgreSQL |

These are proposals, not final decisions. The blocking choices are listed in [09 — Open Questions](docs/09-open-questions.md).

## Glossary

| Term | Meaning |
|---|---|
| **SKU** | Stock keeping unit, the unique business identifier for a product |
| **Movement** | An immutable record of a stock quantity change at a location |
| **Balance** | Current quantity for a product at a location, derived from movements |
| **Outbox** | Local queue of writes waiting to be pushed to the server |
| **Cursor** | Server sequence marker used to pull changes incrementally |
| **Tombstone** | A soft-delete marker that tells other devices a record was deleted |
| **LWW** | Last-write-wins in server acceptance order, the conflict policy for editable master data |
| **Bootstrap** | Full initial download of server state for a new device |

## Next step

Review [09 — Open Questions](docs/09-open-questions.md). The four binding rules and all blocking decisions are confirmed: per-person accounts (Q3), FastAPI + PostgreSQL with custom sync (Q1), Android first with iOS before public release (Q2), and a single default location UI on a multi-location data model (Q4). Next: scaffold the project (Phase 1) against these documents.

---

_Document set version: 0.2 — 2026-12-02_
