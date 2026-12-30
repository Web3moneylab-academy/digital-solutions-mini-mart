# Mini-Mart Cloud — Backup Job Ledger Security Review

**Status:** Review complete; revised SQL is proposal only.  
**Branch:** `product-kit-foundation`  
**Date:** 2026-12-30

## Executive result

The original ledger proposal had a sound core access model: tenant-scoped history reads for authenticated owners/managers, no browser write policies, and service-role-only server writes. However, its constraints did not fully express the worker lifecycle. It also lacked fields needed by the consolidated claim/heartbeat protocol.

A replacement proposal is available at `docs/sql/BACKUP-JOB-LEDGER-REVISED-PROPOSAL.sql`. It has not been executed or runtime-tested.

## Findings in the earlier proposal

### 1. Claim lifecycle fields were missing from the initial table
The earlier ledger did not declare `claim_token`, `lease_generation`, or `max_runtime_at`; later proposals added them through separate ALTER statements. This split made installation order fragile.

**Resolution:** the revised schema includes all three from table creation.

### 2. Running state was under-constrained
The earlier constraint required a running job to have `started_at` and `lease_expires_at`, but did not require a current claim token or hard deadline. It also did not prevent stale claim fields remaining on non-running rows.

**Resolution:** revised checks require all running-claim fields together and require non-running rows to have no live claim fields.

### 3. Successful state did not require a complete artifact record
The earlier schema allowed a job to be marked succeeded without a path, manifest, checksum, retention date or completion timestamp.

**Resolution:** revised checks require those fields for succeeded jobs and prevent retention dates on non-success states.

### 4. Missing worker query index
The earlier schema indexed queued jobs but not expired running leases.

**Resolution:** revised schema adds a partial index for running lease expiry and hard deadline. Query-plan verification is still required.

### 5. Requester semantics were not explicit
An owner-manual job could have a null requester even though the API is intended to be owner-requested.

**Resolution:** revised schema requires `requested_by` for `owner_manual`. Scheduled jobs may have no requester.

### 6. Path constraint was only a prefix check
The earlier tenant prefix constraint did not reject path traversal segments.

**Resolution:** revised check rejects any path containing `..` and requires the tenant prefix. The completion RPC must still enforce the exact canonical path from the job ID and current generation; the table check alone is not sufficient.

## Access-control assessment

- RLS is enabled.
- Authenticated users receive SELECT only.
- The SELECT policy delegates tenant membership to the existing `private.has_business_role(business_id, ['owner','manager'])` helper.
- No browser INSERT, UPDATE or DELETE policies are created.
- Browser roles are explicitly denied TRUNCATE, REFERENCES and TRIGGER.
- `service_role` receives CRUD privileges for trusted server-side worker operations and bypasses RLS by design. It must never be exposed to a browser or ordinary client.
- The helper's schema usage, function EXECUTE grant, owner, security mode and search_path must be rechecked in the disposable environment.

## Remaining design decisions

1. **Admin recovery:** define which authenticated human administrator may request this trigger and how that authorization is verified. Do not treat a client-supplied `trigger_type='admin_recovery'` as authorization.
2. **Scheduled idempotency:** define a deterministic schedule-window key (for example, tenant + backup schedule + UTC date/hour) so scheduler retries do not create duplicate jobs.
3. **One active job per tenant:** current partial unique index permits only one queued/running job per business. Confirm this is acceptable for manual requests and scheduled jobs; otherwise define safe coalescing rather than removing the constraint casually.
4. **Expired status:** decide whether `expired` means retention expiry or a job that timed out. Prefer job execution exhaustion to become `failed`; reserve backup retention expiry for a separate retention model.
5. **Updated timestamp:** decide whether a trigger or every write RPC will maintain `updated_at`. The worker protocol currently updates it explicitly.
6. **Requester deletion:** `ON DELETE SET NULL` preserves backup history when an Auth user is deleted. Confirm this is the desired audit retention behavior.

## Disposable-project acceptance checklist

- [ ] Create table and indexes on a fresh disposable project.
- [ ] Confirm RLS is enabled and authenticated SELECT is filtered by tenant.
- [ ] Confirm anon cannot read or write.
- [ ] Confirm authenticated cannot insert/update/delete or truncate.
- [ ] Confirm Tenant A cannot read Tenant B history.
- [ ] Confirm manager visibility matches the product decision.
- [ ] Confirm service_role can execute worker RPCs and has only required table privileges.
- [ ] Test every valid/invalid state transition against the constraints.
- [ ] Test duplicate idempotency keys and one-active-job-per-tenant behavior.
- [ ] Test claim, heartbeat, reclaim, completion, failure and exhausted attempts together.
- [ ] Inspect effective ACLs, function ownership, helper grants, default privileges and security advisors.
- [ ] Record query plans for due-job and expired-lease selection.

## Production boundary

This review and replacement proposal are documentation only. No SQL has been applied to production or to any Supabase project. Do not execute the replacement until the worker protocol, requester authorization, index plans and all lifecycle transitions have been validated in a disposable environment.
