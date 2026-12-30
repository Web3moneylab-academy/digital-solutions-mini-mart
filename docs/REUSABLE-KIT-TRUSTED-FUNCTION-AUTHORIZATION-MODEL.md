# Reusable Kit Trusted-Function Authorization Model

**Status:** Architecture proposal for review — not executable SQL and not approved for installation.  
**Date:** 2026-12-30  
**Branch:** `product-kit-foundation`  
**Resolves:** Draft reconciliation blockers B1, B2 and B3, subject to disposable-project proof.  
**Safety boundary:** No SQL was executed. No Supabase project, production data, grants, roles, policies, migrations, or deployed application was changed.

## 1. Decision sought

Adopt a dedicated, non-login, non-table-owner, `NOBYPASSRLS` role (proposed name `mini_mart_rpc_owner`) as the owner of the trusted SECURITY DEFINER entry points and their private implementations, **only if** the exact customer-hosted migration identity can create and assign this role in a disposable Supabase project.

The role must not:
- have LOGIN, SUPERUSER, BYPASSRLS, CREATEDB, CREATEROLE, REPLICATION, or membership in `supabase_admin` or `service_role`;
- own tenant/application tables or schemas;
- be granted to browser-facing roles or any human login;
- receive TRUNCATE, REFERENCES, TRIGGER, schema CREATE, or unrelated object privileges.

The role receives only the table privileges and RLS policy paths required by the reviewed function operation matrix below. It remains subject to RLS.

**Fail closed:** If role creation, ownership assignment, or the policy model cannot be proven on the supported hosted migration identity, do not fall back to `postgres`, `supabase_admin`, table ownership, or `BYPASSRLS`. Reconsider the deployment architecture instead.

## 2. Three independent authorization layers

1. **Caller identity:** trusted functions obtain the caller exclusively from `auth.uid()`. They reject NULL identity. They do not accept a user ID, role, or actor ID from the browser as authority.
2. **Tenant and business role:** each operation checks that the current caller has the required role in the exact `p_business_id`. Roles are operation-specific: checkout accepts owner/manager/cashier; product save/archive and sale void accept owner/manager; onboarding creates an owner membership for the authenticated caller only.
3. **SQL execution and RLS:** the function owner role supplies narrowly scoped SQL privileges. RLS policies targeted to that non-login role authorize only the table operations required by trusted functions. Function-body authorization remains mandatory; a policy granting the trusted role access is not a substitute for caller authorization.

A caller's membership in one business never authorizes access to another business. Every read, lock, update, and insert involving tenant data must be scoped to the business ID and validated against the caller's current membership.

## 3. Non-recursive membership lookup

### Recommended pattern

Use a small private helper, conceptually named `private.current_user_has_business_role(p_business_id, p_allowed_roles)`, with these properties:

- SECURITY DEFINER, owned by `mini_mart_rpc_owner`, fixed empty `search_path`, fully qualified object references.
- Derives the only user identity from `auth.uid()`; it accepts no user ID argument.
- Rejects NULL caller identity, NULL business ID, empty/invalid role arrays, and role values outside the fixed application role set.
- Queries `public.business_members` for the exact pair `(p_business_id, auth.uid())` and tests the stored role against the allowed set.
- Returns only a boolean; it never returns membership rows or another user's identity.
- Has no dynamic SQL and no caller-controlled schema/table names.
- Is not exposed through PostgREST. If authenticated users need EXECUTE so RLS expressions can call it, treat the boolean result as a deliberately narrow membership oracle and test its information disclosure boundary. Do not add a user-ID parameter or a function that lists memberships.

The `business_members` table must have a dedicated SELECT policy targeted only to `mini_mart_rpc_owner` that permits the helper to read membership facts without calling the helper again. This trusted-role policy is the recursion break. It is safe only if the role is genuinely non-login, is never granted to browser roles, and the only functions it owns are reviewed, fixed-search-path, authorization-enforcing functions.

The browser-facing `authenticated` policy on `business_members` remains separate: users can read their own membership row; owners/managers can read membership rows within businesses where the helper confirms their own manager/owner role. That policy may call the helper, but the helper's query runs as `mini_mart_rpc_owner` and hits the trusted-role SELECT policy, not the authenticated policy. This is the key non-recursive path.

