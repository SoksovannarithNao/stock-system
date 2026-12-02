# 04 — Offline Sync

> Status: Draft v0.1 · 2026-12-02
> Related: [02 — Architecture](02-architecture.md), [03 — Data Model](03-data-model.md)

## 1. Goals

1. Core work is never blocked by the network.
2. A local write survives crashes and is eventually delivered exactly once in effect.
3. Two devices editing offline converge to one consistent ledger.
4. Stock quantities are never double-counted or lost to a conflict policy.
5. Sync state is understandable: pending, syncing, offline, error, conflict.

## 2. Non-goals

- Real-time presence or live collaborative editing.
- Guaranteed background sync timing on iOS or Android.
- Peer-to-peer sync without a server.
- Automatic resolution of every master-data conflict without user visibility.

## 3. Sync model

**Direction:** bidirectional, client-initiated.

- **Push:** the client drains its local outbox to the server.
- **Pull:** the client fetches server changes after a cursor.
- **Order:** push first, then pull. This acknowledges local work before remote work is applied.
- **Scope:** one business per authenticated account. Device and user identity travel with every request.

### 3.1 What is synced

| Entity | Synced | Conflict model |
|---|---|---|
| Business settings | Yes | Master-data LWW with conflict log |
| Locations | Yes | Master-data LWW with conflict log |
| Categories | Yes | Master-data LWW with conflict log |
| Products | Yes | Master-data LWW with conflict log |
| Stock movements | Yes | Append-only; dedupe by ID; never LWW |
| Stock balances | No | Derived locally and on the server |
| Users, memberships, devices | Server-managed | Not edited through the mobile sync stream |
| Import batches | No | Local history only |

## 4. Identity and idempotency

- Every operation has a client-generated `op_id` (UUIDv7).
- Every record has a client-generated `id` (UUIDv7).
- The server stores applied `op_id`s in `sync_op_log` and returns the stored result for duplicates.
- Stock movement inserts are additionally idempotent by movement `id`.
- Re-sending a batch, or resuming after a crash, cannot double-apply an operation.

## 5. Push protocol

### 5.1 Outbox write

A repository write and its outbox row commit in one local transaction:

```text
BEGIN
  INSERT stock_movements (...)
  UPSERT stock_balances (...)
  INSERT sync_outbox (op_id, entity='stock_movement', entity_id, op='insert', payload, ...)
COMMIT
```

If the transaction fails, neither the domain change nor the outbox entry exists.

### 5.2 Batching

- Default batch: up to 500 operations or 1 MB of JSON, whichever comes first.
- Order by local row insertion order (`created_at`, then rowid).
- Send in dependency order: categories → locations → products → movements. A movement whose product has not yet synced is rejected as `retryable`, not `rejected`.
- One in-flight batch per device at a time.

### 5.3 Server apply rules

For each operation, inside a transaction:

1. Authenticate and authorize the device/user for the business.
2. If `op_id` already applied, return the stored result (`duplicate`).
3. Validate payload shape, required fields, and references.
4. Apply by entity:
   - **Movement insert:** if movement `id` exists, ensure payload is identical; return `duplicate` or `integrity_error`. Otherwise insert and append a change-log row.
   - **Master upsert:** compare `base_version` with current `version`. If equal, apply, increment `version`, append change-log row. If not, return `conflict` with the current server record.
   - **Master delete:** require `base_version`; set `deleted_at`, increment `version`, append change-log row. Referenced records are rejected with a clear error unless the business policy allows cascading archive.
5. Write the `op_id` result to `sync_op_log`.
6. Return per-op status and the highest assigned `server_seq`.

### 5.4 Response statuses

| Status | Meaning | Client action |
|---|---|---|
| `applied` | Applied successfully | Mark op synced and remove from outbox |
| `duplicate` | Already applied | Remove from outbox |
| `conflict` | Version mismatch | Store conflict, apply policy, retry resolution |
| `rejected` | Invalid or unauthorized | Move to dead letter, surface to user |
| `retryable` | Temporary condition (missing parent, server busy) | Keep pending, back off |
| `integrity_error` | Same movement ID with different content | Quarantine, alert, never overwrite |

### 5.5 Example

```json
{
  "device_id": "0193f0c2-7d10-7c3a-9e4e-2b1d4a9f0001",
  "batch_id": "0193f0d1-4b2e-7a11-8c33-5e6f7a8b0002",
  "schema_version": 1,
  "operations": [
    {
      "op_id": "0193f0d2-0c44-7d9a-b6a1-3f2e1d0c0003",
      "entity": "stock_movement",
      "entity_id": "0193f0d3-8e77-7b21-a1c4-9d8e7f6a0004",
      "op": "insert",
      "base_version": null,
      "client_ts": "2026-12-02T10:15:00Z",
      "payload": {
        "product_id": "0193f0a0-1a2b-7c3d-8e4f-5a6b7c8d0005",
        "location_id": "0193f0b0-2b3c-7d4e-9f5a-6b7c8d9e0006",
        "type": "receipt",
        "quantity_delta": 12000,
        "unit_cost_minor": 250,
        "occurred_at": "2026-12-02T10:14:30Z",
        "note": "Supplier delivery"
      }
    }
  ]
}
```

