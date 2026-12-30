# Mini-Mart Cloud — Two-Tenant Backup Acceptance Test Plan

**Status:** Release test specification only; no tests have been executed.  
**Target branch:** product-kit-foundation  
**Date:** 2026-12-30  
**Scope:** Tenant isolation, backup job ledger, worker claims, heartbeat, retry, private Storage, orphan cleanup, restore and operational readiness.

## 1. Purpose and release rule

This plan defines the minimum evidence required before Mini-Mart Cloud backup automation can be piloted with customer businesses.

All tests must run in a disposable Supabase project or isolated local environment with synthetic data. Never use the live Mini-Mart project or real customer data as a test fixture.

**Release rule:** every critical test must pass, evidence must be recorded, and all release-blocking findings must be closed. A passing happy-path backup alone is not sufficient.

## 2. Test environment and synthetic tenants

Create two isolated businesses:

- **Tenant A:** Alpha Mini-Mart; owner A, manager A, cashier A.
- **Tenant B:** Beta Mini-Mart; owner B, manager B, cashier B.

Create separate Auth users for each role. Seed distinct, recognizable synthetic data in each tenant:
- products with different names and IDs;
- sales and sale items;
- expenses and stock movements;
- business settings;
- backup jobs and Storage objects.

Use test-only values such as ALPHA-ONLY-PRODUCT and BETA-ONLY-PRODUCT so cross-tenant leakage is easy to detect. Do not use production user IDs, business IDs, secrets, or backup files.

Test identities:
- anonymous caller;
- Tenant A owner, manager and cashier;
- Tenant B owner, manager and cashier;
- trusted worker identity;
- revoked Tenant A member.

## 3. Preflight and security baseline

| ID | Test | Expected result |
|---|---|---|
| PF-01 | Confirm test project is disposable and isolated | No production project or data is referenced |
| PF-02 | Inspect all application tables and backup ledger | RLS enabled where exposed; grants are least privilege |
| PF-03 | Inspect effective table privileges | Browser roles cannot TRUNCATE, REFERENCES or TRIGGER application tables |
| PF-04 | Inspect default privileges for each object-creating role | Future tables, sequences and functions do not receive unsafe browser grants |
| PF-05 | Inspect every worker RPC | Correct owner, SECURITY mode, empty search_path, narrow EXECUTE ACL |
| PF-06 | Inspect Storage bucket | Private bucket; no public listing or public object reads |
| PF-07 | Scan browser bundles and repository | No secret/service key, worker token, cron secret or backup secret |
| PF-08 | Verify Auth configuration | Email verification and password protection policy match production requirements |
| PF-09 | Verify backup schema coverage | Included/excluded tables and historical-reference rules are documented |
| PF-10 | Verify service identity design | No deprecated or unverified role check is accepted as the sole worker authorization boundary |

### Mandatory authorization design review

Earlier worker SQL used auth.role() to identify the service role. Supabase now documents this helper as deprecated in RLS policy design. Before implementation, choose and test a supported server authentication model. Prefer a trusted Edge Function boundary with explicit server-side authorization and a dedicated server client; use the current Supabase server SDK guidance where suitable. Do not replace the deprecated check with an unverified JWT expression or assume that a secret API key alone authorizes a database RPC safely.

For new server components, evaluate Supabase's publishable/secret API key model. Keep secret keys server-side only. Existing legacy keys may continue to work during a controlled migration; do not disable them until all dependent components are verified.

### Revised ledger and worker proposals

Use `docs/sql/BACKUP-JOB-LEDGER-REVISED-PROPOSAL.sql` together with `docs/sql/BACKUP-WORKER-PROTOCOL-REVISED-PROPOSAL.sql`. Both are untested proposals and must be validated together in a disposable project. The earlier ledger and worker SQL files are marked superseded.

### Revised worker SQL security baseline

The consolidated proposal at `docs/sql/BACKUP-WORKER-PROTOCOL-REVISED-PROPOSAL.sql` removes in-function `auth.role()` checks. Its functions use `SECURITY INVOKER`, with `EXECUTE` revoked from `PUBLIC`, `anon`, and `authenticated`, and granted only to `service_role`. This is a privilege boundary, not proof that the worker implementation is safe by itself.

Acceptance testing must verify effective function ACLs, table privileges for `service_role`, that the secret key never reaches a browser, and that only the trusted server-side worker can invoke these RPCs. If any function is changed to `SECURITY DEFINER`, it requires a separate security review and justification.

## 4. Tenant isolation and authorization

