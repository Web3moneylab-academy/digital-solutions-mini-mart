# Reusable Kit Trusted-Role Grant Manifest

**Status:** Proposed least-privilege manifest; documentation only; not executable SQL.  
**Branch:** product-kit-foundation  
**Date:** 2026-12-30  
**Safety:** No database changes, migrations, merge, deployment, or release are authorized.

## 1. Purpose

This document translates the reconciled function-to-table operation matrix into a least-privilege checklist for the proposed mini_mart_function_owner role.

The disposable PostgreSQL 17.12 test proved that the role can be created with restricted attributes, assumed by postgres through a non-admin SET-only membership, own functions, and remain subject to RLS when it is neither a table owner nor BYPASSRLS. It did not validate this complete table/function matrix.

The role is a trusted execution principal, not an application user. It must never be granted to anon, authenticated, service_role, or a human login. The only intended member is the migration executor postgres, with ADMIN FALSE, INHERIT FALSE, SET TRUE.

## 2. Role attributes and ownership

| Attribute | Required steady state |
|---|---|
| LOGIN | NO |
| INHERIT | NO |
| SUPERUSER | NO |
| CREATEDB | NO |
| CREATEROLE | NO |
| REPLICATION | NO |
| BYPASSRLS | NO |
| Membership in supabase_admin/service_role | None |
| Membership granted to browser roles | None |
| Owns tenant tables, sequences, or schemas | No |
| Owns reviewed trusted RPC gateways and private implementations | Yes |
| Owns Auth profile trigger | No; separate design |

Membership from postgres must be ADMIN FALSE, INHERIT FALSE, SET TRUE. This lets the migration executor assume the role without inheriting its privileges or gaining authority to grant the role to others.

## 3. Schema privileges

The role requires USAGE on schemas containing its functions and referenced application objects. It should not retain CREATE on application schemas in steady state.

The disposable ownership-transfer test granted USAGE and CREATE on an isolated probe schema before transferring function ownership. It did not test revoking CREATE after transfer. Therefore:

- Treat schema CREATE as a migration-time capability that may be required to transfer ownership.
- Intended sequence: grant temporary CREATE on the exact schema, transfer only reviewed function signatures, revoke CREATE immediately, then assert no effective CREATE in steady state.
- This grant/revoke sequence and continued function operation after revocation remain a required disposable-project proof.
- Do not grant broad CREATE on public or private permanently.
- Keep private outside PostgREST exposed schemas.
- Confirm whether the functions need USAGE on auth and EXECUTE on auth.uid(); verify effective privileges rather than assuming.

## 4. Table privilege manifest

These are the maximum candidate SQL privileges implied by the reconciled function-operation adjacency. Exact column lists must be derived from final SQL bodies, including SELECT expressions, WHERE/locking columns, RETURNING clauses, trigger side effects, and UPDATE targets.

| Table | Candidate privileges for trusted role | Function use | Required RLS policy shape |
|---|---|---|---|
| business_members | SELECT, INSERT | Membership helper; onboarding owner-membership insert | SELECT root policy targeted to this role must not call the helper. INSERT only for onboarding bootstrap, bound to auth.uid() and the new business. |
| business_onboarding_requests | SELECT, INSERT, UPDATE | Idempotent onboarding ledger | Rows scoped to user_id = auth.uid(); validate request key and canonical payload in function body. |
| businesses | INSERT; narrowly required SELECT columns if RETURNING/readback requires them | Onboarding | Bootstrap INSERT only; creator derived from auth.uid(). |
| business_settings | INSERT | Onboarding | Bootstrap INSERT only, tied to the newly created business. |
| products | SELECT, INSERT, UPDATE | Checkout, save, archive, void | Existing-business policies require helper-approved membership and exact tenant scope. No DELETE. |
| sales | SELECT, INSERT, UPDATE | Checkout and void | Insert and read/update paths scoped to business; void requires row lock and status checks. No DELETE. |
| sale_items | SELECT, INSERT | Checkout and void | Bind sale, product, and business IDs to the same tenant; SELECT scoped through parent sale/business. No UPDATE/DELETE. |
| stock_movements | INSERT | Checkout, save, void | Insert only, with business, product, and actor derived/validated server-side. No SELECT/UPDATE/DELETE unless proven necessary. |
| audit_logs | INSERT | Onboarding and business operations | Actor derived from auth.uid(); business scope validated by function. No SELECT/UPDATE/DELETE unless proven necessary. |
| expenses | None | No trusted expense RPC in v1 | Keep the separately reviewed browser INSERT/SELECT policies; no trusted role policy. |
| profiles | None | Not part of business RPCs | Auth trigger has a separate owner/security/RLS design. |
| Other tables | None | No documented v1 dependency | Add to dependency graph and review before granting. |

