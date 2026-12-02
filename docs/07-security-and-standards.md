# 07 — Security & Engineering Standards

> Status: Draft v0.1 · 2026-12-02
> Related: [04 — Offline Sync](04-offline-sync.md), [05 — Import & Export](05-import-export.md), [06 — Tech Stack](06-tech-stack.md)

## 1. Security objectives

1. Only authorized users can read or change a business's data.
2. Stock records cannot be silently altered or lost through sync.
3. Credentials and tokens never leak through the app bundle, logs, backups, or crash reports.
4. Imported files cannot execute code, escape app storage, or exhaust the device.
5. A lost or revoked device stops syncing promptly and can be signed out remotely.
6. The backend is safe to expose to the public internet.

## 2. Threat model (summary)

### Assets

- Business data: products, prices, stock levels, movement history.
- User accounts, roles, and sessions.
- Device-local database and backup/export files.
- Server database, backups, and signing keys.
- The sync channel and API.

### Actors and threats

| Threat | Impact | Primary controls |
|---|---|---|
| Lost/stolen device | Data disclosure, unauthorized writes | OS encryption, optional app lock, short sessions, remote revoke/wipe |
| Stolen backup file | Business data disclosure | Explicit warning; encrypted backups planned; no credentials in backups |
| Network interception | Token/data theft | TLS 1.2+, cleartext blocked, optional pinning |
| Credential stuffing / brute force | Account takeover | Argon2id, rate limiting, lockout/backoff, strong-password policy, email verification |
| Token theft | Impersonation | Secure storage, short-lived access tokens, rotating refresh tokens, reuse detection, revocation |
| Privilege escalation | Unauthorized admin actions | Server-side RBAC on every request; never trust UI hiding |
| Sync replay / duplicate | Inflated stock | Idempotency keys, unique movement IDs, op log |
| Malicious import | Code execution, memory exhaustion, path traversal | Strict parser, size/row limits, no macros/zip, sanitized filenames |
| CSV formula injection | Malware on the user's computer | Escape dangerous cells on export |
| SQL injection | Data breach | Parameterized queries / ORM only |
| Supply-chain compromise | Broad compromise | Pinned lockfiles, dependency audit, minimal dependencies |
| Insider misuse | Fraudulent stock records | Immutable ledger, audit log, role separation |
| Server compromise | Full data breach | Least privilege, secret manager, patching, encrypted backups, monitoring |
| Data loss | Business disruption | Local durability, outbox, server PITR backups, export |

Out of scope for v1: nation-state attackers, rooted-device resistance, and hardware-backed attestation.

## 3. Authentication and sessions

- Email + password for v1. Argon2id password hashing with per-user salt and sane memory/time parameters.
- Password policy enforced **server-side**: minimum length 10–12, block common passwords, allow long passphrases. Client-side checks are UX only.
- Email verification before full access (or a limited grace period).
- Access token: JWT, short-lived (target 15 minutes), signed with a rotating secret.
- Refresh token: opaque, long-lived, stored hashed on the server, rotated on every use. Detect reuse of an old refresh token and revoke the session family.
- Tokens stored in `flutter_secure_storage` (Keychain/Keystore). Never in `SharedPreferences`, logs, analytics, or backups.
- Logout revokes the refresh token server-side and clears local credentials.
- Password reset tokens: single-use, short TTL (15–30 min), delivered by email, invalidated on password change.
- Login, refresh, and reset endpoints are rate-limited per IP, account, and device. Progressive delays and temporary lockout after repeated failures.
- OTP/2FA: not in v1; recommended before handling larger businesses or public launch at scale.

### Offline authentication policy

- First login requires connectivity.
- A previously authenticated device can work offline for a configurable grace period (recommended 14 days since the last successful refresh), then becomes read-only until re-authentication.
- Server re-authorizes every push. Actions performed while offline under a revoked role are rejected on sync and surfaced to the user.
- Device revocation blocks future refreshes. Remote wipe is an explicit owner/admin action and must show a confirmation on the device before local data is deleted.

## 4. Authorization (RBAC)

Roles are enforced **server-side on every request**. The mobile UI hides unavailable actions for usability, not security.