## 6. Pull protocol

### 6.1 Cursor

- `last_pull_cursor` is the highest `change_log.seq` successfully applied.
- Pull applies one page at a time (default 500 changes) in a single local transaction, then advances the cursor in the same transaction.
- If the app crashes mid-page, the transaction rolls back and the same page is fetched again. Applying changes is idempotent.

### 6.2 Apply rules

| Incoming change | Local state | Action |
|---|---|---|
| Movement insert | Missing | Insert; update cached balance |
| Movement insert | Same ID, same content | Ignore |
| Movement insert | Same ID, different content | Integrity flag; do not overwrite |
| Master upsert, server version > local | No pending edit | Apply server record |
| Master upsert, server version > local | Pending local edit | Record conflict; apply policy |
| Master upsert, server version ≤ local | Any | Ignore |
| Master delete | No pending edit | Apply tombstone |
| Master delete | Pending local edit | Conflict; server delete wins by default, local copy retained for review |
| Unknown entity/field | Any | Stop sync; prompt app update |

### 6.3 Bootstrap

A new device, a reinstall, or an expired cursor needs a snapshot:

1. Client calls `GET /v1/sync/bootstrap`.
2. Server returns a consistent snapshot plus the cursor at snapshot time.
3. Client replaces the local dataset in one transaction and stores the cursor.
4. Client pushes any preserved outbox, then pulls from the snapshot cursor.

For large datasets, bootstrap is paginated by entity/keyset, but the returned cursor must represent a single consistent snapshot boundary. If the change log cannot cover a device's cursor, the server returns `409 snapshot_required`.

### 6.4 Own changes

The server echoes a device's own changes in the feed. The client can ignore changes from its own device if the local record already matches, but must still advance the cursor. Simplicity wins: apply everything idempotently.

## 7. Conflict policy

### 7.1 Principles

- **Stock movements never conflict.** They are additive facts. Two devices can both record receipts; both facts survive.
- **Balances never conflict.** They are recomputed from facts.
- **Master data may conflict.** Resolve predictably, never silently lose the losing version.
- **Deletes are explicit.** Tombstones propagate; an edit racing a delete is surfaced.
- **Every automatic decision is auditable.** Store the conflict and the resolution.

### 7.2 Policy matrix

| Scenario | Policy |
|---|---|
| Same stock movement ID pushed twice | Dedupe; one movement |
| Different movement IDs, same product/time | Both apply; stock adds correctly |
| Product name edited on two devices | Last synced edit wins; losing value kept in conflict log |
| Product price/reorder level edited concurrently | Last synced edit wins; conflict log entry |
| Delete product on one device, edit on another | Delete wins; local edit preserved in conflict log |
| Category rename vs. product edit referencing it | Product references ID, so both apply |
| Transfer half synced, other half pending | Server accepts each movement; validates pair when both present, flags incomplete transfer |
| Negative stock after merged offline issues | Allowed if business policy permits; flagged in UI and reports |
| Clock skew beyond 5 minutes | Record conflict instead of silently applying LWW |

### 7.3 MVP vs. later

- **MVP:** last-write-wins for master data with a conflict log and a visible "review changes" screen. This is simple and sufficient because edits to master data are rare compared with movements.
- **Later:** three-way field-level merge using a stored base snapshot, with manual resolution for truly overlapping fields.

## 8. Outbox state machine

```text
pending ──push──► in_flight ──applied/duplicate──► removed
   ▲                  │
   │                  ├──retryable/network──► pending (backoff)
   │                  ├──conflict──────────► conflict → resolution
   │                  └──rejected──────────► dead_letter
   └────────startup recovery──────────────────┘
```

- On app start, any `in_flight` rows are reset to `pending`. Idempotency makes replay safe.
- Retries use exponential backoff with jitter: 2 s, 10 s, 30 s, 2 min, 10 min, 30 min, capped.
- After 8 failed attempts, the operation moves to `dead_letter` and the sync screen offers manual retry/export.
- Dead-lettered operations never silently disappear; the user can inspect the error.

## 9. Sync triggers

| Trigger | Behavior |
|---|---|
| App launch / foreground | Sync after session validation |
| Successful login | Bootstrap or pull, then push |
| Connectivity regained | Reachability check, then sync |
| After a local write | Debounced 3–5 s |
| Manual refresh / pull-to-refresh | Immediate |
| Periodic background (Android) | Best effort via WorkManager; not a guarantee |
| iOS background | Opportunistic via BGTaskScheduler; foreground sync is the primary path |

