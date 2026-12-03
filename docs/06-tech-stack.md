# 06 — Tech Stack & Decisions

> Status: Draft v0.1 · 2026-12-02
> Related: [02 — Architecture](02-architecture.md), [09 — Open Questions](09-open-questions.md)

## 1. Proposed stack

| Layer | Choice | Why |
|---|---|---|
| Mobile framework | **Flutter (Dart)** | Single codebase for Android/iOS, strong offline/local DB ecosystem, mature tooling |
| State management | **Riverpod** | Testable, compile-safe providers, good async/stream support; one pattern app-wide |
| Local database | **Drift (SQLite)** | Relational model fits inventory, typed queries, reactive streams, migrations, background isolate |
| Navigation | **go_router** | Declarative routes, deep links, testable navigation |
| HTTP client | **Dio** | Interceptors for auth/retry/logging, cancellation, timeouts |
| Connectivity | **connectivity_plus + reachability check** | Interface changes are signals; actual internet reachability must be verified |
| Secure storage | **flutter_secure_storage** | Keychain/Keystore-backed token storage |
| IDs | **uuid (v7)** | Time-sortable, client-generated, offline-safe |
| CSV | **csv** package | Streaming-friendly parsing/writing with proper quoting |
| Backup crypto | **cryptography** + Argon2id | XChaCha20-Poly1305 AEAD and passphrase-based key derivation for backups |
| Files | **file_picker, share_plus, path_provider** | Pick/export files and share backups |
| Localization | **intl + flutter_localizations** | Externalized strings, locale-aware formatting |
| Crash reporting | **Sentry** | Crash and error visibility before beta/release |
| Charts (later) | **fl_chart** | Dashboard/reporting visuals |
| Barcode (later) | **mobile_scanner** | Camera scanning without a paid service |
| Backend | **FastAPI + Pydantic v2** | Explicit contracts, async, fast development, good OpenAPI docs |
| ORM / migrations | **SQLAlchemy 2 + Alembic** | Mature relational modeling and forward-only migrations |
| Database | **PostgreSQL 16+** | Transactions, constraints, JSONB, reliable sync sequences |
| Auth | **JWT access + rotating refresh, Argon2id** | Standard mobile session model; server-side revocation |
| Deployment | **Docker + managed PostgreSQL** | Reproducible API; provider-managed backups |
| CI | **GitHub Actions** | Lint, test, build, dependency/security checks |
| Testing | **flutter_test, integration_test, mocktail; pytest** | Unit, widget, integration, and backend contract tests |

Exact package versions are pinned at scaffold time (`pubspec.lock`, lockfile for Python dependencies). Do not hardcode versions from this document.

## 2. Why Drift over alternatives

| Option | Strengths | Weaknesses for this project |
|---|---|---|
| **Drift** | SQL relational model, typed queries, reactive streams, migrations, joins, testability | Slightly more setup than key-value stores |
| Isar | Very fast, simple object storage | NoSQL shape; weaker for joins/ledger reporting; migration story less conventional |
| Hive | Simple, fast key-value | Not a relational DB; reporting and referential integrity become manual |
| Raw sqflite | Full control, small dependency | Hand-written SQL/migrations everywhere; slower and more error-prone |
| ObjectBox | Fast, sync option | Commercial sync direction, less control over conflict semantics |

Inventory needs joins (product + location + movement), aggregate queries, constraints, and durable migrations. Drift is the best fit.

## 3. Sync: build vs. buy

| Option | Description | Pros | Cons |
|---|---|---|---|
| **Custom outbox + change feed** (proposed) | App-owned protocol described in [04](04-offline-sync.md) | Full control, no recurring fee, fits append-only ledger, exportable SQL | More code to build and test; must own edge cases |
| PowerSync | Managed sync between Postgres and SQLite clients | Mature sync engine, Flutter SDK, less custom plumbing | Service dependency/cost, opinionated schema/protocol, still needs conflict policy |
| ElectricSQL | Postgres-to-client sync | Postgres-native, active project | Adds infrastructure; fit for write-heavy offline ledgers must be validated |
| Couchbase Lite / PouchDB | Document replication | Mature offline replication | Document model, conflict semantics, and operational overhead; poor relational fit |
| Firebase Firestore | Managed offline cache | Easy auth and realtime | NoSQL, weak aggregate/ledger queries, vendor lock-in; poor fit for exportable relational inventory |