| Capability | Owner | Admin | Staff | Viewer |
|---|---|---|---|---|
| View dashboard, products, balances | Yes | Yes | Yes | Yes |
| View movement history | Yes | Yes | Yes | Yes |
| Record stock movements | Yes | Yes | Yes | No |
| Manage products/categories | Yes | Yes | No | No |
| Manage locations | Yes | Yes | No | No |
| Import catalog/stock | Yes | Yes | No | No |
| Export CSV | Yes | Yes | No | No |
| Export full backup | Yes | Yes | No | No |
| Manage users/roles | Yes | Yes (not owner) | No | No |
| Manage devices / revoke | Yes | Yes | No | No |
| View audit log | Yes | Yes | No | No |
| Change business settings | Yes | Yes | No | No |
| Delete business / transfer ownership | Yes | No | No | No |

Implementation notes:

- The server derives `business_id`, `user_id`, and role from the authenticated session.
- Staff-created movements record the actor and device.
- Role changes are audited and take effect on the next authorized request; pushes already queued on a demoted device are rejected or downgraded according to policy.
- A staff member cannot escalate by editing local data; the server validates the operation, not the app.

## 5. Data protection

### In transit

- HTTPS/TLS 1.2+ only. No cleartext fallback.
- Android: `network_security_config.xml` blocks cleartext traffic.
- iOS: App Transport Security enforced; no arbitrary loads.
- Certificate pinning is optional and only with a documented rotation plan; a bad pin can lock users out. If used, pin to a backup key as well.
- The API rejects non-TLS requests at the proxy.

### At rest — device

- Baseline: OS full-disk encryption (Android/iOS default on modern devices).
- Tokens and secrets: secure storage only.
- The SQLite database is not encrypted by default in v1. SQLCipher is the planned upgrade for businesses that need stronger at-rest protection. This is an **accepted risk** for v1; document it and revisit before handling sensitive customer data.
- Backups/export files are unencrypted in v1. The UI warns that they contain business data. Password-encrypted backups are the next security milestone.
- Local data is cleared on sign-out only after confirmation; an offline user is warned that unsynced work would be lost. Prefer "sign out and keep local data?" with an explicit choice.

### At rest — server

- Managed PostgreSQL with encryption at rest and automated backups.
- Backups encrypted and access-controlled; restore tested periodically.
- Secrets in a secret manager or platform environment variables, never in the repo.
- Database credentials limited to the API role; no shared superuser.
- PII minimized: email, display name, device name. No payment data in v1.

## 6. Secrets and configuration

- Never put a server secret or privileged API key in the Flutter app. Anything shipped in an APK/IPA is extractable.
- Client configuration uses `--dart-define` / flavors: API base URL, environment name, Sentry DSN (public write key), feature flags.
- Backend configuration uses environment variables/secret manager: database URL, JWT signing key, refresh-token pepper, SMTP credentials, Sentry DSN.
- `.env` files, keystores, provisioning profiles, and service account files are git-ignored.
- Rotate JWT signing keys and refresh secrets with a documented procedure; support overlapping keys during rotation.
- Separate dev/staging/prod databases and credentials. A release build must never point at localhost or a dev API.

## 7. Input validation and API hardening

- Validate on the client for UX, and **always** validate on the server.
- Validate: required fields, string lengths, enum values, numeric ranges, integer overflow bounds, JSON depth/size, array lengths, UUID format, timestamps, and referential integrity.
- Reject unknown fields in sync payloads (or ignore them explicitly with a versioned contract). Do not blindly persist client JSON.
- Enforce maximum batch size (operations and bytes), request body size, and upload limits.
- Use parameterized queries exclusively; no string-built SQL.
- Return safe error messages. Do not leak stack traces, SQL, secrets, or other tenants' data.
- Rate-limit auth, sync push, and file-related endpoints. Use per-user and per-device quotas.
- Set security headers at the proxy (HSTS, `X-Content-Type-Options`, sane CORS). CORS is irrelevant to the mobile client but matters for a future web console.
- Health endpoints expose minimal information.
- Disable debug mode and interactive API docs in production (or protect them).

## 8. Import/export security

- Parse CSV with a real CSV parser; never evaluate formulas or macros.
- Enforce file size, row count, field length, and JSON depth limits.
- Do not support zip archives in v1 (avoids zip bombs).
- Sanitize file names; write only to app-owned directories.
- Never import executable content, scripts, or image paths from a file.
- Escape spreadsheet-formula prefixes on export (`=`, `+`, `-`, `@`, tab, carriage return) in text cells.
- Verify backup `format`, `schema_version`, and SHA-256 checksum before restoring.
- Distinguish "restore local" from "upload to server"; do not accidentally push stale data over newer server records.
- Log import batch metadata (file name, hash, counts), not full row contents.

