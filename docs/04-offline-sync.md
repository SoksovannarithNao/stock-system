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
- **Order:** fixed and non-negotiable: bootstrap if needed → push oldest-first with parents before children → pull ascending by `server_seq` → push again if the pull unblocked a retryable operation. Push always precedes pull.
- **Scope:** one business per authenticated account. Each person has their own account; device and user identity travel with every request and are verified by the server.

### 3.1 What is synced

| Entity | Synced | Conflict model |
|---|---|---|
| Business settings | Yes | Server-order LWW with conflict log |
| Locations | Yes | Server-order LWW with conflict log |
| Categories | Yes | Server-order LWW with conflict log |
| Products | Yes | Server-order LWW with conflict log |
| Stock movements | Yes | Append-only; dedupe by ID; never LWW; accepted and flagged |
| Stock balances | No | Derived locally and on the server |
| Users, memberships, devices | Server-managed | Not edited through the mobile sync stream |
| Import batches | No | Local history only |

## 4. Identity and idempotency

- Every operation has a client-generated `op_id` (UUIDv7). Idempotency is scoped to `(business_id, op_id)`: the same ID in another business is a different operation.
- Every record has a client-generated `id` (UUIDv7).
- The server stores applied operations in `sync_op_log` keyed by `(business_id, op_id)` and returns the stored result for an exact duplicate. The same `op_id` with a different device or payload hash is an `integrity_error`.
- Stock movement inserts are additionally idempotent by movement `id` and `content_hash`. Server acknowledgment metadata is not part of the hash.
- Re-sending a batch, or resuming after a crash, cannot double-apply an operation.
- The server derives `recorded_by`, `device_id`, and the authoritative timestamps from the session and server clock. Client-supplied actor or timestamp fields are ignored for authority.
- The server verifies the submitted device against the authenticated device. A mismatch is rejected as unauthorized, not accepted as a different device.
- Server metadata returned by push or pull is written to the local `movement_sync_status` row. It is never written into the immutable movement row.

## 5. Push protocol

### 5.1 Outbox write

A repository write and its outbox row commit in one local transaction:

```text
BEGIN
  INSERT stock_movements (..., content_hash)
  INSERT movement_sync_status (movement_id, state='pending')
  UPSERT stock_balances (...)
  INSERT sync_outbox (op_id, entity='stock_movement', entity_id, op='insert', payload, payload_hash, ...)
COMMIT
```

The movement row is complete and immutable at this point. Its actor, device, server time, and sequence are unknown until the server acknowledges it; they go into `movement_sync_status` later. The local UI may show the signed-in user and local time as provisional, clearly marked as pending.

If the transaction fails, neither the domain change nor the outbox entry exists.

### 5.2 Batching

- Default batch: up to 500 operations or 1 MB of JSON, whichever comes first.
- Order by local row insertion order (`created_at`, then rowid), except that a parent record is always sent before a child that references it: categories → locations → products → movements.
- A movement whose product has not yet reached the server is `retryable`, not `rejected`. Pull the missing parent, then retry in the next push.
- One in-flight batch per device at a time. No parallel sync cycles.

### 5.3 Server apply rules

For each operation, inside a transaction:

1. Authenticate and authorize the device/user for the business; verify the device belongs to the session.
2. If `(business_id, op_id)` already applied, require the same device and payload hash, then return the stored result (`duplicate`). A mismatch is `integrity_error`.
3. Validate payload shape, required fields, references, role permissions, and movement reason/approval rules.
4. Apply by entity:
   - **Movement insert:** if movement `id` exists, compare `content_hash`; return `duplicate` when equal, `integrity_error` when not. Otherwise insert it. A structurally valid, authorized movement is **always accepted**, even if the resulting balance is negative, the transfer pair is incomplete, the timestamp is skewed, the product is archived, or a high-risk adjustment is pending approval. Persist issues as `movement_flags`, create `movement_approvals` when needed, append a change-log row, and return the flags. Reject only movements that are not real: unauthenticated/unauthorized, malformed, unknown product/location, wrong sign, missing adjustment/issue reason, or a reused ID with different content. A rejected movement is not inserted on the server and the client marks its local movement rejected.
   - **Master upsert:** apply in server acceptance order. If `base_version` differs from current `version`, create a `stale_edit` row in `conflict_log` with the previous value, then apply the edit and increment `version`. Return `applied` with `previous`, `conflict_id`, and `stale_edit: true` so the client must show the conflict. Never apply a stale edit silently.
   - **Product code collision:** accept the later product with a `code_conflict` row, retain the requested code, assign a provisional unique SKU/clear the conflicting barcode, and return the changed record. Never reject the product or its movements for this collision.
   - **Master delete:** set `deleted_at`, increment `version`, append a change-log row. An edit that arrives after the tombstone is a conflict and is not applied; the local copy is retained for review until an explicit restore.