| ID | Actor / action | Expected result |
|---|---|---|
| TEN-01 | Tenant A owner reads Tenant A backup history | Only Tenant A rows returned |
| TEN-02 | Tenant B owner reads Tenant B backup history | Only Tenant B rows returned |
| TEN-03 | Tenant A owner queries Tenant B job ID directly | No row or authorization denial |
| TEN-04 | Tenant A manager reads own tenant history | Allowed only if manager access is in the approved policy |
| TEN-05 | Tenant A cashier reads backup history | Denied unless product policy explicitly grants it |
| TEN-06 | Anonymous caller reads backup ledger | Denied |
| TEN-07 | Tenant A attempts to create/update/delete ledger row through browser | Denied |
| TEN-08 | Tenant A supplies Tenant B business ID to owner-request endpoint | Denied; server derives tenant from authenticated membership |
| TEN-09 | Revoked member reuses a still-valid session | New request is denied based on current membership |
| TEN-10 | User belongs to both tenants | Only explicitly selected and currently authorized tenant is acted upon |
| TEN-11 | Tenant A attempts to download Tenant B object | Denied; no signed URL issued |
| TEN-12 | Tenant A attempts to restore Tenant B backup into Tenant A | Denied with no partial writes |


## 4A. Owner request and download authorization contract

Use `docs/OWNER-BACKUP-REQUEST-DOWNLOAD-AUTHORIZATION.md` as the security design baseline. These checks are release-blocking:

- [ ] Owner request validates the current user session with Supabase Auth; decoded/unverified JWT claims are never trusted.
- [ ] Server derives caller identity from verified Auth and verifies current owner membership for the selected business.
- [ ] Business ID in request is only a selector; cross-tenant request is denied.
- [ ] Client cannot set requester, role, status, trigger type, claim token, generation, path, manifest, checksum, retention or entitlement.
- [ ] Server enforces active subscription entitlement, manual quota and rate limits.
- [ ] Idempotency is scoped to verified user + business; request keys are not authorization.
- [ ] Download accepts a job ID only, derives tenant and exact object path from the trusted job row, and checks current owner membership.
- [ ] Only succeeded, retained jobs with complete metadata can be downloaded.
- [ ] Signed URL is short-lived, exact-object scoped, never persisted or logged, and not issued for guessed/cross-tenant IDs.
- [ ] Direct browser Storage list/read access is denied for backup objects.
- [ ] Signed URL expiry and post-revocation residual access window are tested.
- [ ] API responses/logs do not disclose service credentials, claim tokens, raw paths, signed URLs beyond the intended response, SQL errors or backup contents.


## 4B. Subscription and entitlement acceptance gates

Use `docs/SUBSCRIPTION-ENTITLEMENT-ARCHITECTURE.md` as the policy baseline. All checks below are release-blocking:

- [ ] Plan versions are immutable after assignment; changes create a new version.
- [ ] Browser-supplied plan, status, quota, retention or expiry values never change entitlement.
- [ ] Missing, ambiguous, expired or malformed subscription data fails closed.
- [ ] Tenant A cannot read or alter Tenant B subscription or usage records.
- [ ] Subscription status and billing period are evaluated server-side using database time.
- [ ] Manual backup quota is reserved atomically with job creation; concurrent requests cannot exceed the limit.
- [ ] Idempotent retries reserve quota only once; worker retries do not consume additional manual quota.
- [ ] Scheduled backups use their own entitlement and do not consume manual quota unless plan policy explicitly says so.
- [ ] Retention deadlines are computed server-side and existing committed retention is not silently shortened by downgrade.
- [ ] Invalid or replayed payment webhooks cannot activate, extend or downgrade a subscription incorrectly.
- [ ] Cancellation, past-due, grace, suspension, expiry and customer export/offboarding behavior are tested.
- [ ] Customer-hosted Reusable Kit works independently of Cloud billing services.

## 5. Backup job ledger lifecycle

| ID | Scenario | Expected result |
|---|---|---|
| JOB-01 | Valid owner requests manual backup | One queued job created for that owner's tenant |
| JOB-02 | Cashier requests manual backup | Denied unless explicitly included in product policy |
| JOB-03 | Duplicate request with same idempotency key | Same logical job returned; no duplicate active job |
| JOB-04 | Second active job requested for same tenant | Rejected or safely coalesced by unique active-job rule |
| JOB-05 | Different tenant requests backup concurrently | Independent job can be created |
| JOB-06 | Browser tries to set status to succeeded | Denied |
| JOB-07 | Browser tries to set storage path or checksum | Denied |
| JOB-08 | Browser tries to set another tenant's requested_by/business_id | Denied |
| JOB-09 | Invalid trigger type/status/attempt bounds | Database constraint rejects it |
| JOB-10 | Owner views job history | Only authorized tenant history is visible |

