# Mini-Mart Cloud — Atomic Backup Worker and Retry Protocol

**Status:** Design proposal only; not applied to any Supabase project.  
**Target branch:** `product-kit-foundation`  
**Date:** 2026-12-30

## Objective

Make backup job processing safe under concurrent scheduler invocations, Edge Function timeouts, worker crashes, network retries and late-arriving responses.

The worker protocol uses database row locking for atomic claims and a per-attempt fencing token so an old worker cannot finalize a job after another worker has reclaimed it.

## Lifecycle

```text
queued (due)
   |
   | atomic claim
   v
running (lease + claim token + generation)
   |                    |
   | success             | transient failure
   v                    v
succeeded          queued (backoff, if attempts remain)
                        |
                        | atomic claim
                        v
                     running
                        |
                        | permanent failure / attempts exhausted
                        v
                      failed

running + expired lease + attempts remain
   -> reclaimed as running with a NEW token and incremented generation

queued/running + attempts exhausted and due/lease expired
   -> failed (attempts_exhausted)
```

## Atomic claim

The worker calls one narrowly scoped database function, not a client-side read followed by an update.

The function:
1. Requires the service-role request context.
2. Selects one due queued job or one running job whose lease expired.
3. Uses `FOR UPDATE SKIP LOCKED` so concurrent workers skip rows another worker is claiming.
4. In the same transaction, changes the row to `running`, increments `attempt_count` and `lease_generation`, issues a fresh random `claim_token`, and sets `lease_expires_at`.
5. Returns the claimed row, including its authoritative `business_id`.

No tenant ID or object path is accepted by the claim function. The worker derives both from the returned row.

The proposed lease range is 30–1,800 seconds. The worker should renew the lease through a separately reviewed token-checked heartbeat if exports can exceed the chosen lease. A heartbeat must not revive a token after it has been superseded.

## Fencing stale workers

Every claim receives:
- `lease_generation`: monotonically increasing integer for that job.
- `claim_token`: fresh unpredictable UUID for that attempt.

Every completion or failure call must present both job ID and current claim token. The database accepts the transition only if:
- job remains `running`;
- token matches the current token;
- lease has not expired;
- for completion, the storage path encodes the same tenant, job, and current generation.

When a lease is reclaimed, the generation increments and token changes. The former worker can no longer update the ledger even if it later finishes its export.

The claim token is an internal worker credential. Never return it to the browser, include it in a customer-facing response, or log it in plaintext.

## Immutable object path per attempt

Use an attempt-specific path:

`<business_uuid>/<yyyy>/<mm>/<job_uuid>/attempt-<lease_generation>.json.gz`

Upload with `upsert=false`. This prevents a late worker from overwriting a newer attempt's object. Only the worker holding the current token can attach an object path to the job row as the successful artifact.

A stale attempt may leave an unreferenced object if it uploaded before discovering that its lease was lost. A separate orphan-reconciliation process should identify objects not referenced by a successful job and delete them only after a safety grace period and strict tenant/path validation. Do not delete based on a client-provided path.

## Completion

The completion function validates:
- current service-role context;
- job ID and current claim token;
- active, unexpired lease;
- tenant/job/generation-specific object path;
- JSON-object manifest;
- SHA-256 checksum format;
- future retention deadline.

It atomically changes the job to `succeeded`, stores the final object path and manifest, records completion time and clears lease/token.

If it returns false because the token is stale or the lease expired, the worker must treat the attempt as superseded. It must not retry completion with a different token or change the job status itself.

## Failure and retry

Failure is recorded only by the current token holder while its lease remains valid.

- Transient failure: return to `queued` if attempts remain; set a server-computed exponential backoff with a cap; clear lease/token.
- Permanent failure or exhausted attempts: set `failed`, completion time and a safe error code; clear lease/token.
- Expired lease: another worker can reclaim if attempts remain.
- Exhausted expired lease: a trusted sweeper marks it failed.

Only allowlisted safe codes such as `source_read_failed`, `storage_upload_failed`, `snapshot_timeout`, `manifest_invalid`, and `attempts_exhausted`. Raw exceptions and SQL messages stay in restricted server logs.

## Upload succeeded but final database update failed

This is an expected distributed-systems failure case. Do not assume the upload and database update can be one transaction.

- Upload to the immutable attempt-specific object path with `upsert=false`.
- Attempt token-checked completion.
- If completion is rejected, leave the object unattached; do not overwrite the current artifact.
- A later orphan reconciler checks object metadata against job records and removes only verified orphan objects after a grace period.
- If the function call times out and the outcome is unknown, read the job row server-side and compare its state/token before deciding whether to retry.

## Required additional safeguards

1. Add a token-checked lease heartbeat before allowing long-running exports.
2. Use database time for all lease comparisons and backoff, never worker device time.
3. Keep the one-active-job-per-business unique index.
4. Set bounded worker concurrency, request timeouts, row/byte caps and total execution budget.
5. Use one consistent database snapshot for related table exports.
6. Store the claim token only in worker memory; never persist it in object metadata or manifests.
7. Keep all worker RPCs non-executable by PUBLIC, anon and authenticated; grant only to service_role after verifying effective privileges.
8. Verify function owner, SECURITY DEFINER status, empty search_path and grants in a disposable project. Service-role checks inside SECURITY DEFINER functions must be tested with actual Edge Function invocation context.
9. Add rate limits and audit events for owner-requested backup creation.
10. Monitor expired leases, retries, orphan objects, backup age and restore-test health.

## Important review note

The companion SQL is a starting proposal, not production-ready migration code. It must be checked for syntax and compatibility with the exact PostgreSQL/Supabase version, schema, role context and grants. In particular:
- Confirm `auth.role()` returns `service_role` for the intended server-side invocation.
- Confirm function ownership and EXECUTE ACLs after migration.
- Review the retry backoff expression and the chosen lease duration against real export runtimes.
- Add a token-checked heartbeat before exports that may exceed a lease.
- Decide whether a dedicated worker role is preferable to service_role.
- Test concurrent claims, stale completion, retry exhaustion, worker crash, duplicate upload and orphan cleanup in a disposable two-tenant project.

## Test matrix

| Scenario | Expected result |
|---|---|
| Two workers claim concurrently | Each gets a different job; no duplicate claim |
| Two workers race for one job | Exactly one receives the current token |
| Worker crashes after claim | Lease expires; later worker reclaims with a new token/generation |
| Old worker completes after reclaim | Completion rejected |
| Old worker reports failure after reclaim | Failure update rejected |
| Upload succeeds but completion times out | Ledger checked; object either referenced by successful current attempt or later reconciled as orphan |
| Transient failure with attempts remaining | Job requeued with bounded backoff |
| Permanent failure | Job becomes terminal failed |
| Attempts exhausted | Expired/queued job becomes terminal failed |
| Tenant A worker tries Tenant B path | Completion rejected |
| Worker submits wrong generation path | Completion rejected |
| Anonymous/authenticated user calls worker RPC | Denied |
| Lease expires during long export | Heartbeat required; stale worker cannot finalize |

## Production safety

No database objects, policies, grants, Edge Functions, cron jobs, Vault secrets, Storage objects or production app code were changed. Do not apply the SQL to production. Implement only after disposable-project tests and explicit production approval.