### Important limitation

A `TO mini_mart_rpc_owner USING (true)` policy on `business_members` grants that role visibility of all membership rows. It is not acceptable if the role can be assumed by a login, granted to `authenticated`, or used by arbitrary functions. Keep it non-login and ungranted; limit ownership to the audited functions; use the helper only to query the caller's exact membership; and prove with catalog inspection and negative tests that no untrusted principal can assume the role or invoke an unrestricted data-returning function.

If this trust boundary is considered too broad, use a separate protected membership-authorization relation maintained transactionally with membership changes, or redesign the membership lookup mechanism. Do not try to solve recursion by making the role a table owner or granting BYPASSRLS.

## 4. Trusted function entry-point boundary

The cleanest boundary for v1 is:

- Public schema contains only the intended RPC entry points used by the browser.
- Each public entry point is a minimal SECURITY DEFINER gateway owned by `mini_mart_rpc_owner`; it rejects unauthenticated calls and delegates to the corresponding private implementation.
- Public entry points have fixed empty `search_path`, fully qualified calls, strict argument validation, and explicit EXECUTE grants to `authenticated` only. Revoke EXECUTE from PUBLIC and `anon` for every exact signature.
- Private implementations and internal helpers are in a non-exposed schema. Their EXECUTE grants are limited to `mini_mart_rpc_owner` (and any other explicitly justified trusted role); authenticated and anon cannot invoke them directly.
- The role owns functions, not tenant tables. SECURITY DEFINER does not bypass RLS for this role.
- Do not expose the `private` schema in PostgREST. Verify the actual Data API exposed-schema configuration in the customer installation checklist.

Why the public gateway is proposed as SECURITY DEFINER: an invoker wrapper calling a private SECURITY DEFINER implementation requires the browser role to have EXECUTE on that private implementation. That weakens the intended “wrapper only” boundary and can make direct private invocation possible through SQL. A narrowly scoped public gateway allows authenticated to execute only the public RPC while private implementation EXECUTE remains restricted to the trusted owner role. This is a deliberate exception to the general preference for SECURITY INVOKER functions and must receive focused review.

The JWT request context, including `auth.uid()`, must remain available through the gateway-to-implementation call. Prove this in the hosted disposable environment. Never replace the caller identity with `current_user`: inside SECURITY DEFINER code, `current_user` is the function owner, not the human caller.

## 5. Trusted-role RLS policy model

RLS policies for the trusted role must be explicit per table and command. They should not be blanket policies on every table. Where a trusted operation policy calls the membership helper, that helper must use the non-recursive membership SELECT path described above.

- `business_members`: trusted-role SELECT policy is the recursion break; trusted-role INSERT is needed only for onboarding. No trusted-role UPDATE/DELETE in v1 unless a later reviewed operation requires it.
- `businesses`: trusted-role INSERT for onboarding; SELECT/UPDATE only where a reviewed function requires it. Tenant authorization remains in function body. For update, constrain target business ID and allowed columns through grants as well as RLS.
- `business_settings`: trusted-role INSERT for onboarding. No browser writes and no unrelated trusted update/delete.
- `business_onboarding_requests`: trusted-role SELECT/INSERT/UPDATE for idempotent request ledger operations. Browser has no table access. Function validates user ID from `auth.uid()`, request key and canonical payload.
- `products`: trusted-role SELECT/INSERT/UPDATE for save, archive and checkout/void stock operations. No trusted DELETE in v1. Policies constrain the business via the helper; functions additionally lock and filter by both product ID and business ID.
- `sales`: trusted-role INSERT for checkout; SELECT/UPDATE for void. No trusted DELETE.
- `sale_items`: trusted-role SELECT/INSERT for checkout and SELECT for void. No trusted UPDATE/DELETE.
- `stock_movements`: trusted-role INSERT for checkout, product stock adjustments and void. SELECT only if a reviewed function actually reads it. No trusted UPDATE/DELETE.
- `audit_logs`: trusted-role INSERT for onboarding and all audited business operations. No trusted UPDATE/DELETE.
- `expenses`: no trusted-role policy for v1 unless a trusted expense RPC is later introduced; the current browser flow uses its own narrowly authorized expense INSERT policy.
- `profiles`: no general trusted-role policy. Auth profile creation trigger requires its own separately reviewed owner/security model and minimum insert path.

