# 00 — Firm Rules (Binding)

> Status: **Binding** · 2026-12-02
> These rules are non-negotiable for v1. If another document conflicts with this file, **this file wins** and the other document must be corrected.

## R1 — The server always accepts real stock movements and flags problems

The server is the durable ledger, not a business-rules gate that can refuse reality.

A movement is **real** when all of the following are true:

- The request is authenticated and the user/device is authorized for the business.
- The payload is structurally valid: required fields, correct types, known movement type, non-zero quantity, correct sign for that type, values within bounds.
- `product_id` and `location_id` exist in the same business.
- The movement `id` is new, or it is an exact duplicate of an existing movement (same ID and same content).
- If the type is an adjustment or a manual issue, a valid `reason_code` is present for that type.
- The device is registered and not revoked.

For every real movement, the server **inserts it** and records any problems as **flags**. It does **not** reject the movement because of business conditions. Conditions that are accepted and flagged include:

- The resulting balance becomes negative.
- `occurred_at` is in the future or far in the past, or the device clock is skewed.
- A transfer has only one half synced, or its two halves do not match yet.
- The quantity is unusually large or the pattern looks like a duplicate (but the ID is distinct).
- The product is archived.
- The movement arrives long after it occurred.
- The movement creates an unusually large balance change.

Flags are durable, queryable records. They have a code, severity, detail, creation time, and optional resolver/time. The UI shows them on the movement and in a sync/issues view.

The server rejects only operations that are **not real movements**: unauthenticated, unauthorized, malformed, unknown tenant/reference, wrong sign, missing adjustment or manual-issue reason, or a movement ID reused with different content. Those rejections are explicit and returned to the client; they are never silent.

A rejected movement is **not** part of the ledger. The client marks it `rejected` in mutable sync metadata (the immutable movement row is never edited), excludes it from every balance query, and surfaces it in a "not recorded" list with the server's reason. A movement left on the phone must never keep inflating or deflating stock after the server has refused it.

The client may still warn or block by default based on local policy (for example, "this issue would make stock negative"). That is UX, not the server's ledger rule. If a real movement reaches the server, it is recorded.

## R2 — The server records who made a change and when

The phone is untrusted for identity and authoritative time.

- `created_by`, `updated_by`, and `recorded_by` are derived from the authenticated session. Client-supplied actor values are ignored.
- `device_id` is taken from the authenticated device registration. A client cannot claim another device.
- `created_at`, `updated_at`, and `changed_at` (and any server receipt timestamp) are assigned by the server clock.
- `occurred_at` is the business time supplied by the client. It is stored and displayed, but it is **never** used for authorization, audit authority, conflict resolution, or sync ordering.
- A client clock more than 5 minutes away from server time is flagged. The movement is still accepted.
- The local app may show a provisional actor/time while offline. On sync, the server's values become authoritative.
- Audit entries record the server-derived user, device, time, and server sequence. A client cannot backdate, reassign, or erase an audit entry.
- Stock movements are immutable after insert; they cannot be edited or deleted to change the recorded actor or time. Corrections are new movements with their own server-recorded actor/time.
- The one allowed local transition is writing server-acknowledgment metadata into a **separate** `movement_sync_status` row, never into the movement row. The movement's domain fields and its content hash never change.
- A movement rejected by the server remains in the local audit trail but is marked rejected, is excluded from balances and stock value, and is shown in an issues view. Rejection never deletes evidence and never leaves stale stock counted.

## R3 — Every person has their own account, and stock adjustments need a reason

- No shared logins. Every person who uses the business gets their own user account and their own device registrations.
- The owner invites users and assigns a role: `owner`, `admin`, `staff`, or `viewer`. Roles are enforced server-side.
- Devices belong to a user account. A device can be revoked without affecting other users.
- Every stock adjustment (`adjustment_in`, `adjustment_out`, and any manual correction) requires a `reason_code`. The server rejects an adjustment without one because it is not a valid adjustment.
- Manual `issue` movements also require a `reason_code`. Staff cannot avoid the adjustment rule by recording an unexplained issue. `issue` uses issue-specific codes such as `sale`, `internal_use`, `supplier_return`, `damaged`, `expired`, `theft_loss`, or `other`.
- Reason codes are a closed list. Adjustment codes: `count_correction`, `damaged`, `expired`, `theft_loss`, `data_entry_error`, `supplier_correction`, `other`. Issue codes: `sale`, `internal_use`, `supplier_return`, `damaged`, `expired`, `theft_loss`, `other`. `other` always requires a note.
- Receipts, openings, and transfers may carry a reference and note without an adjustment reason. Transfers are identified by `transfer_id` and must form a pair.
- Adjustments at or above a business-configured threshold require approval by an `owner` or `admin` who is not the creator. Approval is a review record; the movement is still accepted and counted immediately so stock remains truthful. A rejected high-risk adjustment is reversed by a new compensating movement.
- Movement history displays the reason and the server-recorded actor. Adjustments without a reason cannot exist in the ledger.