This is a table-level upper bound, not permission to issue blanket grants. Prefer column-level grants where practical. Remove stale column ACLs before regranting. No trusted role grant may include DELETE, TRUNCATE, REFERENCES, or TRIGGER. No sequence privilege is currently justified by the UUID-based schema draft.

## 5. RLS policy manifest

Every trusted table grant must have a matching explicit policy targeted to mini_mart_function_owner. A grant without a policy does not authorize rows; a policy without the SQL privilege does not authorize the operation.

### Membership root

- business_members SELECT: the trusted-role root policy must be independent of the membership helper.
- This gives the trusted role visibility of membership rows under RLS. The role must remain NOLOGIN, ungranted to application roles, and own only audited authorization-enforcing functions.
- The helper derives the user exclusively from auth.uid(), reads the exact (business_id, auth.uid()) pair, and returns only a boolean.
- It must reject null identity/business and invalid role values; it must not list members or accept an arbitrary user ID.
- If browser RLS expressions require EXECUTE on this helper, treat it as a narrow boolean oracle and test arbitrary business IDs and information leakage.

### Onboarding bootstrap

- Ledger SELECT/INSERT/UPDATE policy binds records to the authenticated caller's auth.uid().
- Initial business INSERT cannot require an existing membership in that business.
- Owner-membership INSERT, settings INSERT, and audit INSERT are restricted to the trusted role and atomic onboarding path.
- Bootstrap policies must not become a general create-business bypass.

### Existing-tenant operations

Trusted-role policies on products, sales, sale_items, stock_movements, and audit_logs require helper-approved membership for the exact business and operation. For UPDATE, use both USING and WITH CHECK; ensure business_id cannot be reassigned. Keep policies command-specific and avoid broad all-command policies.

### Exclusions

- No trusted role policy for expenses or profiles in v1.
- No trusted role DELETE policy.
- No policy that calls the membership helper from the trusted business_members SELECT root.
- No policy that uses caller-supplied actor/user IDs as authority.
- No TO PUBLIC trusted policy.

## 6. Function EXECUTE manifest

| Function class | Owner | PUBLIC | anon | authenticated | trusted role |
|---|---|---:|---:|---:|---:|
| Public RPC gateways: onboarding, checkout, save, archive, void | mini_mart_function_owner | No | No | Yes, exact reviewed signatures only | Owner |
| Private business implementations | mini_mart_function_owner | No | No | No | Owner / exact internal call path |
| Membership boolean helper | mini_mart_function_owner | No | No | Only if required by RLS policy expressions | Owner |
| Trigger/internal helpers | Separate reviewed owner | No | No | No | Only if explicitly justified |
| Auth profile trigger function | Separate owner, not this role by default | No | No | No | No |
| Timestamp trigger function | Separately reviewed owner/execution path | No direct browser EXECUTE | No | No | Only if required |

The role's own global default function ACL should revoke EXECUTE from PUBLIC. Do not add authenticated as a default grantee. Every public wrapper and policy helper receives an explicit grant only after its signature and body are reviewed. Verify effective privileges for PUBLIC, anon, authenticated, service_role, and the trusted role.

## 7. Function-to-table operation cross-check