A policy targeted to the trusted role is not sufficient by itself: the role also needs the matching SQL table privilege. Conversely, a table GRANT without a matching RLS policy does not authorize row access. Both layers must be tested.

### Policy expression discipline

- The membership helper is the only authorization helper permitted in tenant policies unless another helper is separately reviewed for recursion.
- The `business_members` trusted SELECT policy must not call the membership helper.
- Trusted write policies may call the helper because its membership read resolves through the trusted SELECT policy.
- Use explicit `TO mini_mart_rpc_owner`; do not use a generic `TO PUBLIC` trusted policy.
- Use `USING` and `WITH CHECK` where applicable. For INSERT, use `WITH CHECK`; for UPDATE, constrain both the existing row and the resulting row.
- Functions must validate every inserted/updated business ID and actor ID themselves. Policies are defense in depth, not a replacement for input validation.
- Avoid cross-table policy cycles. Map and test the dependency graph before writing SQL.

## 6. Function-to-table operation matrix

This is the minimum expected operation inventory. Exact statements and any additional reads must be reconciled against the final function bodies before migration authoring.

| Function | Table | Operations required | Required caller role | Required RLS path for function owner |
|---|---|---|---|---|
| `create_business_with_owner` | `business_onboarding_requests` | SELECT, INSERT, UPDATE | authenticated caller; creates only own shop | trusted SELECT/INSERT/UPDATE, rows scoped to `auth.uid()` |
| same | `businesses` | INSERT; optionally SELECT returned row | authenticated caller | trusted INSERT; function sets `created_by=auth.uid()` |
| same | `business_members` | INSERT; helper SELECT | authenticated caller | trusted INSERT; trusted SELECT recursion-break path |
| same | `business_settings` | INSERT | authenticated caller | trusted INSERT |
| same | `audit_logs` | INSERT | authenticated caller | trusted INSERT; actor derived from `auth.uid()` |
| `checkout_sale` | `business_members` | helper SELECT | owner/manager/cashier | trusted SELECT recursion-break path |
| same | `products` | SELECT, row lock, UPDATE stock | owner/manager/cashier | trusted SELECT/UPDATE, tenant-scoped |
| same | `sales` | INSERT | owner/manager/cashier | trusted INSERT |
| same | `sale_items` | INSERT | owner/manager/cashier | trusted INSERT |
| same | `stock_movements` | INSERT | owner/manager/cashier | trusted INSERT |
| same | `audit_logs` | INSERT | owner/manager/cashier | trusted INSERT |
| `save_product` | `business_members` | helper SELECT | owner/manager | trusted SELECT recursion-break path |
| same | `products` | SELECT, INSERT or UPDATE, row lock | owner/manager | trusted SELECT/INSERT/UPDATE |
| same | `stock_movements` | INSERT when stock changes | owner/manager | trusted INSERT |
| same | `audit_logs` | INSERT | owner/manager | trusted INSERT |
| `archive_product` | `business_members` | helper SELECT | owner/manager | trusted SELECT recursion-break path |
| same | `products` | SELECT, UPDATE `is_active` | owner/manager | trusted SELECT/UPDATE |
| same | `audit_logs` | INSERT on first transition | owner/manager | trusted INSERT |
| `void_sale` | `business_members` | helper SELECT | owner/manager | trusted SELECT recursion-break path |
| same | `sales` | SELECT, row lock, UPDATE status/void fields | owner/manager | trusted SELECT/UPDATE |
| same | `sale_items` | SELECT | owner/manager | trusted SELECT |
| same | `products` | SELECT, UPDATE stock for same-tenant referenced products | owner/manager | trusted SELECT/UPDATE |
| same | `stock_movements` | INSERT for restored stock | owner/manager | trusted INSERT |
| same | `audit_logs` | INSERT | owner/manager | trusted INSERT |