**Recommendation:** build the custom sync engine for v1, keep it behind a `SyncService` interface, and revisit PowerSync if the sync work threatens the schedule. The data model (UUIDs, append-only movements, versions) is compatible with either choice.

## 4. Backend options

| Option | Pros | Cons | Verdict |
|---|---|---|---|
| **FastAPI + PostgreSQL (self-managed)** | Full control, simple deployment, no per-user vendor cost, fits the sync protocol and ledger | You own auth, backups, monitoring, and security patching | **Proposed** |
| Supabase + PowerSync | Managed Postgres/auth, fast start, mature sync option | Vendor dependency, cost at scale, less control over sync internals | Strong fallback |
| Firebase | Excellent mobile SDKs and offline cache | NoSQL, poor relational reporting, lock-in, custom sync still needed for ledgers | Not recommended |
| PocketBase | Very fast prototype, SQLite backend | Not built for multi-device sync and larger concurrency; operational limits | Prototype only |
| Custom Node/NestJS backend | Large ecosystem, TypeScript | More boilerplate than FastAPI for this scope; no clear advantage here | Viable alternative |

**Decision needed.** If the priority is fastest path to a working sync demo, Supabase + PowerSync is the lower-effort option. If the priority is control and no recurring service bill, FastAPI + PostgreSQL is the better long-term fit. See [09 — Open Questions](09-open-questions.md).

## 5. Proposed repository layout

This is the target shape. The Flutter app now lives in `app/`; `backend/` and
`infra/` arrive with Phase 4.

```text
stock-system/
├── README.md
├── docs/
├── app/                          # Flutter application
│   ├── lib/
│   │   ├── main.dart
│   │   ├── app/                  # app shell, routing, theme, bootstrap
│   │   ├── core/                 # config, errors, logging, extensions, constants
│   │   ├── data/
│   │   │   ├── db/               # Drift database, tables, migrations, DAOs
│   │   │   ├── repositories/
│   │   │   └── sync/             # outbox, push/pull, conflict handling
│   │   ├── features/
│   │   │   ├── auth/
│   │   │   ├── dashboard/
│   │   │   ├── products/
│   │   │   ├── stock/
│   │   │   ├── import_export/
│   │   │   ├── settings/
│   │   │   └── sync_status/
│   │   └── shared/               # reusable widgets, formatting, validation
│   ├── test/
│   └── integration_test/
├── backend/                      # FastAPI service (if chosen)
│   ├── app/
│   │   ├── api/                  # routers
│   │   ├── core/                 # config, security, logging
│   │   ├── models/               # SQLAlchemy models
│   │   ├── schemas/              # Pydantic contracts
│   │   ├── services/             # domain rules, sync apply logic
│   │   └── sync/
│   ├── alembic/
│   └── tests/
├── infra/                        # Dockerfiles, compose, deploy config
└── .github/workflows/            # CI
```

## 6. Architecture decision records

Status values: **Proposed** (needs confirmation), **Accepted** (for planning), **Superseded**.

