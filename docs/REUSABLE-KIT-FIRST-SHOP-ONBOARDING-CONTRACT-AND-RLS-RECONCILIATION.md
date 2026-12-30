# Reusable Kit First-Shop Onboarding — Contract and Policy Reconciliation

**Status:** Design-only contract; not executable SQL, not migration approval, not tested or deployed.  
**Date:** 2026-12-30  
**Branch:** `product-kit-foundation`  
**Scope:** Customer-hosted Reusable Kit v1 only. Mini-Mart Cloud provisioning is separate.

## 1. Decision summary

The first-shop path is a single authenticated RPC backed by a private implementation and a durable request ledger. It creates exactly one new business, its first owner membership, default settings, an initial audit event and a completed ledger result in one PostgreSQL transaction.

The browser supplies only:
- a UUID request key for one logical attempt;
- shop name;
- optional phone;
- optional address;
- only those currency/time-zone values that the final UI and server validation explicitly support.

The browser never supplies or controls an actor ID, owner ID, role, business ID, subscription, entitlement, status, audit actor, timestamps or ledger completion state.

The authenticated identity is captured from `auth.uid()` inside the trusted function path. The returned business UUID is informational; the browser must re-query memberships and may select the shop only after it appears in the authenticated membership result.

## 2. Function ownership and execution boundary

The target public API is `public.create_business_with_owner(...)`, callable by `authenticated` only.

- Public gateway: SECURITY DEFINER, explicit owner `mini_mart_rpc_owner`, fixed empty `search_path`, fully qualified references, strict argument validation, and exact-signature EXECUTE granted only to `authenticated`.
- Private implementation: non-exposed schema, same explicit trusted owner, SECURITY DEFINER only where needed, fixed empty `search_path`, fully qualified references, and EXECUTE restricted to the trusted role.
- Trusted role: NOLOGIN, NOBYPASSRLS, not a tenant-table owner, not granted to anon/authenticated or any login role, and not a member of `supabase_admin` or `service_role`.
- Identity: `auth.uid()` must remain the authenticated caller through the gateway and private call. Never use `current_user` as the customer identity.
- If the hosted migration identity cannot create/assign this role or the JWT context does not propagate correctly, stop. Do not substitute postgres, supabase_admin, table ownership or BYPASSRLS.

The exact supported role-creation and ownership procedure must be proven on a disposable hosted Supabase project before migration SQL is authored.

## 3. Request ledger and idempotency protocol

Use `public.business_onboarding_requests` with a unique constraint on `(user_id, request_key)`. The ledger is not a browser-facing table.

Required logical fields:
- `user_id`: Auth user FK; populated only from `auth.uid()`.
- `request_key`: non-null UUID generated once by the browser for a logical attempt.
- `request_payload`: canonical normalized JSONB containing only accepted profile fields.
- `business_id`: nullable until the transaction has created the shop; FK uses RESTRICT to preserve replay protection.
- server-generated `created_at` and `completed_at`.

No browser SELECT, INSERT, UPDATE or DELETE grants/policies are allowed on the ledger. The private implementation performs only the operations needed for the caller's exact key.

### Transaction sequence

1. Capture `auth.uid()`; reject NULL.
2. Validate non-null request key and normalize each input once.
3. Validate the normalized fields and construct canonical JSONB in a fixed key set.
4. Insert the ledger row with `ON CONFLICT (user_id, request_key) DO NOTHING`.
5. Select the exact `(user_id, request_key)` row `FOR UPDATE`.
6. If stored canonical payload differs, raise a stable conflict error and write nothing further.
7. If `business_id` is already set, return that ID without creating any additional records.
8. Insert the business with creator derived from the captured Auth UID.
9. Insert exactly one owner membership for that same UID and new business.
10. Insert exactly one default settings row.
11. Insert exactly one initial audit event with actor derived from the captured Auth UID.
12. Update the ledger with the new business ID and server completion timestamp.
13. Return the business ID.

All steps must run inside the same database transaction. Any failure—including an injected failure after any individual insert—must roll back the ledger row and all business-side rows together.

The uniqueness conflict serializes concurrent same-user/same-key requests. Under the supported transaction isolation level, a waiting call must read the committed ledger row and either return its completed result or proceed after the first transaction rolls back. Verify this behavior with real concurrent PostgREST requests in the disposable project; do not rely on a unit-only simulation.

### Replay semantics

| Request | Required result |
|---|---|
| Same Auth user, same key, same normalized payload | Return original business ID; no duplicate rows or audit events |
| Same Auth user, same key, different normalized payload | Conflict; no mutation |
| Different Auth users, same UUID key | Independent, isolated requests |
| Same Auth user, distinct key | Create a distinct shop, consistent with the approved multi-shop decision |
| First attempt rolls back, waiting same-key request continues | Exactly one successful creation |
| Client times out after commit | Client reuses original key/payload; server returns original result |

Do not expire or delete ledger rows until replay-protection retention and account-deletion behavior are separately designed. The business FK must not allow deletion to erase the mapping from a previously used key to its created business.

## 4. RLS and SQL privilege dependencies

RLS and SQL grants are separate controls. The trusted role remains subject to RLS; SECURITY DEFINER does not bypass policies for a NOBYPASSRLS role.

Required onboarding-only policy paths:

| Table | Trusted operation | Required policy boundary |
|---|---|---|
| `business_onboarding_requests` | INSERT, SELECT/lock, UPDATE | Trusted role only; row is scoped to the captured Auth UID and exact request key; browser roles have no table access |
| `businesses` | INSERT | Bootstrap exception: no prior membership exists. Permit only the trusted onboarding path, with creator fixed to Auth UID; do not make this a general browser insert path |
| `business_members` | INSERT | Bootstrap exception: only the authenticated creator may be added as owner of the just-created business; no caller-selected user or role |
| `business_settings` | INSERT | Only for the new business created in the same transaction |
| `audit_logs` | INSERT | Actor fixed to Auth UID and business fixed to the newly created business |

The membership helper's recursion-breaking SELECT policy on `business_members` is separate from the onboarding INSERT policy. The root SELECT policy must not call the helper. Onboarding must not depend on an existing membership check before inserting the first membership.

The table-level policy descriptions above are not yet executable predicates. Their exact columns, FK relationships, triggers and RLS semantics must be mapped against the clean Kit schema before SQL is drafted. No blanket trusted-role policy across all application tables is acceptable.

## 5. Input contract and normalization

- Shop name: trim leading/trailing whitespace; reject empty; apply a documented maximum length; reject control characters and values that become empty after normalization.
- Phone: optional; normalize whitespace; enforce a documented length and accepted character policy without assuming every country uses one format.
- Address: optional; trim and bound length; reject control characters.
- Currency: default NGN; allow only an explicit supported-currency list. Do not accept arbitrary currency codes.
- Time zone: default Africa/Lagos; validate against the supported IANA time-zone set.
- Canonical JSONB contains exactly the supported normalized fields, including defaults where they affect shop configuration. Key order must not affect equality; semantically equivalent normalized inputs should replay as the same payload.
- Decide case normalization for shop names explicitly; do not silently lowercase a display name.
- Reject unknown fields rather than storing arbitrary browser JSON.

The final argument names, field lengths, schema column mapping, default values and error codes remain to be reconciled against the actual clean-install schema and current UI. No values should be inferred from production data alone.

## 6. Browser request lifecycle

- Generate a cryptographically secure UUID once when the user starts a logical attempt.
- Keep the key and normalized submitted payload in volatile in-memory attempt state for the request and any explicit retry in the same page session.
- Do not automatically retry in a loop.
- Do not create a new key because a response timed out or the network disconnected.
- If the result is uncertain after reload, re-fetch memberships first. If the new shop is not visible, provide a safe resolution path; do not blindly submit a new key.
- If the user edits details while the prior outcome is uncertain, resolve the original attempt before starting a new key.
- After RPC success, re-query authenticated memberships; only a matching membership row can establish the active tenant.
- Never persist personal shop details or request keys to local/session storage until a separate privacy/storage review approves a specific recovery design.

## 7. Required failure and abuse tests

All tests run only in an isolated disposable hosted Supabase project.

1. Unauthenticated and anon calls are denied.
2. Authenticated caller cannot supply or spoof actor, owner, role, business ID, audit actor or completion timestamp.
3. A user cannot add another Auth user as owner through any RPC argument or forged JSON.
4. The business INSERT bootstrap path cannot be invoked through direct browser table access.
5. The membership INSERT bootstrap path cannot be invoked through direct browser table access.
6. Browser cannot read or mutate another user's ledger row—or any ledger row directly.
7. Same-key/same-payload replay returns one stable business ID.
8. Same-key/payload-mismatch returns conflict and leaves all rows unchanged.
9. Same UUID key used by two different Auth users remains isolated.
10. Distinct keys create distinct shops for the same user.
11. Concurrent same-key requests create one business, one owner membership, one settings row, one audit row and one ledger row.
12. Forced failure after business, membership, settings, audit and ledger writes rolls back all writes.
13. A transaction rollback allows a waiting same-key request to complete once.
14. Missing/invalid request key, blank name, overlong fields, control characters, unsupported currency and invalid timezone are rejected.
15. Auth UID remains the caller through the PostgREST gateway and private implementation.
16. Function owner, SECURITY DEFINER flag, search_path, schema exposure and exact EXECUTE ACLs match the approved model.
17. Effective table privileges, column privileges, RLS policies and default ACLs are inspected after install.
18. Existing owner, cashier and multi-shop flows remain unchanged.

## 8. Migration and installation sequence dependencies

This contract may be implemented only after the clean-install manifest and migration ownership decision are proven. The onboarding migration must not run ahead of:
1. read-only preflight and explicit supported migration identity;
2. schema and FK creation;
3. dedicated trusted-role creation and verified ownership assignment;
4. non-recursive membership root policy;
5. onboarding ledger schema and indexes;
6. narrowly scoped onboarding RLS policies;
7. private implementation and public gateway;
8. exact function/schema grants and PostgREST exposure checks;
9. Auth/session/JWT propagation checks;
10. automated negative, replay, concurrency and rollback tests.

Fresh installation must fail on unknown pre-existing drift rather than silently accepting it. Upgrades require versioned, preconditioned migrations. Re-running an install must not duplicate roles, policies, grants, triggers or business records; the installer must detect and report a partial/unknown state rather than blindly continue.

## 9. Explicit non-goals and release status

- This is not the Mini-Mart Cloud invitation/provisioning flow.
- No subscription, billing, entitlement or platform-admin record is created.
- No business deletion or ledger cleanup is introduced.
- No production SQL, grants, RLS policies, Auth settings or data are changed.
- No disposable project has yet been provisioned or tested by this document.
- The frontend create button remains disabled and `ENABLE_FIRST_SHOP_CREATION=false`.
- No merge, deployment, customer release or publication is authorized.

**Release status: NOT INSTALL-READY.**
