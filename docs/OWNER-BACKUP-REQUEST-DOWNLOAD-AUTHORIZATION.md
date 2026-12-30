# Mini-Mart Cloud — Owner Backup Request and Download Authorization

**Status:** Security design proposal only; not implemented or tested.  
**Branch:** `product-kit-foundation`  
**Date:** 2026-12-30

## 1. Security objective

Allow a shop owner to request a backup and download a completed backup without allowing the browser to choose another tenant's data or arbitrary Storage objects.

A supplied `business_id`, `job_id`, idempotency key or object path is never authorization. The server must verify the caller's identity, current membership, role, entitlement and job-to-tenant relationship on every privileged request.

## 2. Trust boundaries

- Browser: holds the user's normal Supabase access token; may select a shop and request an operation. It never receives a service-role/secret key, worker claim token, raw Storage object path, or scheduler secret.
- Owner API Edge Function: validates the user JWT and performs current membership/entitlement checks using trusted server-side database access.
- Worker: separate server-only component. It claims jobs and exports data. It does not accept browser-supplied tenant IDs as authority.
- Database: job ledger is authoritative for job ownership, state and artifact path.
- Storage: private bucket. Browser users receive no direct list/read policy for backup objects.

## 3. Owner-request endpoint

Proposed endpoint: `POST /functions/v1/request-business-backup`.

### Authentication

1. Require a valid user access token in the Authorization header.
2. Validate the token with Supabase Auth (for example, server-side `auth.getUser(accessToken)`); do not trust decoded, unverified JWT contents.
3. Reject missing, invalid, expired or anonymous sessions.
4. Use the verified user ID from Auth as the sole caller identity.
5. Configure gateway JWT verification where supported, but still perform explicit current-user validation in the function. Gateway validation is not a substitute for authorization.

### Request body

Allowed client fields:
- `business_id`: the shop the user is currently selecting.
- `request_key`: random UUID used only to deduplicate retries of the same user request.

Forbidden client fields:
- `requested_by`, `role`, `status`, `trigger_type`, `attempt_count`, `claim_token`, `lease_generation`, `storage_object_path`, `manifest`, `checksum_sha256`, `retention_until`, plan/entitlement values or arbitrary export filters.

The request key is not a credential and must never bypass membership checks. Scope idempotency to the verified user and business (for example, server-generated key material derived from user ID + business ID + request key, or a separate request table). Do not use a global client-controlled key as the sole idempotency key.

### Authorization sequence

1. Validate request shape, UUID formats and body-size limit.
2. Verify the access token and obtain `auth.uid()`.
3. Query current `business_members` membership for that user and requested business using the trusted server client.
4. Require role `owner`. Manager and cashier requests are denied by default.
5. Query the authoritative subscription/entitlement record server-side; require active backup entitlement, available manual-backup quota, and any applicable size/frequency limits.
6. Enforce per-user/business rate limits and idempotency.
7. Create or return the matching logical job using server-controlled values:
   - `business_id` from the authorized membership check;
   - `requested_by` from verified Auth identity;
   - `trigger_type='owner_manual'`;
   - `status='queued'`;
   - server-generated idempotency key;
   - no client-controlled artifact path or worker state.
8. Return only a minimal safe job representation: `id`, `status`, `requested_at`, and optionally a user-safe message.

If authorization, quota or job creation fails, do not return another tenant's existence, job status or artifact metadata. Use a generic not-found/forbidden response where revealing tenant existence is unnecessary.

## 4. Backup history

The current proposed ledger RLS policy permits owner and manager users to read their own tenant's job history. This is a product-policy decision and must be tested with two tenants.

- Tenant A must never see Tenant B jobs, even if it knows a job UUID.
- Cashier history access is denied by default.
- History responses must not expose claim tokens, internal error text, raw Storage paths, signed URLs or backup payloads.
- Safe fields may include job ID, status, request/completion timestamps, backup size/count summaries and a sanitized error code/message, subject to privacy review.

If the frontend uses direct table reads under RLS, verify the policy with actual authenticated sessions. If history is served by an Edge Function, repeat membership checks server-side.

## 5. Owner download endpoint

Proposed endpoint: `POST /functions/v1/create-backup-download`.

### Request body

Only:
- `job_id`: UUID of the completed backup job.

Do not accept:
- `business_id` as authorization;
- `storage_object_path`;
- bucket name;
- arbitrary filename or URL;
- a client-supplied expiry duration.

### Authorization and resolution sequence

1. Validate the user session as described above.
2. Fetch the job row by `job_id` using the trusted server client.
3. If no row exists, return a generic not-found response.
4. Derive `business_id` from the fetched job row, not the request.
5. Query current membership for the verified user and that derived business.
6. Require current role `owner`; managers and cashiers are denied by default.
7. Check current backup/download entitlement and any retention or legal hold.
8. Require `status='succeeded'`, non-null completion time, path, manifest, checksum and retention deadline; require `retention_until > now()`.
9. Validate that the path matches the canonical expected layout and matches the job ID, business ID and successful lease generation. Never accept a path from the browser.
10. Use a server-only Storage client to create a signed URL for that exact object in the fixed private bucket. Use a short server-chosen expiry (proposed 60 seconds; tune after usability/security testing).
11. Return the signed URL once, with no other tenant metadata. Do not store it in the ledger, analytics or logs.