`connectivity_plus` reports interface state, not internet reachability. The app performs a lightweight reachability check (health endpoint or sync request timeout) before declaring itself online.

## 10. Offline authentication

- First login requires the network. Tokens are stored in `flutter_secure_storage`.
- Access tokens are short-lived (e.g. 15 min); refresh tokens rotate and are long-lived.
- Offline grace: a previously authenticated user may continue working for a configurable period (recommended 14 days since last successful refresh). After that, the app becomes read-only until the user re-authenticates.
- The server re-authorizes every push. If a role was revoked while the device was offline, the affected operations are rejected and surfaced; the local data remains visible.
- Device revocation: on the next successful contact, the server rejects the refresh and instructs the app to sign out. Remote wipe is opt-in and must be visibly confirmed on the device before deleting local data.

## 11. Multi-device scenarios

### Scenario A — Two receipts, both offline

Device A records +10; Device B records +5 for the same product/location. Both movements have unique IDs. On sync, both insert. Final balance = starting + 15. No conflict.

### Scenario B — Concurrent product rename

Device A renames "Blue pen" to "Blue ballpoint"; Device B renames it to "Pen, blue". Both edit from version 3. A syncs first and wins (version 4). B receives a conflict; its value is stored in the conflict log and can be reviewed. The product remains version 4.

### Scenario C — Delete vs. edit

Device A deletes a product; Device B edits its price. Delete applies first. B's edit is rejected as a conflict; the local product is preserved in the conflict record. The UI explains that the product was deleted elsewhere.

### Scenario D — Long offline backlog

A device accumulates 2,000 movements over a week. It pushes in batches of 500, pulls pages after each push, and shows progress. If interrupted, it resumes without duplicates.

### Scenario E — Expired cursor

A device has been offline longer than the change-log retention. The server returns `snapshot_required`; the device pushes its outbox first, then bootstraps and continues. Local pending work is never discarded by bootstrap.

## 12. Edge cases and handling

| Edge case | Handling |
|---|---|
| App killed during push | Ops reset to pending; server dedupes by `op_id` |
| Push response lost | Retry returns `duplicate` with the original result |
| Partial batch failure | Per-op results; successes removed, failures retried |
| Server clock ahead/behind | Server sequence drives ordering; client timestamps used only for business time and conflict policy |
| Device clock wildly wrong | Flag skew; surface conflicts instead of silent LWW |
| Token expires mid-batch | Stop, refresh, retry batch; op IDs preserve idempotency |
| Server rate-limits | Honor `Retry-After`; exponential backoff |
| Local storage full | Detect write failure; prompt cleanup/export; never lose the outbox |
| Duplicate import opening stock | Import batch fingerprint and deterministic movement IDs prevent duplicates |
| Referenced product missing on server | `retryable`; pull parent, then retry |
| Deleted referenced record | Reject with actionable error; preserve local record for review |
| Schema version newer than app | Stop sync, prompt update; do not mutate unknown fields |
| Database corruption | Open-time integrity check; restore from backup; export outbox if readable |

## 13. Security considerations

- TLS 1.2+ for all sync traffic; no cleartext fallback.
- Bearer tokens only in secure storage; never in logs, crash reports, or backups.
- Server derives `business_id` and `user_id` from the token, not the request body.
- Push payloads are untrusted: validate shape, length, enum values, numeric ranges, and references.
- Rate-limit push and auth endpoints per user/device/IP.
- Log operation IDs and statuses, not full payloads containing business data, unless debug logging is explicitly enabled and redacted.
- Remote wipe and device revocation require an authenticated owner action.

## 14. Sync testing plan

| Test | Purpose |
|---|---|
| Push same batch twice | Idempotency |
| Crash after server apply, before local ack | Safe replay |
| Two devices, interleaved offline edits | Convergence |
| Concurrent master-data edit | Conflict log and LWW |
| Delete vs. edit | Delete policy |
| 10k queued operations | Batching, backoff, memory |
| Clock skew −1 day / +1 day | Conflict handling |
| Token expiry mid-sync | Refresh and resume |
| Cursor expiry | Snapshot recovery without outbox loss |
| Migration + pending outbox | Data preservation across app upgrade |
| Network flap every few seconds | No duplicate or lost operations |
| Server 500/429/timeout | Backoff, no data loss |

Property test for the ledger: for any interleaving of valid movements from multiple devices, the final balance equals the sum of all movement deltas.

## 15. Metrics

- Pending operation count and age.
- Sync duration per batch (p50/p95).
- Retry count and dead-letter count.
- Conflict count by entity.
- Bootstrap duration.
- Sync failure reasons.

These are local diagnostics in MVP; server-side aggregation comes with monitoring in a later phase.