**Important reconciliation:** If a function reads `businesses`, `business_settings`, or any other table not listed above, add it to the matrix and define its SQL grant and RLS policy before implementation. Do not grant broad table access “just in case”.

## 7. Browser table access remains distinct

The trusted role must never be granted to `anon` or `authenticated`. Browser roles retain only the table privileges and RLS paths required by the UI:

- Authenticated users read only their own profile if profile reads are needed.
- Business rows are visible only to current members; only owners/managers can update the approved contact columns.
- Users read their own membership; owners/managers may read their own tenant's membership roster.
- Products are SELECT-only from the browser; all product mutations use trusted RPCs.
- Sales and sale items are SELECT-only from the browser under cashier-own-sale versus owner/manager tenant-wide rules.
- Expenses use the reviewed direct INSERT policy requiring `recorded_by=auth.uid()` and same-tenant membership; cashier visibility remains own-only.
- No browser writes to settings, stock movements, audit logs, onboarding ledger, sales, or sale items.
- No browser product UPDATE/DELETE; archive uses the dedicated RPC.
- No browser business DELETE or self-service account/business deletion in v1.

Effective privileges must also exclude TRUNCATE, REFERENCES and TRIGGER for browser roles. RLS does not protect against TRUNCATE.

## 8. Required negative and adversarial tests

Run all tests in a disposable hosted Supabase project using the exact supported migration identity and supported PostgreSQL version. Test actual PostgREST requests as well as SQL role/policy behavior.

### Identity and membership
1. Unauthenticated/anon caller cannot execute any public RPC.
2. Authenticated caller with no membership cannot invoke checkout/save/archive/void for a guessed business ID.
3. Caller belonging to business A cannot read or mutate business B by substituting B's UUID, product ID, sale ID, or mixed identifiers.
4. Caller whose manager/owner membership is downgraded or removed immediately loses the corresponding authorization on subsequent calls.
5. Cashier can checkout but cannot save/archive products or void sales.
6. Caller cannot nominate a different actor, user ID, role, owner, or created_by value.
7. NULL `auth.uid()` is rejected in every public gateway and internal business operation.

### RLS recursion and helper exposure
8. Membership helper returns the caller's allowed role result without recursion for owner, manager, cashier, nonmember and removed member.
9. Manager roster SELECT works only inside the caller's own business; ordinary members cannot list other members unless the product rules explicitly permit it.
10. Direct invocation of the boolean helper reveals no other user's identity or membership data; probe arbitrary business IDs and confirm the result is limited to the caller's own membership.
11. No browser principal can SET ROLE or assume `mini_mart_rpc_owner`; no membership path grants it to `authenticated`, `anon`, `service_role` or a login role.
12. Private schema is not exposed through PostgREST; private implementation functions cannot be invoked directly by anon/authenticated.

### Trusted writes and atomicity
13. Each function can perform only its operation-matrix writes under the trusted role; direct SQL as authenticated cannot perform those writes.
14. Owner/manager/cashier matrix is enforced independently of trusted-role policy access.
15. Failed checkout, product save, archive, void and onboarding leave no partial business, stock, sale, movement, audit or ledger state.
16. Trusted role cannot DELETE or TRUNCATE tenant data, alter schema, create functions, or read unrelated secrets.
17. Policies for trusted role do not recurse through other policies. Inspect policy dependency graph and exercise each table command.
18. Direct execution of private implementation functions is denied to anon/authenticated; only intended public gateways are executable by authenticated.

### Catalog and privilege proof
19. Inspect role attributes and memberships; verify no LOGIN/SUPERUSER/BYPASSRLS/CREATEROLE/CREATEDB/REPLICATION and no managed-role memberships.
20. Inspect every SECURITY DEFINER function owner, `prosecdef`, empty `search_path`, fully qualified references, and exact effective EXECUTE grants.
21. Inspect table-level and column-level grants, including inherited grants and PUBLIC, for browser and trusted roles.
22. Verify no browser TRUNCATE/REFERENCES/TRIGGER privileges; test effective privileges, not only explicit ACL text.
23. Test Auth signup/profile trigger independently; its execution identity and RLS path are not implied by this business RPC model.
24. Verify membership helper behavior after concurrent role changes and concurrent onboarding requests.

