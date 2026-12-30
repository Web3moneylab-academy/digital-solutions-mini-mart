# First-Shop Onboarding Idempotency — Security Design

**Status:** design/proposal only; not tested or deployed.  
**Branch:** product-kit-foundation.

## Decision

Use a caller-scoped UUID request key with a unique database constraint on (user_id, request_key). The browser generates one key for one logical shop-creation attempt and reuses that same key if the response is lost or the request must be retried.

The authenticated user ID is derived only from auth.uid(). A request key is not a password, session token, authorization credential, or business selector.

## Proposed ledger

public.business_onboarding_requests stores:
- user_id: verified Auth user, FK to auth.users.
- request_key: client-generated UUID, unique only within that user.
- request_payload: normalized JSONB containing the accepted shop profile fields.
- business_id: resulting shop, initially null inside the transaction.
- created_at and completed_at: server timestamps.

A unique constraint on (user_id, request_key) serializes concurrent requests. No browser SELECT/INSERT/UPDATE/DELETE grants or RLS policies are provided. The table is accessed only by the narrowly scoped SECURITY DEFINER onboarding RPC.

The business FK uses RESTRICT so deleting a shop cannot silently erase the record that protects its request key from being replayed into a second shop. A separate, explicit retention/deletion policy must be decided before any cleanup job is introduced. Auth-user deletion cascades the user's request records.

## RPC transaction protocol

1. Verify the session using auth.uid(); reject null identity and null request key.
2. Normalize and validate all supplied shop fields.
3. Build a canonical JSONB payload from those normalized values.
4. Insert the request row with ON CONFLICT (user_id, request_key) DO NOTHING.
5. Select that user's row for the key FOR UPDATE.
6. If the stored payload differs, reject key reuse with different input.
7. If a business ID is already present, return it without creating any records.
8. Otherwise create the business, owner membership, settings and audit event.
9. Update the request row with the resulting business ID and completion timestamp.
10. Return the business ID.

All operations occur in one PostgreSQL transaction. If any insert or update fails, the request row and shop creation both roll back. For two concurrent calls with the same user/key, the unique index makes the second insert wait for the first transaction. After the first commits, the second reads the completed row and returns the same business ID. If the first rolls back, the waiting call can insert and perform the creation itself.

## Payload mismatch

Reusing a request key with different normalized shop details must fail closed. It must not silently edit the existing shop or create a second one. The client must create a new key only when the user intentionally begins a new shop-creation attempt.

## Client behavior

- Generate a UUID once when the user starts a new logical attempt.
- Retain that key for the pending attempt and any retry after timeout, network interruption or unknown outcome.
- Do not generate a fresh key just because the first response timed out.
- Do not retry automatically in a loop.
- If the user edits any submitted field after a failed/uncertain attempt, first query membership and/or retry the original payload with its original key to resolve the outcome. Only after the original attempt is known to have completed or failed should a changed payload use a new key.
- On RPC success, re-fetch memberships and select the created shop only if it appears in the authenticated membership result.
- The returned UUID is a result identifier, never proof of authorization.

## Important limitations

- The ledger protects retries using the same key. It does not prevent a user from deliberately starting two different requests with two different keys and creating two shops. If product policy is “one shop only” for a Kit installation, enforce that separately in the RPC under a concurrency-safe database constraint/lock after deciding whether multi-shop support is allowed.
- The draft allows a user to create multiple shops using distinct keys. That is compatible with the current multi-shop membership picker, but the first-owner Kit product policy must explicitly confirm it.
- The key should be generated with a cryptographically secure UUID implementation supported by the browser runtime; do not use timestamps or Math.random().
- Do not log raw request keys or full personal shop details unnecessarily.
- No cleanup/expiry of request rows should be implemented until the replay-protection retention policy is agreed.

## Disposable-project test matrix

1. First request creates exactly one business, one owner membership, one settings row, one audit row and one completed ledger row.
2. Same user + same key + same payload returns the original business ID and creates no additional rows.
3. Same user + same key + changed normalized payload is rejected and changes nothing.
4. Different users + same UUID key create independent requests and cannot see each other's ledger rows.
5. Two concurrent identical requests create one shop and return the same ID to both callers.
6. First transaction rollback allows a waiting retry to complete exactly once.
7. Inject failure after business insert, membership insert, settings insert, audit insert and ledger completion; each failure rolls back the whole transaction.
8. Null key and unauthenticated calls are rejected.
9. Direct browser access to the ledger table is denied for anon and authenticated.
10. A deleted shop cannot be recreated by replaying its old request key because the FK restricts deletion.
11. A new key creates a distinct shop, confirming the multi-shop policy.
12. Verify function owner, SECURITY DEFINER, empty search_path, fully qualified references, EXECUTE ACLs, and actual PostgREST behavior.

## Release gate

The revised SQL remains a draft ending in ROLLBACK. Do not install it in production or enable the frontend. Run the full test matrix in a disposable Supabase project first, then reconcile migration ordering, grants/default ACLs, schema ownership and the agreed multi-shop policy.
