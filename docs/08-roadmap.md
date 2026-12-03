# 08 — Roadmap

> Status: Phase 1 foundation scaffolded · 2026-12-03
> Related: [01 — Product Requirements](01-product-requirements.md), [09 — Open Questions](09-open-questions.md)

## 1. Delivery principles

- Build the local, offline product first. Sync is added to a working app, not the other way around.
- Every phase ends with a usable, tested increment.
- Do not start a phase until its blocking decisions are recorded.
- Keep v1 small. Move anything that does not prove the core loop to "post-v1".
- Test failure paths (offline, crash, duplicate, conflict) as first-class behavior.

## 2. Phase overview

| Phase | Focus | Depends on | Relative effort |
|---|---|---|---|
| **0. Planning** | Documents, decisions, scope | — | Done when signed off |
| **1. Foundation** | Flutter scaffold, local DB v1, CI, config, navigation | Phase 0 | S–M |
| **2. Local inventory MVP** | Catalog, movements, balances, dashboard, search | Phase 1 | M–L |
| **3. Import/export** | CSV, JSON backup/restore, validation UX | Phase 2 | M |
| **4. Backend + sync** | Per-person auth, devices, accept-and-flag movements, bootstrap, push/pull, conflict log | Phase 2; backend decision | L |
| **5. Hardening** | Multi-device edge cases, performance, security, background sync | Phase 4 | M–L |
| **6. Release** | Signing, monitoring, store readiness, beta | Phase 5 | S–M |
| **7. Post-v1** | Multi-location UI, transfers, barcode, reports, web admin | Phase 6 | Ongoing |

Relative effort is not a calendar estimate. It will be refined after Phase 1.

## 3. Phase 0 — Planning and decisions (complete)

**Goal:** agree on what is being built and how, before code.

Deliverables:

- This document set.
- Decisions recorded in [09 — Open Questions](09-open-questions.md).
- Confirmed MVP scope and explicit non-goals.

Exit criteria:

- Backend approach and sync build/buy confirmed (Q1-A: FastAPI + PostgreSQL + custom sync).
- Per-person user model confirmed (already decided by R3).
- Platform priority (Q2-A: Android first) and location model (Q4-A: single default location UI) confirmed; MVP scope confirmed.
- No blocking question remains open.

## 4. Phase 1 — Foundation (current)

**Goal:** a clean Flutter project that runs, migrates, and tests, with no product screens yet.

Deliverables:

- Flutter app scaffold with flavors/`--dart-define` for dev/staging/prod.
- Lint/format rules, folder structure, routing shell, theme, localization setup.
- Drift database with schema v1 and a tested migration path.
- Repository and error-handling patterns.
- Secure storage wrapper and session skeleton.
- CI pipeline: analyze, test, build debug APK.
- Crash reporting wired to a dev project.
- README with run/build instructions.
- Test harness for repositories and the sync simulator (stubs acceptable).

Exit criteria:

- App launches on Android emulator/device.
- Database creates, seeds a default location, and reopens without data loss.
- `flutter analyze` and tests pass in CI.
- A debug APK is produced from a clean checkout.
- No secrets or environment-specific URLs are committed.

**Not in this phase:** product screens, server, sync, import/export.

## 5. Phase 2 — Local inventory MVP

**Goal:** a complete offline inventory app with no server dependency.

Deliverables:

- Onboarding: create business, default location, currency, owner account.
- Product/category management: create, edit, archive, search, filters.
- Stock operations: opening, receipt, issue, adjustment; immutable movement history with `content_hash`.
- Reason picker with mandatory `reason_code` for adjustments and manual issues; `other` requires a note.
- Separate local `movement_sync_status` table so server metadata can be stored without updating a movement.
- High-risk adjustment thresholds and an approval-request state; owner/admin override for the negative-stock block.
- Derived balances, low-stock indicators, client-side negative-stock warning/policy.
- Dashboard: active SKUs, stock value using `quantity × cost / QTY_SCALE`, low stock, recent activity.
- Movement filters and product detail timeline; actor/time fields modeled as server-authoritative with local provisional display.
- Unit, widget, and integration tests for core flows.

Exit criteria:

