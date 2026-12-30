# Mini-Mart Cloud — Multi-Tenant Backup Architecture

**Status:** Design proposal only  
**Date:** 2026-12-30  
**Production changes:** None. This document does not authorize schema, Edge Function, Storage, cron, Vault, or application changes.

## 1. Goals and boundaries

Provide each subscribed shop with scheduled backups, optional owner-requested backups, retention, restore, and an auditable backup history.

The design must:
- Keep each business's backup isolated from every other business.
- Keep service-role credentials and scheduler credentials server-side.
- Never trust a business ID, storage path, role, or entitlement supplied by a browser as proof of authorization.
- Avoid using the existing production project as a test environment.
- Support customer-owned Supabase installations separately from DIGITAL SOLUTIONS-hosted Mini-Mart Cloud.

## 2. Recommended architecture

### A. Tenant-aware backup coordinator

Use a server-side Edge Function as the coordinator. It has two distinct entry paths:

1. **Scheduled worker:** invoked by a trusted scheduler using a server-held secret. It discovers due, eligible business IDs from the database. It does not accept a tenant ID from the request body. It processes a bounded batch and records each job's outcome.
2. **Owner-requested backup:** invoked with a verified Supabase user JWT. The function validates the caller's identity and checks current owner membership for the target business using trusted server-side database checks. Only after authorization may it enqueue or execute a backup for that business.

Do not make a public unauthenticated endpoint that accepts `business_id` and then uses the service-role key to export it.

### B. Backup job ledger

Proposed table: `business_backup_jobs`.

Suggested fields:
- `id` UUID primary key.
- `business_id` UUID foreign key, not nullable.
- `requested_by` UUID nullable auth user reference (null for scheduled jobs).
- `trigger_type` enum/check: `scheduled`, `owner_manual`, `admin_recovery`.
- `status` enum/check: `queued`, `running`, `succeeded`, `failed`, `expired`.
- `started_at`, `completed_at`, `created_at`.
- `storage_object_path` nullable.
- `manifest` JSONB containing schema/version, table counts, export timestamp, app version, and checksum metadata; never credentials.
- `error_code` safe machine-readable value; detailed error stays in protected server logs.
- `retention_until` timestamp.

Enforce RLS so business owners/managers can read only their own backup history if desired; only trusted server-side worker functions may create/update job rows. Do not grant browser users direct status mutation or arbitrary job creation.

### C. Per-business storage layout

Use the existing private bucket concept, with object paths generated only by the server:

`<business_uuid>/<yyyy>/<mm>/<job_uuid>.json.gz`

Rules:
- Bucket remains private.
- Never accept an arbitrary object path from the client.
- No public bucket URLs.
- Use short-lived signed download links only after checking current business membership and backup entitlement.
- Signed links must be scoped to one exact object and expire quickly.
- Restore reads the object server-side after rechecking owner membership.
- Consider per-tenant encryption keys only if operational key management and rotation can be supported reliably; do not invent a weak home-grown encryption layer.

### D. Export pipeline

1. Scheduler discovers businesses whose backup entitlement is active and whose next backup is due.
2. Coordinator creates a job with an idempotency key and claims it atomically.
3. Worker derives the business ID from the claimed job row, not the incoming request.
4. Worker exports a documented allowlist of tenant-owned tables, always filtering by the job's business ID.
5. Export uses a consistent database snapshot or a database-side export routine. Parallel independent table reads are not a guaranteed point-in-time snapshot.
6. Worker writes a compressed object with `upsert=false`, then records the exact path, counts, checksum and completion state.
7. On failure, mark the job failed with a safe error code; retries must be bounded and idempotent.

For larger datasets, use chunked exports or a database-side snapshot/export procedure rather than loading unbounded rows into Edge Function memory.

## 3. Backup coverage and restore policy

Before marketing this as disaster recovery, define the authoritative backup manifest and table inventory.

Candidate tenant data:
- businesses and business_settings (carefully restore only the intended tenant profile/settings).
- products.
- sales and sale_items.
- expenses.
- stock_movements.
- audit_logs (append-only history; restore policy needs explicit decision).
- business_members (restore only after identity and membership policy review; do not blindly recreate access).
- Any future tenant-owned operational tables.