## 9. Alternative if the membership policy boundary is rejected

If a trusted-role SELECT policy that exposes all membership rows to a non-login function owner is judged too broad, do not weaken RLS elsewhere. Evaluate a separate authorization relation:

- A protected table containing only the minimal `business_id,user_id,role` facts needed for authorization.
- No browser table grants and no browser RLS policy.
- Membership creation/change/removal updates both source membership and authorization relation atomically through trusted functions.
- A narrowly scoped SECURITY DEFINER helper reads this relation; no policy on the relation calls that helper.
- Reconciliation checks detect divergence and prevent stale authorization after membership changes.

This alternative adds synchronization and integrity complexity, so it is not the default unless the simpler role-targeted policy cannot pass security review.

## 10. Unresolved proof requirements and release gate

This proposal does not yet prove:
- The hosted Supabase migration executor can create the dedicated role and assign function ownership.
- The target PostgreSQL version supports the exact role-membership and ownership operations.
- The function gateway preserves `auth.uid()` through PostgREST and nested SECURITY DEFINER calls.
- The role-targeted RLS policy behaves as expected on the hosted project.
- Every trusted function's final SQL body matches the operation matrix.
- Default ACLs and effective privileges are correctly controlled for the actual migration creator.
- The Auth profile trigger can insert into `profiles` without giving browser roles profile write access.

**Release state: NOT INSTALL-READY.** This is an architecture proposal only. Next steps, after review, are to reconcile the exact function bodies against the matrix, produce a policy dependency graph and privilege matrix, then prepare a disposable-project test script. Do not write or execute installation SQL, touch production, merge to `main`, deploy, or publish the customer Kit until the user separately approves the design and the disposable-project proof plan.

 
## 11. Dedicated-owner feasibility evidence — 2026-12-30

A user-approved transaction-only test on MiniMart-Disposable-Validation (PostgreSQL 17.12) passed the minimum role mechanics:

- mini_mart_function_owner was created with NOLOGIN, NOINHERIT, NOSUPERUSER, NOCREATEDB, NOCREATEROLE, NOREPLICATION, and NOBYPASSRLS.
- postgres received membership with ADMIN FALSE, INHERIT FALSE, SET TRUE; SET ROLE succeeded.
- A harmless function's ownership was transferred to the role, and a function created while acting as the role was owned by it.
- The role was not the RLS probe table owner and did not have BYPASSRLS. Direct SELECT and a SECURITY DEFINER function both saw only the single row allowed by the role-targeted RLS policy.
- The role's own global default ACL revoked PUBLIC EXECUTE. The function had no default PUBLIC EXECUTE; anon and service_role were denied. An explicit authenticated grant, issued while acting as the function owner, enabled the narrow wrapper call.

The transaction rolled back. Follow-up checks confirmed the role, schema, table, functions, and default ACL rows were absent.

This proves the minimal role and RLS mechanics only. It does not prove the complete policy graph, auth.uid() preservation through a real PostgREST gateway, the membership helper's information boundary, onboarding/checkout behavior, Auth trigger behavior, or the final privilege manifest. The role's exact table/column grants must follow the dependency matrix and be tested before implementation.

**Important scope caveat:** the probe granted USAGE and CREATE on its isolated schema before function ownership transfer. It did not test revoking CREATE after transfer. The final design requires no steady-state schema CREATE; a temporary grant/revoke sequence remains unproven and must be validated separately before executable migration authoring.

No persistent changes, application migrations, production changes, merge, deployment, or customer installation occurred.


## 12. No-CREATE steady-state proof — 2026-12-30

A user-approved disposable transaction test confirmed that after the dedicated role creates a SECURITY DEFINER function and receives an explicit authenticated EXECUTE grant, schema CREATE can be revoked while USAGE is retained. The role was denied when attempting to create another function, but the existing function continued to execute successfully as authenticated.

The transaction rolled back and all test objects and role-specific ACL rows were verified absent. This supports the proposed temporary migration-time CREATE / no-CREATE steady-state model for the isolated test case. Full application and production behavior remains untested.
