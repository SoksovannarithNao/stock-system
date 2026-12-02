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
| **Local database (Drift)** | Working copy for the device. Domain tables, immutable movements, `movement_sync_status`, derived balances, outbox, sync cursor, conflicts, and local audit events. |
| **Sync engine** | Drains outbox to the server, pulls changes, applies them transactionally, updates cursor, reports status. Runs off the UI isolate where practical. |
| **Import/export service** | Parses and validates files, performs dry runs, writes through repositories, produces error reports. |
| **Secure storage** | Access/refresh tokens, device identity secrets. |

### 3.2 Backend

| Component | Responsibility |
|---|---|
| **Auth service** | Login, refresh, logout, password reset, device registration, role claims. |
| **Sync API** | Idempotent push, incremental change feed, bootstrap snapshot, conflict results. |
| **Domain validation** | Referential integrity, version checks, movement validity, role authorization, approval rules; business-rule problems become flags. |
| **Change log** | Monotonic server sequence per business; source of pull changes. |
| **Audit log** | Append-only record covering the fixed FR-X2 list, including auth, master data, roles, devices, movement decisions, imports, exports, and restores. |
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
    Repo->>DB: insert stock_movement + content_hash
    Repo->>DB: insert movement_sync_status (pending)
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
    Client->>Client: remove applied ops, merge server metadata into movement_sync_status, record conflicts and rejections
    Client->>API: GET /v1/sync/changes?cursor=N
    API-->>Client: changes, next_cursor
    Client->>Client: apply page in one transaction, advance cursor
    Client->>Client: refresh balances/UI
```

Push runs before pull so the client's own work is acknowledged first, reducing conflict surprise. Pull then brings in remote work. Sync order is fixed: bootstrap if needed, push oldest-first with parents before children, pull ascending by `server_seq`, then push again if the pull unblocked a retryable operation. See [00 — Firm Rules](00-firm-rules.md) and [04 — Offline Sync](04-offline-sync.md).

## 5. Offline-first rules

1. **Local database is the working source of truth.** The server is a durable shared copy, not a dependency for rendering.
2. **Every synced write goes through the outbox** in the same transaction as the domain change.
3. **Stock is an append-only ledger.** Movements are inserted, never updated or deleted. Corrections are new movements. Server acknowledgment metadata goes into `movement_sync_status`, never into the movement row.
4. **Balances are derived, never synchronized as authoritative values.** They are recalculated from movements and cached for speed. Rejected and integrity-error movements are excluded.
5. **The server owns sync ordering**, not device clocks. The client cursor is a server sequence.
6. **Every write carries a stable ID** generated on the device, so retries and duplicate pushes are harmless. Idempotency is scoped by `(business_id, op_id)`.
7. **Sync failures degrade the sync indicator, not the app.** The user can keep working.
8. **The server always accepts real movements and flags problems.** Negative stock, clock skew, incomplete transfers, and suspicious patterns are flags, not rejections. Only invalid or unauthorized operations are rejected, and a rejected movement is excluded locally from balances while its evidence remains.
9. **The server records identity and time.** Actor, device, and authoritative timestamps come from the authenticated session and server clock. `occurred_at` is business time only.
10. **One edit rule and one sync order.** Master data is server-order last-write-wins with a conflict log; stale edits and duplicate codes are explicitly flagged. Movements are append-only facts. Sync follows the fixed order in [00 — Firm Rules](00-firm-rules.md). Bootstrap is non-destructive.

## 6. Backend API surface (proposed)

| Method | Path | Purpose |
|---|---|---|
| `POST` | `/v1/auth/login` | Exchange credentials for tokens |
| `POST` | `/v1/auth/refresh` | Rotate refresh token |
| `POST` | `/v1/auth/logout` | Revoke current session/device |
| `POST` | `/v1/auth/password-reset` | Request/confirm reset |
| `POST` | `/v1/devices` | Register device after login |
| `POST` | `/v1/devices/{id}/revoke` | Revoke a device |
| `POST` | `/v1/devices/{id}/wipe` | Queue a mandatory remote wipe |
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
      "client_created_at": "2026-12-02T10:15:00Z",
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
      "server_version": null,
      "server_seq": 1042,
      "recorded_by": "0193f0aa-...",
      "recorded_at": "2026-12-02T10:15:03Z",
      "flags": []
    }
  ],
  "next_cursor": 1042
}
```

`status` is one of `applied`, `duplicate`, `conflict`, `rejected`, `retryable`, `integrity_error`.

- `applied` may carry `flags` for business-rule problems (for example, `negative_balance`, `clock_skew`, `transfer_incomplete`, `approval_required`). A flagged movement is still persisted.
- For master-data edits, `applied` may also carry `previous`, `conflict_id`, and `stale_edit: true` when the server applied an edit over a stale base version.
- `conflict` is used for lifecycle conflicts such as editing a tombstoned record, not for ordinary version races.
- `rejected` means the operation was not a real movement/edit. The client marks a local movement rejected and excludes it from balances.
- `recorded_by` and `recorded_at` are server-derived; any client-supplied actor or timestamp is ignored. They are stored locally in `movement_sync_status`, not in the movement row.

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
| Pull cursor expired | Client performs non-destructive bootstrap; local unsynced outbox is preserved and pushed first. |
| Local DB corrupted | Detect on open; offer authenticated backup restore; never silently wipe. Restore quarantines the old outbox and forces a snapshot before pushing. |
| Schema mismatch | Client stops sync, prompts update; no destructive migration without backup. |
| Duplicate movement | Recognized as a duplicate by id and `content_hash`; balance unchanged. |
| Negative stock after offline merge | Movement accepted; `negative_balance` flag recorded and shown. |
| Clock skew / future-dated movement | Movement accepted; `clock_skew` flag recorded and shown. |
| Incomplete transfer pair | Accepted halves retained; `transfer_incomplete` flag raised until matched. |
| Server rejects a queued movement | Local status `rejected`; excluded from balance and stock value; evidence retained in issues view. |
| Offline duplicate SKU/barcode | Both products accepted; later one gets `code_conflict` and a provisional code; movements still apply by product ID. |
| Stale master-data edit | Applied in server order with `stale_edit` conflict; shown in review, never silent. |
| Device clock rolled back during grace | App becomes read-only; online re-auth required; lease is not extended. |
| Remote wipe received | Mandatory execution; no user veto; app locks out sync until wipe confirms. |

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
- Single default location vs. multi-location UI in v1.

Confirmed: per-person accounts with server-enforced roles are required in v1, and the four binding rules in [00 — Firm Rules](00-firm-rules.md) are fixed.

See [09 — Open Questions](09-open-questions.md).