- A user can set up a catalog and run a full stock cycle entirely offline.
- Balances equal the sum of movements in automated tests.
- An adjustment or manual issue cannot be saved without a reason.
- A high-risk adjustment is flagged and cannot be approved by its creator (except the flagged sole-approver case).
- Stock value equals `SUM(scaled balance × cost) / QTY_SCALE` in tests.
- App restart/crash preserves all data.
- Empty, loading, error, and large-list states are handled.
- No network is required anywhere in the core flow.

**Not in this phase:** sync, import/export, multi-location UI, barcode.

## 6. Phase 3 — Import, export, backup

**Goal:** make data portable before adding a server.

Deliverables:

- CSV product/opening-stock import with dry run, preview, row errors, and modes.
- CSV exports: products, balances, movements, with movement sync state and flags.
- Versioned JSON backup with Argon2id + AEAD encryption, authenticated manifest, and content hash.
- Restore into staging, one rollback-safe transaction, safety backup, outbox quarantine, and `snapshot_required` cursor.
- One deterministic opening movement per product/location, independent of file hash or row order.
- Formula-injection protection, file limits, and a 50,000-row atomic import ceiling.
- Local audit entries for import, export, and restore; sync them as audit events.
- Round-trip, tamper-detection, interrupted-restore, and malformed-file tests.

Exit criteria:

- A 50k-row catalog imports atomically with clear errors and no partial writes.
- Re-saving and re-importing the same catalog never adds opening stock twice.
- Export → clean import → export preserves domain data.
- A tampered backup fails authentication before any write; restoring a valid backup on a clean install reproduces balances exactly.
- Restoring with pending outbox quarantines it and never auto-pushes stale operations.
- Malformed, oversized, and formula-shaped files are rejected safely.
- Imported data survives app restart and import/export/restore events are audited.

## 7. Phase 4 — Backend, auth, and sync

**Goal:** shared data across devices without breaking offline behavior.

**Blocking decision:** backend stack and sync build/buy (see [09](09-open-questions.md)).

Deliverables:

- Backend project, Docker setup, PostgreSQL, migrations, health checks.
- Per-person accounts: login, refresh rotation, logout, password reset, device registration, user invitations/deactivation.
- Role enforcement (owner/admin/staff/viewer) on every endpoint.
- Server-derived actor, device, and authoritative timestamps; client identity/time ignored for authority.
- Bootstrap endpoint with consistent snapshot + cursor; client applies it as an insert-or-merge and never deletes unpushed movements.
- Push endpoint with `(business_id, op_id)` idempotency, per-op results, server-order LWW, accept-and-flag movement handling, and adjustment/issue reason validation.
- Movement flags and approvals tables/API; issues view (`negative_balance`, `clock_skew`, `transfer_incomplete`, `approval_required`, etc.).
- Rejected-movement handling: local status `rejected`, excluded from balances, retained in evidence.
- Stale-edit `conflict_log`, duplicate-code `code_conflict`, and conflict review screen.
- Changes endpoint with cursor pagination and `snapshot_required`.
- Client sync engine with the fixed order: bootstrap → push oldest-first (parents first) → pull by `server_seq` → push if unblocked; plus backoff, crash recovery, cursor.
- Sync status UI: pending, syncing, offline, error, conflicts, flagged movements, rejected movements, approval requests.
- Server audit log covering the FR-X2 list, not only roles and devices.
- Server-signed offline lease with clock-tamper detection; mandatory remote wipe and device revocation.
- Contract tests between client and server.

Exit criteria:

- Two devices signed into one business share a consistent ledger.
- Concurrent offline receipts merge without double-counting.
- A negative-stock or clock-skewed movement is accepted and visible as a flag, not rejected.
- An adjustment or manual issue without a reason is rejected; a valid adjustment shows the reason and server-recorded actor.
- A high-risk adjustment is accepted, counted, flagged, and blocked from creator approval.
- A client cannot spoof another user or device; the server records the authenticated identity.
- Two concurrent master-data edits resolve by server-order LWW with the previous value in the conflict log; a stale edit is flagged.
- Offline duplicate SKU/barcode creation accepts both products and never rejects their movements.
- A server-rejected queued movement is excluded from balances and visible in the issues view.
- Sync always follows the fixed order; replaying a batch or killing the app mid-sync never duplicates stock.
- Cursor expiry recovers via bootstrap without losing outbox work or deleting local movements.
- A received remote wipe cannot be declined; clock rollback cannot extend grace.
- Revoked/expired sessions fail safely and visibly.
- Sync works after a long offline period with a large backlog.