## R4 — One edit rule and one sync order

### The edit rule: server-order last-write-wins for master data

- Master data (products, categories, locations, business settings) is editable.
- The server applies every valid edit in the order it **accepts** it, increments the record `version`, and the newest accepted edit wins.
- The losing previous value is retained in the conflict log. It is never silently discarded.
- The client's `base_version` is used to detect and record a conflict, but it does **not** prevent a later valid edit from winning. The server's acceptance order decides, not the phone's clock.
- Every edit accepted from a stale `base_version` is marked with a `stale_edit` conflict, returned to the client, and shown in the conflict-review screen. A long-offline phone may still win under the rule, but it can never do so silently.
- Deleting a record creates a tombstone. An edit that arrives after the tombstone is a conflict and is not applied; only an explicit restore creates a live record again.
- Duplicate unique business codes created offline are not rejected. The first server-accepted product keeps the code; later duplicates are accepted with a `code_conflict` flag and a provisional unique code, and are shown for merge/rename. Stock and movement history are never rejected because of a product-code collision.
- Stock movements are **not** edits. They are append-only facts. They never compete, never overwrite each other, and all real movements survive.

### The sync order

Every sync cycle follows exactly this order:

1. **Bootstrap first, if needed.** A new device, reinstall, or expired cursor gets a server snapshot before anything else. Bootstrap is a non-destructive merge: it never truncates local tables and never deletes unpushed movements.
2. **Push pending local operations, oldest first.** Within the push, a parent record is always sent before a child that references it.
3. **Pull server changes strictly ascending by `server_seq`.** Apply each page transactionally and advance the cursor in the same transaction.
4. **Push again if the pull unblocked a retryable operation** (for example, a movement whose product was missing locally).
5. **Repeat until the outbox is empty and no changes remain.**

Constraints:

- Only one sync cycle and one in-flight push batch per device at a time.
- Push always happens before pull. There is no pull-first mode.
- Pull is processed in `server_seq` order; there is no local reordering.
- Retries never change the order: an operation keeps its original position.
- A stale edit still wins if it is accepted later; it is applied in server order and the prior value is logged as a conflict.

## Enforcement checklist

These rules must be visible in code review and tests:

- [ ] A negative-stock movement is accepted and flagged, not rejected.
- [ ] A future-dated or clock-skewed movement is accepted and flagged.
- [ ] An incomplete transfer is accepted and flagged.
- [ ] An adjustment or manual issue without a reason is rejected as invalid.
- [ ] A high-risk adjustment is accepted and counted, but requires a non-creator owner/admin approval (or a flagged self-approval).
- [ ] A movement for a missing product is rejected as not real (or retried if it is a sync-order issue).
- [ ] A rejected movement is marked rejected locally, excluded from every balance and stock-value query, and retained in the issues view.
- [ ] The server ignores a client-supplied `created_by`, `recorded_by`, `device_id`, or `created_at` for authority.
- [ ] Two users cannot share a login; each movement resolves to a real user account.
- [ ] The last server-accepted master-data edit wins; the losing value is in the conflict log.
- [ ] A stale edit is applied in server order but produces a `stale_edit` conflict and a visible review item.
- [ ] Two offline devices can create the same SKU/barcode without either product or its movements being rejected; the later one gets a `code_conflict`.
- [ ] A delete blocks later edits until an explicit restore.
- [ ] Sync pushes oldest-first with parents before children, then pulls ascending by `server_seq`.
- [ ] Bootstrap merges into local data and never deletes unpushed movements or outbox entries.
- [ ] Replaying the same batch never duplicates a movement or changes the winner.
- [ ] `op_id` idempotency is scoped by `(business_id, op_id)`.
- [ ] Stock value divides scaled balances by `QTY_SCALE` exactly once.
- [ ] A restored backup is authenticated, cannot replay old movements as new server history, quarantines rather than auto-pushes the old outbox, and forces a snapshot on next sync.
- [ ] Winding the device clock back cannot extend offline grace.
- [ ] A received remote-wipe command cannot be declined on the device.

## Related documents

- [03 — Data Model](03-data-model.md) for fields, flags, reasons, and constraints
- [04 — Offline Sync](04-offline-sync.md) for protocol details and test scenarios
- [05 — Import & Export](05-import-export.md) for authenticated backup and restore limits
- [07 — Security & Standards](07-security-and-standards.md) for identity, RBAC, wipe, and audit controls