5. Record `recorded_by`, verified `device_id`, and all authoritative timestamps from the server session/clock. Never copy them from the payload.
6. Write the operation result to `sync_op_log` under `(business_id, op_id)`.
7. Return per-op status, flags/conflict/approval metadata, and the highest assigned `server_seq`.

### 5.4 Response statuses

| Status | Meaning | Client action |
|---|---|---|
| `applied` | Applied successfully; may include `flags`, `previous`/`conflict_id`, `stale_edit`, or approval state | Mark op synced; move server metadata into `movement_sync_status`; show flags/conflict |
| `duplicate` | Already applied with the same content | Remove from outbox; merge acknowledgment metadata if needed |
| `conflict` | Lifecycle conflict, e.g. editing a tombstoned record | Store conflict, keep local copy for review; do not overwrite |
| `rejected` | Invalid or unauthorized; not a real movement/edit | Move to dead letter; mark local movement rejected, exclude it from balances, and surface it in the issues view |
| `retryable` | Temporary condition (missing parent, server busy) | Keep pending, back off, retry after pull |
| `integrity_error` | Same movement ID or op ID with different content | Quarantine; mark the local movement `integrity_error`, exclude it from balances, never overwrite |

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
      "client_created_at": "2026-12-02T10:15:00Z",
      "payload": {
        "product_id": "0193f0a0-1a2b-7c3d-8e4f-5a6b7c8d0005",
        "location_id": "0193f0b0-2b3c-7d4e-9f5a-6b7c8d9e0006",
        "type": "adjustment_out",
        "quantity_delta": -12000,
        "reason_code": "damaged",
        "occurred_at": "2026-12-02T10:14:30Z",
        "note": "Water damage"
      }
    }
  ]
}
```

```json
{
  "results": [
    {
      "op_id": "0193f0d2-0c44-7d9a-b6a1-3f2e1d0c0003",
      "status": "applied",
      "server_version": null,
      "server_seq": 1042,
      "recorded_by": "0193f0aa-2c44-7d9a-b6a1-3f2e1d0c0009",
      "recorded_at": "2026-12-02T10:15:03Z",
      "flags": [
        {
          "code": "negative_balance",
          "severity": "warning",
          "detail": { "resulting_balance": -2500 }
        }
      ]
    }
  ],
  "next_cursor": 1042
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
| Movement insert | Missing | Insert immutable row; insert `movement_sync_status` with server metadata; update cached balance; store any flags |
| Movement insert | Same ID, same `content_hash` | No-op on the movement row; merge server metadata into `movement_sync_status`; store flags |
| Movement insert | Same ID, different `content_hash` | Mark local status `integrity_error`; exclude from balance; alert; never overwrite |
| Movement rejection | Pending local movement | Mark status `rejected`; exclude from balance; keep evidence; surface rejection |
| Master upsert, server version > local | No pending edit | Apply server record |
| Master upsert, server version > local | Pending local edit | Keep the pending edit, record the server value in the conflict log, and push the pending edit first. If it is accepted, it wins by server order and a `stale_edit` row records the overwritten value; if rejected, apply the server value. |
| Master upsert, server version ≤ local | Any | Ignore |
| Master delete | No pending edit | Apply tombstone |
| Master delete | Pending local edit | Conflict; delete wins. Keep the local copy in the conflict log for review; an edit after a tombstone is never applied. |
| Product with `code_conflict` | Any | Apply the server-assigned provisional code; show the conflict and require rename/merge; do not alter movement history |
| Unknown entity/field | Any | Stop sync; prompt app update |

### 6.3 Bootstrap

A new device, a reinstall, or an expired cursor needs a snapshot:

1. Client calls `GET /v1/sync/bootstrap`.
2. Server returns a consistent snapshot plus the cursor at snapshot time.
3. Client applies the snapshot as an **insert-or-merge**, never as a truncate-and-replace. Existing `stock_movements` rows are never deleted, including unpushed ones. Missing movements are inserted. Existing movements with the same `content_hash` get their `movement_sync_status` metadata merged; a hash mismatch becomes `integrity_error`.
4. For master data, a snapshot record replaces a local row only when there is no pending outbox operation for it. If a pending edit exists, keep the local row, record the server value in `conflicts`, and let the subsequent push decide the winner under server-order LWW.
5. The cursor advances only after the entire snapshot is applied. The local outbox is preserved throughout.
6. Client immediately pushes the preserved outbox, then pulls from the snapshot cursor. No pending local work is discarded and no ledger trigger has to be bypassed.

A bootstrap is not a database reset. If the local database is corrupt, the app offers a validated backup restore instead.

For large datasets, bootstrap is paginated by entity/keyset, but the returned cursor must represent a single consistent snapshot boundary. If the change log cannot cover a device's cursor, the server returns `409 snapshot_required`.

### 6.4 Own changes

The server echoes a device's own changes in the feed. The client can ignore changes from its own device if the local record already matches, but must still advance the cursor. Simplicity wins: apply everything idempotently.

## 7. Conflict policy

### 7.1 Principles

- **Stock movements never conflict.** They are additive facts. Two devices can both record receipts; both facts survive. Real movements are accepted and flagged, never rejected for business conditions.
- **Balances never conflict.** They are recomputed from facts.
- **One edit rule.** Master data is server-order last-write-wins: the newest edit the server accepts wins, regardless of phone clocks. The previous value is retained in the conflict log.
- **A stale edit is never silent.** If `base_version` is behind the server, the edit still wins in server order but creates a `stale_edit` conflict, returns `stale_edit: true`, and appears in the review screen.
- **Unique business codes do not reject stock.** Offline duplicate SKUs/barcodes are accepted with a `code_conflict`; the later record gets a provisional unique code. Movements keep working by product ID.
- **Deletes are terminal until restored.** Tombstones propagate; an edit racing a delete is surfaced and not applied.
- **Rejected movements do not count.** A server rejection marks the local movement rejected and removes it from balances and stock value; the evidence remains in the issues view.
- **Every automatic decision is auditable.** Store the conflict, the previous value, the winning value, and the server sequence.

### 7.2 Policy matrix

| Scenario | Policy |
|---|---|
| Same stock movement ID pushed twice | Dedupe; one movement |
| Different movement IDs, same product/time | Both apply; stock adds correctly |
| Product name edited on two devices | Last server-accepted edit wins; previous value kept in conflict log |
| Product price/reorder level edited concurrently | Last server-accepted edit wins; conflict log entry |
| Long-offline edit based on an old version | Applied in server order, but creates a `stale_edit` conflict and requires review |
| Same SKU/barcode created offline on two devices | Both products accepted; later one gets `code_conflict` and a provisional unique code; no stock rejection |
| Delete product on one device, edit on another | Delete wins; edit is rejected as a lifecycle conflict and retained for review |
| Category rename vs. product edit referencing it | Product references ID, so both apply |
| Transfer half synced, other half pending | Both accepted; incomplete pair flagged until matched |
| Negative stock after merged offline issues | Accepted and flagged (`negative_balance`); client policy may warn or block before submission |
| Clock skew beyond 5 minutes | Accepted and flagged (`clock_skew`); it does not decide the edit winner |
| Adjustment or manual issue without a reason | Rejected as invalid, not a real movement |
| High-risk adjustment | Accepted and counted; `approval_required`; owner/admin approval recorded separately |
| Server rejects a movement (revoked device/user, missing product) | Local status `rejected`; excluded from balances; retained in issues and audit |
| Bootstrap with unpushed movements | Insert-or-merge; no truncation; unpushed rows and outbox survive |

### 7.3 MVP vs. later

- **MVP:** server-order LWW for master data with a conflict log and a visible "review changes" screen. This is the one firm rule; it does not change later.
- **Later:** richer conflict review and optional field-level suggestions. The server-order LWW winner rule remains the authority.

## 8. Outbox state machine

```text
pending ──push──► in_flight ──applied/duplicate──► removed
   ▲                  │
   │                  ├──retryable/network──► pending (backoff)
   │                  ├──conflict──────────► conflict → resolution
   │                  ├──rejected──────────► dead_letter + movement status rejected
   │                  └──integrity_error───► dead_letter + movement status integrity_error
   └────────startup recovery──────────────────┘
```

- `conflict` is only for lifecycle conflicts (for example, editing a tombstoned record), not for ordinary master-data races. A master-data race is `applied` with a conflict-log entry; a stale race additionally sets `stale_edit`.
- Business-rule problems on movements are flags, not an outbox state. A flagged movement is applied and removed from the outbox.
- A `rejected` movement is moved to `dead_letter`, but its local movement remains and `movement_sync_status` becomes `rejected`. The balance is recalculated in the same transaction, excluding it. It stays visible in the issues view and export; it is never silently deleted.
- On app start, any `in_flight` rows are reset to `pending`. Idempotency makes replay safe.
- Retries use exponential backoff with jitter: 2 s, 10 s, 30 s, 2 min, 10 min, 30 min, capped.
- After 8 failed attempts, the operation moves to `dead_letter` and the sync screen offers manual retry/export.
- Dead-lettered operations never silently disappear; the user can inspect the error.

## 9. Sync triggers

| Trigger | Behavior |
|---|---|
| App launch / foreground | Sync after session validation |
| Successful login | Bootstrap if needed, then push, then pull (fixed order) |
| Connectivity regained | Reachability check, then sync |
| After a local write | Debounced 3–5 s |
| Manual refresh / pull-to-refresh | Immediate |
| Periodic background (Android) | Best effort via WorkManager; not a guarantee |
| iOS background | Opportunistic via BGTaskScheduler; foreground sync is the primary path |

`connectivity_plus` reports interface state, not internet reachability. The app performs a lightweight reachability check (health endpoint or sync request timeout) before declaring itself online.

## 10. Offline authentication

- First login requires the network. Tokens are stored in `flutter_secure_storage`.
- Each person signs in with their own account. Shared logins are not allowed; a device is registered to the signed-in person.
- Access tokens are short-lived (e.g. 15 min); refresh tokens rotate and are long-lived.
- Offline grace: the server issues a signed `offline_lease` on every successful login or refresh. It contains the user, device, `last_server_time`, and `grace_expires_at` (recommended 14 days). The app stores it in secure storage and computes remaining grace from that lease, not from an editable local timestamp.
- Clock-tamper handling: the app also stores `last_server_time`, `last_monotonic_elapsed`, and `boot_id`. If the wall clock moves backwards relative to `last_server_time` or the stored wall-clock checkpoint, or the monotonic elapsed time exceeds the lease, the app immediately becomes read-only and requires online re-authentication. Winding the phone clock back cannot extend the lease. A rooted or deliberately falsified device remains a documented residual risk.
- The server re-authorizes every push. If a role was revoked while the device was offline, the affected operations are rejected and surfaced; their local movements are marked rejected and excluded from balances while the rest of the local data remains visible.
- Device revocation: on the next successful contact, the server rejects the refresh and instructs the app to sign out. A remote wipe command is **mandatory** once received: the user cannot decline or postpone it. The app wipes local business data, credentials, and encryption keys, then confirms to the server. If the device is offline, it remains locked out of sync until it can receive and execute the wipe; revocation already blocks all pushes.

## 11. Multi-device scenarios

### Scenario A — Two receipts, both offline

Device A records +10; Device B records +5 for the same product/location. Both movements have unique IDs. On sync, both insert. Final balance = starting + 15. No conflict. If either makes the balance negative, both are still accepted and the movement is flagged.

### Scenario B — Concurrent product rename

Device A renames "Blue pen" to "Blue ballpoint"; Device B renames it to "Pen, blue". Both edit from version 3. A syncs first (version 4). B syncs later (version 5) and wins under server-order LWW. A's value is retained in the conflict log and can be reviewed. The product ends as "Pen, blue" because that edit was accepted last, not because of a phone clock.

### Scenario C — Delete vs. edit

Device A deletes a product; Device B edits its price. Delete applies first. B's edit arrives after the tombstone and is rejected as a lifecycle conflict; the local product is preserved in the conflict record. The UI explains that the product was deleted elsewhere. Only an explicit restore creates a live record again.

### Scenario D — Long offline backlog

A device accumulates 2,000 movements over a week. It pushes oldest-first in batches of 500, pulls pages after each push, and shows progress. If interrupted, it resumes without duplicates and without reordering.

### Scenario E — Expired cursor

A device has been offline longer than the change-log retention. The server returns `snapshot_required`. The device preserves its outbox, bootstraps (the first step in the fixed order), then immediately pushes the preserved outbox and pulls from the snapshot cursor. Local pending work is never discarded.

### Scenario F — Negative stock after offline merge

Two devices each issue stock while offline. Neither knows the other's issue. On sync, both movements are accepted. The resulting balance is negative and the latest movement carries a `negative_balance` flag. The app surfaces the flag; it does not delete or reject either movement.

### Scenario G — Server rejects a queued movement

A device was revoked, or a product was hard-deleted on the server, while a movement was queued. The push returns `rejected`. The app moves the outbox entry to dead letter, marks `movement_sync_status` rejected, and recalculates the balance without it in the same transaction. The movement remains visible in the issues view and audit export; it no longer affects stock. The user can record a corrected movement under a valid product/account.

### Scenario H — Duplicate SKU created offline

Two devices create different products with SKU `PEN-BLUE`. The first product accepted by the server keeps the code. The second is accepted with a `code_conflict`, its original SKU retained as `requested_sku`, and a provisional unique SKU such as `PEN-BLUE--7f3a1c2d`. Its movements are accepted by product ID. The owner/admin sees the conflict and renames or merges the products; no stock or history is lost.

### Scenario I — Bootstrap with unpushed work

A device has 300 unpushed movements and an expired cursor. Bootstrap inserts missing server records, merges metadata for matching movement IDs, preserves the 300 local movements and outbox entries, and leaves pending master-data edits in place. After the snapshot, the device pushes oldest-first and then pulls. No trigger is bypassed and no local movement is deleted.

### Scenario J — Phone clock rolled back

A device's offline lease expires in four days. The user winds the phone clock back two weeks. The app detects that the wall clock is behind the stored server-time checkpoint, marks `clock_tamper_detected`, becomes read-only immediately, and requires online re-authentication. The lease is not extended.

## 12. Edge cases and handling

| Edge case | Handling |
|---|---|
| App killed during push | Ops reset to pending; server dedupes by `op_id` |
| Push response lost | Retry returns `duplicate` with the original result |
| Partial batch failure | Per-op results; successes removed, failures retried |
| Server clock ahead/behind | Server sequence drives ordering; client timestamps are business-time only |
| Device clock wildly wrong | Movement accepted and flagged `clock_skew`; it never decides an edit winner |
| Token expires mid-batch | Stop, refresh, retry batch; op IDs preserve idempotency |
| Server rate-limits | Honor `Retry-After`; exponential backoff |
| Local storage full | Detect write failure; prompt cleanup/export; never lose the outbox |
| Duplicate import opening stock | One deterministic opening movement per product/location; re-import skips existing openings |
| Referenced product missing on server | `retryable`; pull parent, then retry |
| Deleted referenced record | `rejected`; mark local movement rejected, exclude from balance, preserve evidence |
| Revoked user or device | Pushes rejected; queued movements marked rejected and excluded; local data remains until wipe |
| Duplicate SKU/barcode created offline | Accept both with `code_conflict`; later record gets a provisional unique code |
| Bootstrap with pending outbox | Insert-or-merge; never truncate; preserve pending rows and movements |
| `op_id` reused in another business | Different operation; scoped key is `(business_id, op_id)` |
| `op_id` reused in same business with different payload/device | `integrity_error`; do not replay the stored result |
| Stale master-data edit | Applied in server order with `stale_edit` conflict and client review |
| Phone clock rolled back during offline grace | Detect against server-time checkpoint; become read-only; require online auth |
| Remote wipe command received | Mandatory execution; no user decline; app locks until wipe confirms |
| Schema version newer than app | Stop sync, prompt update; do not mutate unknown fields |
| Database corruption | Open-time integrity check; restore from authenticated backup; export outbox if readable |

## 13. Security considerations

- TLS 1.2+ for all sync traffic; no cleartext fallback.
- Bearer tokens only in secure storage; never in logs, crash reports, or backups.
- Server derives `business_id`, `user_id`, `created_by`, `updated_by`, and authoritative timestamps from the session and server clock, not the request body.
- Server verifies `device_id` against the authenticated device; a claimed device is never trusted.
- Push payloads are untrusted: validate shape, length, enum values, numeric ranges, references, and adjustment reason codes.
- Rate-limit push and auth endpoints per user/device/IP.
- Log operation IDs and statuses, not full payloads containing business data, unless debug logging is explicitly enabled and redacted.
- Remote wipe and device revocation require an authenticated owner/admin action. A received wipe command is mandatory and cannot be declined on the device.
- Backups are authenticated and encrypted; a plain checksum is not accepted as proof of authenticity. Restore never pushes historical movements as new edits.

## 14. Sync testing plan

| Test | Purpose |
|---|---|
| Push same batch twice | Idempotency |
| Crash after server apply, before local ack | Safe replay |
| Two devices, interleaved offline edits | Convergence |
| Concurrent master-data edit | Server-order LWW and conflict log |
| Delete vs. edit | Tombstone policy |
| Negative balance from merged offline issues | Accepted and flagged, never rejected |
| Incomplete transfer | Accepted and flagged until matched |
| Adjustment or manual issue without a reason | Rejected as invalid |
| High-risk adjustment without approval | Accepted and flagged; approval required; staff cannot self-approve |
| Actor/device spoof attempt | Ignored/rejected; server records the authenticated identity |
| Server-rejected movement | Marked rejected; excluded from balance; visible in issues |
| Duplicate SKU/barcode from two offline devices | Both products accepted; code conflict flagged; no movement rejected |
| 10k queued operations | Batching, backoff, memory |
| Clock skew −1 day / +1 day | Accepted and flagged; no effect on edit winner |
| Offline-lease clock rollback | Read-only; online re-auth required |
| Remote wipe received | Mandatory execution; no decline path |
| Reused `op_id` across businesses | Independent operations under composite key |
| Token expiry mid-sync | Refresh and resume |
| Cursor expiry | Snapshot recovery without outbox loss or ledger deletion |
| Migration + pending outbox | Data preservation across app upgrade |
| Network flap every few seconds | No duplicate or lost operations |
| Server 500/429/timeout | Backoff, no data loss |

Property test for the ledger: for any interleaving of valid movements from multiple devices, the final balance equals the sum of all movement deltas.

## 15. Metrics

- Pending operation count and age.
- Sync duration per batch (p50/p95).
- Retry count and dead-letter count.
- Conflict count by entity.
- Flag count and severity by code (especially `negative_balance`, `clock_skew`, `transfer_incomplete`).
- Bootstrap duration.
- Sync failure reasons.

These are local diagnostics in MVP; server-side aggregation comes with monitoring in a later phase.