## 6. Atomic claims, fencing and heartbeat

| ID | Scenario | Expected result |
|---|---|---|
| WRK-01 | Two workers claim two due jobs concurrently | Each claims a distinct job |
| WRK-02 | Two workers race for one due job | Exactly one receives the current claim |
| WRK-03 | Worker claims a job | Server returns authoritative tenant ID, fresh token and incremented generation |
| WRK-04 | Worker crashes after claim | Lease expires; another worker may reclaim if attempts remain |
| WRK-05 | Reclaim occurs | New token and generation replace old values |
| WRK-06 | Old worker heartbeats after reclaim | Rejected |
| WRK-07 | Current worker heartbeats before expiry | Lease extends using database time |
| WRK-08 | Worker heartbeats after lease expiry | Rejected; expired lease is never revived |
| WRK-09 | Heartbeat attempts to exceed hard runtime | Expiry is capped at hard deadline |
| WRK-10 | Heartbeat token belongs to another job | Rejected |
| WRK-11 | Worker reaches hard runtime deadline | Stops safely; attempt cannot be extended indefinitely |
| WRK-12 | Worker logs or returns claim token | Test fails; token must remain server-side and unlogged |

## 7. Export correctness and private Storage

| ID | Scenario | Expected result |
|---|---|---|
| EXP-01 | Tenant A backup runs | Contains only Tenant A's approved rows |
| EXP-02 | Tenant B backup runs | Contains only Tenant B's approved rows |
| EXP-03 | Search Tenant A backup for Tenant B sentinel values | No match |
| EXP-04 | Related tables change during export | Snapshot consistency strategy prevents mixed inconsistent backup |
| EXP-05 | Large export exceeds page size | Pagination captures all eligible rows within configured limits |
| EXP-06 | Export exceeds row/byte/time cap | Safely fails with a non-sensitive error code |
| EXP-07 | Upload uses attempt-specific path | Path includes tenant/year/month/job/generation and is server-generated |
| EXP-08 | Upload repeats same attempt path | upsert=false prevents silent overwrite |
| EXP-09 | Browser guesses an object path | No direct access |
| EXP-10 | Storage bucket listing attempted by browser | Denied |
| EXP-11 | Owner requests download | Server verifies current owner membership and issues a short-lived signed URL |
| EXP-12 | Signed URL expires | Subsequent access is denied |
| EXP-13 | Backup checksum is verified | Stored checksum matches exact uploaded object bytes |
| EXP-14 | Manifest is checked | Tenant, job, generation, format/version, counts and checksum agree with ledger |
| EXP-15 | Export contains excluded global identity/profile tables | Test fails; no global Auth users or profiles exported |

## 8. Completion, failure, retries and recovery

| ID | Scenario | Expected result |
|---|---|---|
| REC-01 | Current worker completes with correct token/path/generation | Job becomes succeeded |
| REC-02 | Stale worker completes after reclaim | Rejected; ledger unchanged |
| REC-03 | Completion uses wrong tenant prefix | Rejected |
| REC-04 | Completion uses wrong job or generation in path | Rejected |
| REC-05 | Completion submits malformed manifest/checksum | Rejected |
| REC-06 | Completion submits expired retention date | Rejected |
| REC-07 | Transient failure with attempts remaining | Requeued with bounded server-computed backoff |
| REC-08 | Permanent failure | Terminal failed status |
| REC-09 | Attempts exhausted with expired lease | Sweeper marks job failed |
| REC-10 | Worker times out after upload but before completion | Reconciliation can identify unattached object |
| REC-11 | Completion request times out with unknown outcome | Worker rereads ledger before deciding next action |
| REC-12 | Duplicate completion call | Idempotent/no corruption; no second artifact replaces success |
| REC-13 | Worker reports failure using stale token | Rejected |
| REC-14 | Database unavailable during failure update | No unsafe client-side state change; job recovered through lease expiry |

## 9. Orphan cleanup and retention separation

Orphan cleanup must initially run in report-only mode. Do not enable deletion in the first pilot.

