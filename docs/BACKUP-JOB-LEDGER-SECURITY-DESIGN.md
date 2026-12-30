# Backup Job Ledger — Schema and RLS Security Design

**Status:** Proposal only; not applied to any Supabase project.  
**Target branch:** `product-kit-foundation`  
**Date:** 2026-12-30

## Purpose

The `public.business_backup_jobs` table is the tenant-scoped operational ledger for Mini-Mart Cloud backup activity. It records requests, queue state, worker leases, retries, object metadata, safe outcomes and retention deadlines. It does not store backup payloads.

This design follows `docs/MULTI-TENANT-BACKUP-ARCHITECTURE.md`.

## Authorization model

| Actor | Read job history | Create jobs | Claim / update jobs | Delete jobs |
|---|---:|---:|---:|---:|
| Anonymous | No | No | No | No |
| Authenticated cashier | No | No | No | No |
| Authenticated manager | Own tenant only | No | No | No |
| Authenticated owner | Own tenant only | No | No | No |
| Trusted server worker using service role | Yes, server-side | Yes | Yes | Yes, server-side only |

The existing helper signature was checked read-only in the current project:
`private.has_business_role(p_business_id uuid, p_roles text[])`.

The proposed SELECT policy uses owner/manager membership and the business ID on each row. It does not trust a client-supplied user ID or role claim. No browser write policies are created.

**Important:** service-role access bypasses RLS. Therefore, every Edge Function or backend using it must independently authenticate the caller where applicable, check current membership and entitlement, and derive the tenant from a trusted database row. Never expose the service-role/secret key to a browser.

## Table design

The companion SQL proposal defines:

- Tenant and requester references: `business_id`, nullable `requested_by`.
- Trigger and lifecycle: `trigger_type`, `status`, `requested_at`, `started_at`, `completed_at`.
- Worker coordination: `attempt_count`, `max_attempts`, `next_attempt_at`, `lease_expires_at`.
- Artifact metadata: server-generated `storage_object_path`, non-secret `manifest`, SHA-256 checksum.
- Safe diagnostics: `error_code` only; detailed exceptions belong in restricted server logs.
- Retention and audit timing: `retention_until`, `created_at`, `updated_at`.
- Duplicate prevention: tenant-scoped `idempotency_key`.

The table intentionally uses text checks rather than a database enum so lifecycle values can evolve through reviewed migrations.

## Constraints and indexes

1. A job references an existing business; deleting a business is restricted while job history exists, preventing accidental orphaning of backup objects.
2. Requester deletion nulls the requester reference without deleting backup history.
3. The object path, if present, must begin with the row's business UUID and a slash.
4. Manifest must be a JSON object; checksum and safe error code have format checks.
5. Attempt counts are bounded.
6. A running job must have a start timestamp and lease expiry.
7. Terminal states must have a completion timestamp.
8. Unique tenant/idempotency key prevents duplicate logical requests.
9. Unique object path prevents two jobs claiming the same object.
10. A partial unique index permits at most one queued/running job per business.
11. A due-queue index supports worker discovery; a tenant-history index supports the owner/manager history screen.

The partial unique active-job index means a new job cannot be inserted while another job for the same tenant remains queued or running. The worker must recover expired leases and transition abandoned jobs before retrying or creating a replacement.

## Worker rules not implemented by this table

- Scheduled worker discovers eligible tenants from trusted subscription/entitlement data; it never accepts a tenant list from a browser.
- Owner-requested flow verifies the JWT and current owner membership before inserting a job.
- Idempotency keys are generated server-side, not accepted as authorization.
- Claiming uses one atomic database operation (for example, a narrowly scoped worker RPC or a transaction with row locking and `SKIP LOCKED`); do not implement claim as separate read-then-update requests.
- The worker derives `business_id` and object path from the claimed row.
- Every state transition is validated server-side; browser users cannot update statuses or paths.
- Retries are bounded, use backoff, and do not create duplicate objects.
- A worker lease expiry is not proof that the previous worker stopped; use a claim token or monotonically increasing attempt/lease generation in the eventual worker protocol to prevent a stale worker from completing a newer attempt.
- The `updated_at` column must be maintained explicitly by trusted worker statements or a reviewed trigger. The proposal deliberately does not add a trigger before trigger-function grants/default privileges are audited.

## Storage and privacy

- Keep the bucket private.
- Store only the exact server-generated object path in this ledger.
- Never store signed URLs in the table or manifest.
- Generate short-lived signed URLs only after checking current membership and subscription entitlement.
- Do not put raw exception text, SQL messages, backup rows, secrets or tokens in `manifest` or `error_code`.

## Important open decisions before implementation

1. Final state-transition diagram, including lease recovery and whether `expired` means retention deletion or an unsuccessful job.
2. Exact idempotency-key scheme for scheduled windows and owner requests.
3. Whether `admin_recovery` belongs in the first release; if not, remove it from allowed trigger values until a separately audited admin role exists.
4. Whether managers may see backup history; current proposal allows it, but restore remains owner-only.
5. Whether a business can be deleted and how its backup objects are securely purged.
6. How to handle a job whose upload succeeded but final database update failed.
7. Whether the final design needs a claim token / lease generation column before implementation.

## Required disposable-project tests

- Anonymous SELECT denied.
- Cashier SELECT denied.
- Owner and manager can read only their own business's jobs.
- Owner A cannot see business B's rows.
- Authenticated users cannot INSERT, UPDATE, DELETE or TRUNCATE jobs.
- Service worker can create/update jobs only from trusted backend code.
- Duplicate idempotency key for a tenant rejected.
- Second active job for the same tenant rejected; independent tenants can each have one.
- Invalid tenant-prefixed object path rejected.
- Invalid manifest, checksum, error code and attempt bounds rejected.
- Running state without a lease rejected.
- Terminal state without completion timestamp rejected.
- User deletion preserves job history and nulls requester.
- Business deletion is restricted while ledger rows exist.
- Expired-lease recovery and stale-worker completion race are tested.
- Storage policy and signed URL access are tested separately; table RLS alone does not secure Storage.

## Production safety statement

No table, policy, index, grant, function, Edge Function, cron, Vault secret, Storage object or live application code was changed by this proposal. The SQL is not approved for production use. It must first be reviewed and exercised in a disposable Supabase project, then adapted to the final worker protocol and current project ACLs.