Do not export global `profiles` or all of `auth.users` into an ordinary tenant backup. User identity and account recovery require a separate design.

Restore rules:
- Owner-only by default; manager restore is not assumed.
- Require a fresh confirmation and a verified backup manifest.
- Recheck business ownership/membership at restore time.
- Restore into the same business only unless a separate migration workflow is designed.
- Never restore a membership role or subscription entitlement from a backup without explicit, safe policy.
- Preserve historical staff references only when foreign keys and restore policy permit.
- Perform restore transactionally, with row limits, cross-tenant reference checks, and a pre-restore backup.
- Log who initiated restore, which backup job was used, and the outcome.
- Test rollback on any failure.

## 4. Tenant isolation and authorization

- Tenant identity is derived from a trusted job row or verified user membership.
- Browser-supplied tenant IDs are selectors only, never authorization.
- Service-role access is confined to server-side functions.
- Every export query has an explicit tenant predicate.
- Storage download and restore paths are resolved from the job ledger, not arbitrary client input.
- Super-admin recovery access must use a separate privileged role, MFA, least privilege, and immutable audit events.
- Do not use a single shared static business ID in the Cloud product.

## 5. Operational controls

- One active backup per business at a time (atomic claim/lease).
- Bounded batch size, execution timeout, row/byte caps and retry count.
- Backoff on transient errors; no infinite retry loop.
- Idempotency key prevents duplicate scheduled jobs.
- Retention policy is plan-based and enforced by server-side cleanup; delete only objects whose metadata and tenant path match the job record.
- Monitor success rate, backup age, storage bytes, duration, failure codes and restore-test status.
- Alert when a business has no successful backup inside its promised backup window.
- Do not claim a backup is restorable until periodic restore tests pass.

## 6. Subscription entitlements

Backup frequency, retention, manual backup allowance, restore assistance and storage quota are server-side entitlements.

Possible plan dimensions (values to be decided after cost testing):
- backup frequency;
- retention days / number of restore points;
- maximum backup size;
- manual backup quota;
- restore assistance level.

Do not hard-code prices or quota assumptions into this design. The earlier monthly prices are unvalidated hypotheses.

## 7. Acceptance tests

Use a disposable Supabase project with at least two businesses (A and B), separate owners, staff and distinct data.

1. Scheduled worker discovers only eligible businesses.
2. Client cannot force a scheduled export for another business by supplying its ID.
3. Owner A can request a backup for A.
4. Owner A cannot request, list, download or restore B's backup.
5. Cashier/manager permissions match the documented policy; owner-only restore is denied to both.
6. Anonymous callers cannot invoke privileged operations.
7. Forged object paths and job IDs are rejected.
8. Signed links expire and cannot access a different object.
9. Concurrent scheduler invocations do not create duplicate active jobs.
10. Failed uploads do not leave jobs marked successful.
11. Retry does not create duplicate backup objects or corrupt job history.
12. Export during concurrent checkout yields a consistent backup.
13. Restore is transactional and cross-tenant references are rejected.
14. Restoring a backup cannot grant membership, elevate roles, or alter subscription status.
15. Retention cleanup cannot delete another tenant's objects.
16. Logs and API responses contain no service key, cron secret, signed URL beyond its intended response, or sensitive row contents.

## 8. Rollout sequence

1. Finalize table inventory, backup semantics, retention promises and cost model.
2. Build schema migrations and RLS in a disposable project.
3. Implement the job ledger and atomic claim/retry logic.
4. Implement scheduled worker and owner-requested flow separately.
5. Implement private object access, signed downloads and owner-only restore.
6. Run the full two-tenant acceptance suite and restore drills.
7. Pilot with consenting test businesses in a separate staging environment.
8. Review costs, observability, support procedures and incident recovery.
9. Only then seek explicit approval for a production migration/deployment.

## 9. Current production status

The current deployed `mini-mart-cloud-backup` function remains a single-business scheduled backup for the existing Mini-Mart. It is not the proposed Cloud multi-tenant service. Do not modify it as part of this design exercise.