| ID | Scenario | Expected result |
|---|---|---|
| ORP-01 | Successful job's exact object path is scanned | Preserved |
| ORP-02 | Current live attempt object is scanned | Preserved |
| ORP-03 | Stale attempt object younger than grace period | Preserved |
| ORP-04 | Stale attempt object older than grace period | Reported as candidate only |
| ORP-05 | Candidate becomes referenced before deletion recheck | Preserved |
| ORP-06 | Malformed path | Quarantined/skipped; never deleted |
| ORP-07 | Object references missing job row | Quarantined/skipped; never deleted |
| ORP-08 | Object tenant prefix differs from ledger tenant | Quarantined/skipped; never deleted |
| ORP-09 | Storage listing/API fails | No deletion; retry later |
| ORP-10 | Deletion operation repeats | Idempotent and limited to exact key |
| ORP-11 | Cleanup attempts broad bucket or tenant-prefix deletion | Test fails |
| ORP-12 | Retention-expired successful backup | Handled only by separate retention workflow |

Retention deletion is not orphan cleanup. It must separately check retention deadline, plan entitlement, legal/restore holds, exact object linkage and audit requirements.

## 10. Restore and data integrity

| ID | Scenario | Expected result |
|---|---|---|
| RST-01 | Tenant A owner restores Tenant A backup | Restores only Tenant A data |
| RST-02 | Tenant A owner attempts Tenant B backup | Denied |
| RST-03 | Cashier/manager attempts restore | Denied unless explicitly authorized; default owner-only |
| RST-04 | Backup references product from another tenant | Entire transaction rejected |
| RST-05 | Backup references nonexistent historical Auth user | Foreign-key validation rejects invalid reference |
| RST-06 | Backup references removed but historically valid staff user | Historical attribution preserved if user still exists; active membership not required |
| RST-07 | Malformed JSON or missing required arrays | Rejected with no partial writes |
| RST-08 | Row count exceeds configured limit | Rejected |
| RST-09 | Restore conflicts with existing same-tenant IDs | Documented idempotency behavior; no cross-tenant overwrite |
| RST-10 | Restore fails midway | Transaction rolls back completely |
| RST-11 | Restore begins | Pre-restore backup exists and is verified |
| RST-12 | Restore completes | Counts, relationships, totals and tenant IDs verified |
| RST-13 | Restore attempts to overwrite roles/subscription entitlements | Prohibited; these are not restored from customer backup |

## 11. Operational and commercial readiness

| ID | Check | Expected result |
|---|---|---|
| OPS-01 | Scheduler runs twice simultaneously | No duplicate active job or double claim |
| OPS-02 | Worker batch size/concurrency configured | Bounded and documented |
| OPS-03 | Backup age monitoring | Alert if tenant misses required backup interval |
| OPS-04 | Repeated failures | Alert without exposing raw database errors |
| OPS-05 | Orphan report | Candidate counts and bytes available for review |
| OPS-06 | Restore drill | Periodic restore test documented and successful |
| OPS-07 | Retention | Enforced from plan entitlement, not client-supplied value |
| OPS-08 | Manual backup quota | Enforced server-side per subscription |
| OPS-09 | Plan downgrade/cancellation | Existing backups follow explicit retention and export policy |
| OPS-10 | Tenant offboarding | Export, retention, deletion and audit steps documented |
| OPS-11 | Logs | No secrets, claim tokens, signed URLs, or backup contents |
| OPS-12 | Incident recovery | Worker can be paused without corrupting completed artifacts |

## 12. Required evidence for each test

Record:
- test ID and date;
- environment/project identifier (test environment only);
- actor role and tenant;
- request/action summary with secrets removed;
- expected result;
- actual result;
- database state before/after where relevant;
- Storage object state where relevant;
- pass/fail and issue reference.

Never include passwords, API keys, claim tokens, signed URLs, full backup payloads, or personal customer data in evidence.

## 13. Release gates

A pilot is blocked until all of the following are true:

1. All critical tenant-isolation tests pass.
2. All browser write and privilege-escalation tests pass.
3. Worker authorization design no longer relies on deprecated or unverified checks.
4. Atomic claim, fencing, heartbeat and hard-deadline races pass.
5. Backup snapshots are consistent and tenant-pure.
6. Private Storage access and signed-download authorization pass.
7. Restore tests pass, including cross-tenant and rollback cases.
8. Orphan cleanup remains report-only until separately approved.
9. Backup coverage, retention, quotas and plan entitlements are documented.
10. A restore drill and operational monitoring are demonstrated.
11. Security findings are reviewed and signed off.
12. Production rollout has a migration, rollback, monitoring and explicit approval plan.

## 14. Current status

- This is a test specification, not evidence of passing tests.
- No tests have been executed as part of creating this document.
- No production database, Edge Function, cron job, Storage object, Vault secret or live app code has been changed.
- The current production backup function remains single-business and must not be mistaken for the proposed multi-tenant Cloud backup service.
