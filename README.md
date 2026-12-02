# Stock System

Working title for an **offline-first inventory and stock management mobile app**.

> **Status: Planning.** No application code exists yet. This repository currently contains product, architecture, data, and delivery documents only.

## What it is

A mobile app for small businesses to track products, stock levels, and stock movements. It works fully offline, stores data locally on the device, can import/export its data, and syncs with a server when an internet connection is available.

## Core principles

1. **Offline by default.** Every core flow (products, stock in/out, adjustments, search, reports) works without a network. The app never blocks on a request.
2. **Local data is the working copy.** The UI reads from the local database, not directly from the network. Sync runs in the background.
3. **The stock ledger is append-only.** Stock changes are recorded as immutable movements. Corrections are new movements, not edits. This makes multi-device sync safe.
4. **Sync is eventual, not magical.** Conflicts are detected, resolved by a defined policy, and surfaced to the user when judgment is needed.
5. **Data is portable.** Users can export a full backup and import/export CSV files without depending on the backend.

## Documentation map

| Document | Purpose |
|---|---|
| [01 — Product Requirements](docs/01-product-requirements.md) | Problem, users, scope, functional and non-functional requirements |
| [02 — Architecture](docs/02-architecture.md) | System topology, components, data flow, failure modes |
| [03 — Data Model](docs/03-data-model.md) | Entities, fields, relationships, constraints, sync metadata |
| [04 — Offline Sync](docs/04-offline-sync.md) | Outbox push, change-feed pull, conflicts, retries, edge cases |
| [05 — Import & Export](docs/05-import-export.md) | Backup format, CSV templates, validation and import UX |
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
| Sync model | Local-first outbox + server change feed, client-generated UUIDv7 IDs |
| Backend | FastAPI + PostgreSQL + SQLAlchemy + Alembic |
| Auth | Email/password with short-lived access token + rotating refresh token |
| Import/export | CSV (interchange) + versioned JSON backup (full fidelity) |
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
| **LWW** | Last-write-wins, a conflict policy for editable master data |
| **Bootstrap** | Full initial download of server state for a new device |

## Next step

Review [09 — Open Questions](docs/09-open-questions.md). Once the blocking items (backend approach, platforms, user model, location model, MVP scope) are confirmed, we scaffold the project against these documents.

---

_Document set version: 0.1 — 2026-12-02_
