# 02 — Architecture

> Status: Draft v0.1 · 2026-12-02
> Related: [03 — Data Model](03-data-model.md), [04 — Offline Sync](04-offline-sync.md), [06 — Tech Stack](06-tech-stack.md)

## 1. Constraints

- The app must be fully usable offline, including first-run data entry after setup.
- Stock counts must never be corrupted by retries, duplicate syncs, or concurrent devices.
- The backend may be unreachable for days; local data must remain authoritative for the user's work.
- A single developer should be able to build and operate the system.
- Data must be exportable without the backend.

## 2. System context

```mermaid
flowchart LR
    U[User] --> APP[Flutter mobile app]
    APP --> LDB[(Local SQLite / Drift)]
    APP <-->|HTTPS JSON| API[FastAPI backend]
    API --> PG[(PostgreSQL)]
    APP --> FILES[CSV / JSON backup files]
    FILES --> U
```

The mobile app is the primary client. The backend is a sync and identity service, not a screen-by-screen API the UI depends on.

## 3. Component responsibilities

### 3.1 Flutter app

| Component | Responsibility |
|---|---|
| **UI layer** | Screens and widgets. Reads reactive streams from repositories. Never calls HTTP directly. |
| **State layer (Riverpod)** | Controllers/providers for session, catalog, movements, sync status, settings. |
| **Repository layer** | Domain operations. Writes domain rows and outbox entries in one local transaction. |
| **Local database (Drift)** | Source of truth for the device. Domain tables, derived balances, outbox, sync cursor, conflicts. |
| **Sync engine** | Drains outbox to the server, pulls changes, applies them transactionally, updates cursor, reports status. Runs off the UI isolate where practical. |
| **Import/export service** | Parses and validates files, performs dry runs, writes through repositories, produces error reports. |
| **Secure storage** | Access/refresh tokens, device identity secrets. |

### 3.2 Backend

| Component | Responsibility |
|---|---|
| **Auth service** | Login, refresh, logout, password reset, device registration, role claims. |
| **Sync API** | Idempotent push, incremental change feed, bootstrap snapshot, conflict results. |
| **Domain validation** | Referential integrity, version checks, movement rules (e.g., transfer pairs), role authorization. |
| **Change log** | Monotonic server sequence per business; source of pull changes. |
| **Audit log** | Append-only record of sensitive master-data and access changes. |
| **PostgreSQL** | Canonical server state, auth tables, change log, op log. |
| **Admin (later)** | Web console for users, devices, and support. Not part of MVP. |

## 4. Data flow

### 4.1 Local write (online or offline)

```mermaid
sequenceDiagram
    participant UI
    participant Repo as Repository
    participant DB as Local DB
    participant Sync as Sync engine

    UI->>Repo: record movement
    Repo->>DB: BEGIN
    Repo->>DB: insert stock_movement
    Repo->>DB: update cached balance
    Repo->>DB: insert sync_outbox row
    Repo->>DB: COMMIT
    Repo-->>UI: success (local)
    Sync->>DB: observe outbox
    Sync->>Sync: debounce, then push when online
```

The UI confirms only after the local transaction commits. Network success is not required for a write to succeed.

### 4.2 Read path

All screens read from local Drift queries exposed as streams. Server data reaches the UI only after it is applied to the local database. There is no "online-only" screen in the core app.

### 4.3 Sync cycle

```mermaid
sequenceDiagram
    participant Client
    participant API
    participant DB as Postgres

    Client->>API: POST /v1/sync/push (outbox batch)
    API->>DB: apply idempotently, bump versions, append change_log
    API-->>Client: per-op results + server_seq
    Client->>Client: mark applied ops, record conflicts
    Client->>API: GET /v1/sync/changes?cursor=N
    API-->>Client: changes, next_cursor
    Client->>Client: apply page in one transaction, advance cursor
    Client->>Client: refresh balances/UI
```

Push runs before pull so the client's own work is acknowledged first, reducing conflict surprise. Pull then brings in remote work. See [04 — Offline Sync](04-offline-sync.md) for the full protocol.

## 5. Offline-first rules

1. **Local database is the working source of truth.** The server is a durable shared copy, not a dependency for rendering.
2. **Every synced write goes through the outbox** in the same transaction as the domain change.
3. **Stock is an append-only ledger.** Movements are inserted, never updated or deleted. Corrections are new movements.
4. **Balances are derived, never synchronized as authoritative values.** They are recalculated from movements and cached for speed.
5. **The server owns sync ordering**, not device clocks. The client cursor is a server sequence.
6. **Every write carries a stable ID** generated on the device, so retries and duplicate pushes are harmless.
7. **Sync failures degrade the sync indicator, not the app.** The user can keep working.