## 8. Phase 5 — Hardening

**Goal:** make the sync and offline behavior trustworthy under real conditions.

Deliverables:

- Full sync test matrix: clock skew, partial failures, flaky network, rate limits, dead letters, stale edits, code conflicts, rejected movements, bootstrap with outbox, clock rollback, and mandatory wipe.
- Performance pass: 10k products, 100k movements, 50k-row atomic import, startup, search, sync batch timing.
- Security review against [07](07-security-and-standards.md): authz tests, secrets scan, dependency audit, rate limits, audit coverage.
- Optional background sync (Android WorkManager; opportunistic on iOS).
- Optional SQLCipher for the local database (encrypted backups are already in v1).
- Motion/accessibility/empty-state polish.
- Encrypted backup/restore drills, tamper tests, and a documented recovery runbook.

Exit criteria:

- The sync test suite passes repeatedly with injected failures.
- No known critical/high security findings.
- Performance targets from the PRD are met on a low-end device.
- Recovery from a lost device (revoke + mandatory wipe) and from a corrupted local DB is documented and tested.
- A tampered backup is rejected and a valid restore preserves outbox evidence and forces a snapshot.

## 9. Phase 6 — Release readiness

**Goal:** a signed, monitored build that can be installed by real users.

Deliverables:

- Android signing keystore and release build; iOS signing before iOS release.
- App name, icon, splash screen, store screenshots, description.
- Crash reporting verified in a release build.
- Privacy policy, account deletion, and data-safety disclosures.
- Version/build number policy.
- Beta distribution and feedback loop.
- Final README and support/runbook notes.

Exit criteria:

- Release build installs and syncs on a clean device.
- Crash reporting and basic diagnostics work without leaking secrets.
- Store listing materials and privacy disclosures are complete.
- A rollback/disable plan exists for a bad server release.

## 10. Phase 7 — Post-v1 candidates

Prioritized only after v1 is stable:

1. Multi-location UI and stock transfers.
2. Barcode scanning.
3. Stock-count workflow and variance reports.
4. Excel import/export.
5. Suppliers, purchase orders, and receiving.
6. Reports and PDF/CSV exports.
7. Web admin console.
8. Scheduled/cloud backups.
9. Multi-tenant onboarding and billing.
10. Serial/batch/expiry tracking (requires a ledger extension).

## 11. Risks and mitigations

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Custom sync takes longer than planned | Medium | High | Time-box it; keep PowerSync fallback; build local MVP first |
| Conflict UX becomes complex | Medium | Medium | Server-order LWW + conflict log; `stale_edit` review; movements are conflict-free |
| Backend operations distract from the app | Medium | Medium | Managed Postgres, minimal API surface, Docker deploy |
| Scope creep into accounting/POs | High | High | Enforce non-goals; post-v1 list |
| Device/timezone/clock edge cases | Medium | Medium | Server sequence for ordering; skew detection; signed offline lease and monotonic clock check |
| Local data loss on migration or restore | Low | High | Tested migrations, automatic encrypted backup, staging validation, safety backup, outbox quarantine |
| Backup tampered with or passphrase lost | Medium | High | AEAD authentication, manifest checks, no key escrow; explicit unrecoverable warning |
| Security issue in auth/sync | Low | High | Server-side authorization, tests, review, rate limits, mandatory wipe |
| Poor performance on low-end devices | Medium | Medium | Early performance budget and device testing |

## 12. Definition of done (applies to every feature)

- Works offline and handles no-network, slow-network, and retry cases.
- Validates input on the client and the server where applicable.
- Handles empty, loading, error, and permission-denied states.
- Has unit and/or integration tests for the happy path and at least one failure path.
- Leaves the immutable movement row unchanged; acknowledgment data goes to `movement_sync_status`.
- Excludes rejected or integrity-error movements from balances and stock value.
- Records required audit events for any security-relevant action.
- Does not log secrets or full business payloads.
- Is represented in the README or API contract if it changes setup or contracts.
- Any shortcut is explicitly listed in the PR/commit notes and this document set.