The signed URL is a bearer capability: anyone who obtains it can use it until it expires. Therefore, never log it, never include it in analytics, keep its lifetime short, and avoid caching the response. Once issued, a signed URL may remain usable until expiry even if membership is revoked; the short expiry bounds this residual access window.

## 6. Storage policy

- Bucket remains private.
- Do not create browser SELECT or LIST policies for backup objects.
- Do not expose a service-role/secret key to browser code.
- All object creation, signing, deletion and restore reads happen in trusted server-side code.
- The service-role client must use only the fixed bucket and the exact ledger-derived object key.
- Never accept arbitrary bucket names or Storage paths from request payloads.
- Keep customer-uploaded files and backup artifacts in separate buckets or clearly separate policy domains.
- Test direct Storage REST requests as anon, cashier, manager and owner; table RLS does not automatically secure Storage.

## 7. Revocation and race handling

- Membership must be rechecked on every request; do not rely on a cached browser role or stale JWT app metadata.
- If membership is revoked after a request is accepted but before the worker runs, the queued job policy must be explicit. Recommended default: worker rechecks that the business still exists and backup entitlement is active before export; it does not rely on the original requester remaining an owner if the business itself remains subscribed.
- For download, recheck current owner membership immediately before signing.
- A signed URL already issued cannot generally be recalled; short expiry is the mitigation.
- If a job is no longer retained, has been deleted, or its object is missing, do not issue a link.
- Rate-limit request and download endpoints by verified user and business. Use database-backed quotas/counters for durable enforcement rather than in-memory function state.

## 8. Safe response contract

Owner request success:
```json
{
  "job": {
    "id": "server-generated-job-uuid",
    "status": "queued",
    "requested_at": "timestamp"
  }
}
```

Download success:
```json
{
  "download_url": "short-lived-signed-url",
  "expires_in": 60
}
```

These are illustrative response shapes, not implemented API contracts. Never return claim tokens, internal Storage paths, service credentials, SQL errors or backup contents.

## 9. Required tests

| ID | Scenario | Expected result |
|---|---|---|
| AUTH-01 | Missing/invalid/expired JWT | Denied |
| AUTH-02 | Anonymous session | Denied |
| AUTH-03 | Owner A requests backup for A | One authorized job created |
| AUTH-04 | Owner A requests backup for B | Denied; no B job details disclosed |
| AUTH-05 | Manager or cashier requests manual backup | Denied by default |
| AUTH-06 | Owner has been removed from membership | New request denied |
| AUTH-07 | Owner supplies forged `requested_by` or role | Ignored/rejected; identity comes from Auth |
| AUTH-08 | Owner supplies forged status, path or entitlement | Ignored/rejected |
| AUTH-09 | Duplicate request key repeated by same owner | Same logical request returned; no duplicate job |
| AUTH-10 | Same request key used by another user or tenant | Does not collide or grant access |
| DL-01 | Owner A downloads successful A job | Short-lived link for exact A object |
| DL-02 | Owner A supplies B job UUID | Denied; no B object details |
| DL-03 | Manager/cashier requests download | Denied by default |
| DL-04 | Job is queued/running/failed/expired | No link issued |
| DL-05 | Job path is null, malformed or mismatched | No link issued; security event recorded |
| DL-06 | Object missing from Storage | No link issued |
| DL-07 | Retention deadline passed | No link issued |
| DL-08 | User membership revoked before download | Denied |
| DL-09 | Signed URL used after expiry | Access denied |
| DL-10 | Caller guesses Storage path and calls Storage API directly | Access denied |
| DL-11 | Owner downloads same job repeatedly | Rate/quota policy enforced; no cross-tenant access |
| LOG-01 | Inspect function logs and error responses | No service key, claim token, signed URL or backup payload logged |
| ENT-01 | Subscription inactive or quota exhausted | Request denied without creating a job |

## 10. Implementation gates

Before coding:
1. Confirm final table and column names against the revised ledger SQL.
2. Decide whether managers can see history (current proposal says yes) while downloads remain owner-only.
3. Define subscription entitlement schema and manual-backup quota semantics.
4. Decide whether owner-request idempotency uses a dedicated request table or a namespaced ledger key.
5. Decide policy for queued jobs if the requester loses owner membership after job creation.
6. Confirm the exact Supabase Edge Function Auth/Storage SDK patterns against current docs.

Before pilot:
- Implement in a disposable project only.
- Pass all authorization, tenant-isolation, direct-Storage and signed-link expiry tests.
- Verify no service-role key reaches browser bundles or logs.
- Run security advisors and inspect effective grants.
- Obtain explicit approval before any production change.

## Production boundary

This document is design only. No Edge Function, Storage policy, database object, cron, Vault secret or production application code was changed. The existing production backup remains single-business and is not the proposed multi-tenant Cloud implementation.