## 9. Audit and logging

- Stock movements are immutable and retain actor, device, and timestamps.
- Master-data changes are versioned; sensitive changes (role, device, settings) are written to an append-only audit log.
- Server logs are structured and redact tokens, passwords, reset codes, and full request payloads. Use operation IDs for tracing.
- Client logs are disabled or redacted in release builds. Crash reports must not contain tokens or business payloads.
- Log retention: API logs 30–90 days; audit log at least 1 year; backups per provider policy.
- Access to production logs and the database is limited and reviewed.

## 10. Device lifecycle

- Register every device on login with a stable client-generated device ID.
- Show owner/admin a device list with name, platform, last seen, and revoke action.
- Revocation invalidates refresh tokens for that device and rejects its pushes.
- Remote wipe is opt-in, requires owner authentication, and deletes local data only after the app receives and confirms the command.
- On uninstall/reinstall, old device records can be cleaned up after inactivity (e.g. 90 days).

## 11. Privacy and store readiness

- Privacy policy covering account data, device data, crash reporting, and exports.
- In-app account deletion and data export path.
- Minimal analytics by default; Sentry for crashes. No ad SDKs.
- Data processing location and retention documented before public release.
- Google Play Data Safety and Apple App Privacy disclosures must match actual behavior.

## 12. Secure development and release gates

| Gate | Requirement |
|---|---|
| Code review | No direct pushes to main once the team grows; at minimum self-review checklist |
| Static analysis | `flutter analyze`, backend linter, no new warnings |
| Dependency audit | Reviewed lockfiles; known-critical vulnerabilities addressed |
| Secrets scan | No credentials in the repo or build artifacts |
| Auth tests | Staff cannot perform admin actions; revoked device cannot push |
| Sync tests | Duplicate/replay/crash/client-skew scenarios pass |
| Import tests | Malformed, oversized, formula-injection, and injection-shaped files handled safely |
| Release build | Signed, obfuscated where appropriate, cleartext disabled, no debug logs, crash reporting enabled |
| Backup test | Export/import round-trip verified on a clean device |
| Privacy | Policy and store disclosures updated |

## 13. Accepted risks and shortcuts (v1)

These are explicit, documented trade-offs, not silent omissions:

1. **Unencrypted local database** beyond OS-level encryption. Mitigation: OS encryption, optional app lock, planned SQLCipher.
2. **Unencrypted backup files.** Mitigation: prominent warning, user-controlled sharing, encryption planned next.
3. **No 2FA at launch.** Mitigation: strong passwords, rate limiting, refresh-token rotation, device revocation.
4. **Last-write-wins for master data.** Mitigation: movements are conflict-free; losing edits are retained in a conflict log.
5. **Offline writes by a revoked user** until the next successful sync. Mitigation: server rejects on push, UI surfaces the rejection, grace period is bounded.
6. **No certificate pinning by default.** Mitigation: TLS-only, standard CA validation; pinning considered if the threat model justifies the operational risk.
7. **Custom sync engine** carries more security-relevant code than a managed product. Mitigation: focused test suite, server-side validation, idempotency, audit.

## 14. Standards mapping (mobile checklist)

| Standard area | How this project addresses it |
|---|---|
| Functionality | Widget + integration tests; explicit empty/error/offline states; multi-size testing |
| Security | Secure token storage, HTTPS only, server-side RBAC, rate limits, password policy, no secrets in app |
| State & data | One state pattern (Riverpod); Drift offline cache with a defined sync strategy; no silent failed requests |
| Config & environments | Flavors/`--dart-define`; separate dev/staging/prod URLs; `.env` and build configs ignored |
| Packaging | Signed Android/iOS builds; icon, splash, name, version/build number finalized |
| Performance | `const` widgets, `ListView.builder`, cached images, low-end device testing |
| Monitoring | Sentry crash reporting before beta; analytics optional and privacy-reviewed |
| Documentation | README run/build instructions; API contract kept in sync with backend |

## 15. Open security decisions

- Encrypted backups in v1 or immediately after?
- SQLCipher at launch or later?
- Certificate pinning for the production API?
- 2FA requirement and timing.
- Data residency/hosting region.
- Whether staff can export data at all.