## 6. Backend API surface (proposed)

| Method | Path | Purpose |
|---|---|---|
| `POST` | `/v1/auth/login` | Exchange credentials for tokens |
| `POST` | `/v1/auth/refresh` | Rotate refresh token |
| `POST` | `/v1/auth/logout` | Revoke current session/device |
| `POST` | `/v1/auth/password-reset` | Request/confirm reset |
| `POST` | `/v1/devices` | Register device after login |
| `GET` | `/v1/sync/bootstrap` | Full snapshot + starting cursor for new device |
| `POST` | `/v1/sync/push` | Apply a batch of outbox operations |
| `GET` | `/v1/sync/changes?cursor=&limit=` | Pull incremental changes |
| `GET` | `/v1/health` | Liveness/readiness |

Admin CRUD endpoints can be added later for a web console. The mobile app is not expected to rely on REST CRUD for core screens.

### Request/response shape (illustrative)

```json
POST /v1/sync/push
{
  "device_id": "0193f0c2-...",
  "batch_id": "0193f0d1-...",
  "operations": [
    {
      "op_id": "0193f0d2-...",
      "entity": "stock_movement",
      "entity_id": "0193f0d3-...",
      "op": "insert",
      "base_version": null,
      "client_ts": "2026-12-02T10:15:00Z",
      "payload": {
        "product_id": "0193f0a0-...",
        "location_id": "0193f0b0-...",
        "type": "receipt",
        "quantity_delta": 12000,
        "note": "Supplier delivery"
      }
    }
  ]
}
```

```json
{
  "results": [
    {
      "op_id": "0193f0d2-...",
      "status": "applied",
      "server_version": 1,
      "server_seq": 1042
    }
  ],
  "next_cursor": 1042
}
```

`status` is one of `applied`, `duplicate`, `conflict`, `rejected`, `retryable`.

## 7. Deployment topology (proposed)

```mermaid
flowchart TB
    subgraph Mobile
      A[Flutter app]
    end
    subgraph Backend host
      R[Reverse proxy / TLS]
      API[FastAPI container]
      PG[(Managed PostgreSQL)]
      R --> API --> PG
    end
    A -->|HTTPS| R
    OPS[Backups + logs + monitoring] --- PG
    OPS --- API
```

- API runs as a container behind TLS (Caddy/NGINX or platform ingress).
- PostgreSQL is managed where possible; automated backups and point-in-time recovery are required.
- Secrets are injected by the platform, never committed.
- Health checks and structured logs are mandatory before sync beta.

## 8. Failure modes and responses

| Failure | Behavior |
|---|---|
| No network | App works normally; outbox grows; sync indicator shows pending. |
| Captive portal / weak signal | Reachability check fails; sync backs off; no partial writes. |
| Server 5xx or 429 | Batch retried with exponential backoff and jitter; no local data loss. |
| Push partially applied | Server returns per-op results; client marks each op independently. |
| App killed mid-push | In-flight ops reset to pending on next start; op IDs make re-push safe. |
| Token expired offline | Read-only or grace-period behavior per policy; re-auth required when online. |
| Pull cursor expired | Client performs bootstrap/resync; local unsynced outbox is preserved and pushed first. |
| Local DB corrupted | Detect on open; offer restore from backup; never silently wipe. |
| Schema mismatch | Client stops sync, prompts update; no destructive migration without backup. |
| Duplicate movement | Rejected as duplicate by id; balance unchanged. |

## 9. Alternatives considered

| Alternative | Why not the default |
|---|---|
| Cloud-only REST app | Fails the core offline requirement and creates blocking UX. |
| Firebase/Firestore as primary store | Weak fit for relational inventory queries, ledger constraints, and exportable SQL data; vendor lock-in. |
| Sync entire database with file replication | No conflict semantics; risks corrupting stock quantities. |
| Server-authoritative writes only | Unusable offline and slow on poor networks. |
| PowerSync / ElectricSQL | Viable, but adds a service dependency; kept as a fallback if custom sync becomes a schedule risk. |

## 10. Architectural decisions pending

- Custom sync engine vs. a managed sync product (PowerSync).
- Backend stack confirmation: FastAPI/PostgreSQL vs. Supabase.
- Single-user vs. multi-user roles in v1.
- Single default location vs. multi-location UI in v1.

See [09 — Open Questions](09-open-questions.md).