- create_business_with_owner: onboarding ledger SELECT/INSERT/UPDATE; businesses INSERT; business_members INSERT; business_settings INSERT; audit_logs INSERT.
- checkout_sale: business_members helper SELECT; products SELECT/UPDATE; sales INSERT; sale_items INSERT; stock_movements INSERT; audit_logs INSERT.
- save_product: business_members helper SELECT; products SELECT/INSERT/UPDATE; stock_movements INSERT when stock changes; audit_logs INSERT.
- archive_product: business_members helper SELECT; products SELECT/UPDATE; audit_logs INSERT on first transition.
- void_sale: business_members helper SELECT; sales SELECT/UPDATE; sale_items SELECT; products SELECT/UPDATE; stock_movements INSERT; audit_logs INSERT.

Reconcile actual SELECT FOR UPDATE, INSERT RETURNING, ON CONFLICT, UPDATE targets, trigger effects, and FK behavior. Any additional referenced table or operation is a release blocker until this manifest and the RLS graph are updated.

## 8. Required verification

After implementation on a disposable project, verify:

1. The role has exactly the attributes and memberships in section 2.
2. It owns only reviewed trusted functions, never tenant tables or schemas.
3. It has schema USAGE but no steady-state schema CREATE.
4. It has no effective DELETE, TRUNCATE, REFERENCES, TRIGGER, or unneeded sequence privileges.
5. Table and column privileges match section 4 exactly.
6. Each granted operation has a matching role-targeted RLS policy; no recursive policy graph exists.
7. Cross-tenant and revoked-membership attempts fail for every function.
8. PUBLIC/anon cannot execute trusted functions; authenticated can execute only exact public gateways and any separately approved membership helper.
9. The SECURITY DEFINER gateway preserves the original JWT auth.uid() through private implementation and helper calls.
10. The role remains subject to RLS and cannot access unrelated tables or secrets.
11. Auth trigger and timestamp trigger behavior is tested separately.
12. A second migration-created function does not acquire unintended PUBLIC EXECUTE.

Use catalog ownership, ACL, membership, and effective privilege checks. Do not accept a text-only review of GRANT statements.

## 9. Open proof items

- Test temporary schema CREATE, function ownership transfer, then revoke CREATE and verify the role retains function operation but cannot create new schema objects.
- Confirm actual grants on auth.uid() and schema USAGE required by SECURITY DEFINER functions.
- Validate every operation in this manifest against final function bodies and column-level dependencies.
- Validate trusted-role policies with the full membership helper and real PostgREST JWT context.
- Decide whether the all-membership trusted SELECT root is acceptable or use a protected authorization relation.
- Design Auth profile trigger ownership and signup failure semantics independently.
- Validate tenant-composite product references or retain strict RPC checks with negative cross-tenant tests.

**Release remains blocked.** This manifest is a design artifact, not executable SQL. No role, grant, policy, function, migration, production resource, or customer installation was changed.


## 10. Temporary schema CREATE lifecycle proof — 2026-12-30

A separately approved transaction-only test on MiniMart-Disposable-Validation (PostgreSQL 17.12) closed the schema CREATE lifecycle proof:

1. Created the restricted mini_mart_function_owner role and granted postgres SET-only membership (ADMIN FALSE, INHERIT FALSE, SET TRUE).
2. Created an isolated probe schema and temporarily granted the dedicated role USAGE and CREATE.
3. Created a SECURITY DEFINER function while acting as the dedicated role and explicitly granted EXECUTE to authenticated.
4. Revoked CREATE from the dedicated role while retaining USAGE.
5. Confirmed the role had no effective schema CREATE and retained schema USAGE.
6. Attempted to create another function while acting as the dedicated role. PostgreSQL denied the operation for insufficient privilege, as expected.
7. Invoked the pre-existing SECURITY DEFINER function as authenticated after CREATE was revoked. It executed successfully and returned the expected value (42).

The entire transaction rolled back. Read-only verification confirmed the role, schema, probe function, and dedicated-role default ACL entries were absent.

**Design consequence:** the proposed temporary-privilege sequence is technically feasible on this disposable PostgreSQL 17.12 environment: grant CREATE only for the ownership-transfer/create phase, revoke it immediately, retain USAGE, and assert no effective CREATE in steady state. This proof covers the isolated schema/function case only. It does not validate the full application migration, all function dependencies, or customer environments.

No persistent changes, application migrations, production changes, merge, deployment, or release occurred.