| ID | Decision | Status | Notes |
|---|---|---|---|
| ADR-001 | Offline-first architecture with local DB as the working copy | Accepted | Core requirement |
| ADR-002 | Flutter as the mobile framework | Proposed | Mobile app requirement; Flutter is the default recommendation |
| ADR-003 | Drift/SQLite for local storage | Proposed | Relational ledger needs |
| ADR-004 | Stock is an append-only movement ledger | Accepted | Critical for safe merging |
| ADR-005 | Client-generated UUIDv7 identifiers | Accepted | Offline-safe, sortable |
| ADR-006 | Integer money and scaled integer quantities | Accepted | Avoid floating-point drift |
| ADR-007 | Riverpod as the single state-management approach | Proposed | Consistency and testability |
| ADR-008 | FastAPI + PostgreSQL backend | Accepted | Q1-A decided 2026-12-02 |
| ADR-009 | Custom sync engine for v1, PowerSync as fallback | Accepted | Q1-A decided 2026-12-02; firm rules need custom semantics |
| ADR-010 | Android first, iOS before public release | Accepted | Q2-A decided 2026-12-02 |
| ADR-011 | CSV + versioned, encrypted, authenticated JSON backup for data portability | Accepted | Covers MVP requirement; a plain checksum is not authenticity |
| ADR-012 | JWT access + rotating refresh tokens | Proposed | Confidential-client alternative later |
| ADR-013 | Single business per account in v1; tenant column on the server | Proposed | Keeps v1 scope controlled |
| ADR-014 | Server-order last-write-wins for master data with a visible conflict log | Accepted | One edit rule; phone clocks never decide |
| ADR-015 | Server accepts every real stock movement and records problems as flags | Accepted | Negative stock, skew, incomplete transfers are flags, not rejections |
| ADR-016 | Server derives actor, device, and authoritative timestamps | Accepted | Client-supplied identity/time is ignored for authority |
| ADR-017 | Per-person accounts with server-enforced roles; adjustments require a reason | Accepted | No shared logins; reason codes are mandatory |
| ADR-018 | Fixed sync order: bootstrap → push oldest-first → pull by `server_seq` → push if unblocked | Accepted | One order; push always before pull |
| ADR-019 | Immutable movement rows plus a separate `movement_sync_status` table | Accepted | Server metadata is writable without breaking ledger immutability |
| ADR-020 | Server-rejected movements are retained as evidence but excluded from balances | Accepted | Prevent stale stock while preserving audit |
| ADR-021 | Bootstrap is non-destructive insert-or-merge | Accepted | Never deletes unpushed movements or outbox entries |
| ADR-022 | `(business_id, op_id)` idempotency key | Accepted | Tenant-safe replay handling |
| ADR-023 | Server-signed offline lease, clock-tamper detection, and mandatory remote wipe | Accepted | Clock rollback cannot extend grace; wipe cannot be declined |

## 7. Version and upgrade policy

- Flutter **stable** channel; upgrade deliberately, not automatically.
- Pin Dart/Python dependencies in lockfiles.
- Keep a short upgrade log in the repo once coding starts.
- Backend API is versioned (`/v1`); breaking changes require a new version or a documented migration window.
- Sync payloads carry `schema_version`; unsupported clients stop syncing and prompt an update.
- Support the current app version plus the previous one during beta, then define a formal support window before public release.

## 8. Testing stack

| Layer | Tooling | What it covers |
|---|---|---|
| Unit | `flutter_test` | Balance math, validation, conflict policy, import parsing |
| Widget | `flutter_test` | Forms, lists, empty/error states, accessibility basics |
| Integration | `integration_test` | Local DB + repositories + sync against a fake server |
| Sync simulation | Custom harness | Two clients, network toggles, crashes, clock skew |
| Backend | `pytest` + HTTP client | Auth, push/pull, idempotency, authorization, migrations |
| Contract | Shared fixtures/OpenAPI | Client and server payload compatibility |
| Performance | Flutter DevTools / benchmark tests | Startup, search, 10k product list, 100k movement queries |

## 9. CI and quality gates (when coding starts)

1. Format and lint (`dart format`, `flutter analyze`, `ruff`/`black` or equivalent).
2. Unit and widget tests on every PR.
3. Backend tests and migration check (upgrade from empty and previous schema).
4. Dependency and secret scanning.
5. Build a debug APK on main; release builds are manual and signed.
6. No merge with failing tests or new analyzer warnings.

## 10. Deliberately deferred choices

- Push notifications and background jobs platform details.
- Web admin console framework (likely React) and whether it shares the API.
- Image/attachment storage.
- Barcode/OCR libraries.
- Analytics provider (Sentry first; product analytics later).
- Multi-tenant billing and self-service onboarding.
