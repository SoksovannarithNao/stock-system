# Stock System

Working title for an **offline-first inventory and stock management mobile app**.

> **Status: Phase 1 foundation (2026-12-03).** The Flutter app scaffold, Drift
> schema v1, theme, routing, localization, secure session skeleton, tests, and CI
> exist under [`app/`](app). No product screens or sync yet.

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
| [09 — Open Questions](docs/09-open-questions.md) | Confirmed decisions, defaults, and the running decision log |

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

## Running the app

Requirements: Flutter 3.22.x (Dart 3.4) and, for device/APK work, the Android SDK.

```bash
cd app
flutter pub get

# After changing Drift tables or DAOs:
dart run build_runner build --delete-conflicting-outputs

# After changing lib/l10n/*.arb:
flutter gen-l10n

flutter run
```

Quality gates (also run in CI):

```bash
flutter analyze
flutter test
dart format --output=none --set-exit-if-changed lib test integration_test
```

Build a debug APK (no signing setup required):

```bash
cd app
flutter build apk --debug --dart-define=APP_ENV=dev
```

### Release signing

Release builds refuse to start without signing credentials; they no longer
fall back to the debug key. Create an upload keystore and a gitignored
`app/android/key.properties`:

```properties
# app/android/key.properties (never commit this file)
storeFile=../upload-keystore.jks
storePassword=change-me
keyAlias=upload
keyPassword=change-me
```

```bash
cd app
flutter build apk --release \
  --dart-define=APP_ENV=prod \
  --dart-define=API_BASE_URL=https://api.example.com
```

Gradle fails a release build when `key.properties` is missing or incomplete,
when a release build has no `APP_ENV` (defaults to `dev`) or an unknown value,
and when `APP_ENV=staging` or `prod` is combined with an empty or non-HTTPS
`API_BASE_URL`. iOS reads the same defines in a `Verify Build Config` run-script
phase and fails Release builds for the same reasons, so bad configuration is
caught at build time on both platforms instead of on a device.

### Configuration

Client configuration is compile-time only; no secrets are committed.

| Define | Default | Notes |
|---|---|---|
| `APP_ENV` | `dev` | `dev`, `staging`, or `prod` |
| `API_BASE_URL` | `http://10.0.2.2:8080` in dev | Staging/prod require an explicit HTTPS URL |
| `SENTRY_DSN` | empty | Crash reporting stays disabled until a full HTTPS DSN (`https://<key>@<host>/<project-id>`) is supplied; an invalid DSN never blocks startup |

Android blocks cleartext traffic and app-data backup. Tokens and lease data live only in Keychain/Keystore-backed storage. The dev `http://10.0.2.2:8080` value is a placeholder for the backend phase; cleartext is currently blocked, and a debug-only exception will be added when the API exists.

### First run

The app opens an on-device Drift database and seeds a provisional business
(`My Business`, `USD`, `UTC`), a default location (`Main`, code `MAIN`), and a
device ID. Phase 2 onboarding replaces the provisional business settings. All
core data is local; no network calls exist yet.

Schema v1 covers businesses, locations, categories, products, the append-only
`stock_movements` ledger, `movement_sync_status`, `stock_balances`, and local
`sync_state`. SQLite triggers reject movement updates/deletes and invalid
reason/sign combinations; partial unique indexes protect active SKU, barcode,
and location codes.

### Project layout

```text
app/
├── lib/
│   ├── app/                 # bootstrap, router, theme, providers
│   ├── core/                # config, errors, ids, quantity scale, monitoring
│   ├── data/                # Drift database, DAOs, seed, repositories
│   ├── features/            # auth skeleton, dashboard foundation screen
│   ├── l10n/                # ARB source and generated localizations
│   └── main.dart
├── test/                    # unit, database, repository, widget tests
└── integration_test/        # device-level boot test
```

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

Phase 1 foundation is scaffolded. Next: Phase 2 — the offline inventory MVP
(onboarding, catalog, stock operations, balances, dashboard, search) against the
confirmed decisions in [09 — Open Questions](docs/09-open-questions.md).

---

_Document set version: 0.3 — 2026-12-03_
