# Reusable Kit Security Baseline — Design and Review

**Status:** Design proposal only. Not approved for installation.  
**Captured:** 2026-12-30  
**Branch:** `product-kit-foundation`  
**Production changes:** None.

## 1. Executive decision

The customer-hosted Kit must not copy the production project's current grants or bootstrap flow unchanged.

The read-only catalog audit confirmed:
- All ten public application tables have RLS enabled.
- The inspected tables are owned by `postgres`.
- `authenticated` has broad direct CRUD and dangerous table privileges on the current production tables; in particular, effective `TRUNCATE`, `REFERENCES`, and `TRIGGER` rights exist.
- `anon` has no effective row CRUD on the ten tables, but has dangerous table-level privileges inherited from default ACLs, including `TRUNCATE`, `REFERENCES`, and `TRIGGER`.
- PostgreSQL RLS does not constrain `TRUNCATE`.
- The current `postgres` default privileges for newly created public tables include `TRUNCATE`, `REFERENCES`, and `TRIGGER` for `anon`, `authenticated`, and `service_role`.
- The separate `supabase_admin` default ACL also grants broad privileges on future public tables/functions/sequences. The normal migration session is not `supabase_admin` and cannot safely alter that role's default ACL. Do not grant role membership or elevate privileges to work around this.

**Release blocker:** a clean install must finish with explicit, verified least-privilege grants and no client role able to truncate application tables.

## 2. First-owner bootstrap redesign

### Current pattern and weakness

The production policy allows a user to insert their own owner membership when `private.can_bootstrap_owner(business_id)` finds that the user is the business creator. The helper is a SECURITY DEFINER SQL function with an empty search path and checks `businesses.created_by = auth.uid()`.

This is a reasonable ownership check but it makes the initial business and first owner two separate client-visible writes. It also leaves bootstrap replay/recovery behavior dependent on policy and uniqueness details.

### Proposed Kit flow

Replace the self-owner INSERT policy with one public RPC:

`public.create_business_with_owner(p_name, p_currency_code, p_currency_symbol, p_timezone, p_phone, p_address)`

The function must:
1. Require a non-null `auth.uid()`.
2. Derive `created_by` and initial `user_id` only from `auth.uid()`; never accept either from the client.
3. Validate and normalize business fields server-side.
4. Insert the business and its owner membership in one database transaction.
5. Create default `business_settings` in the same transaction.
6. Write an audit event only after the business ID is known.
7. Return only the new business ID and safe display fields.
8. Be idempotent only if a deliberate request-key design is added; otherwise a retry creates a separate shop, not a partial tenant.
9. Be callable only by `authenticated`; revoke function execution from `PUBLIC` and `anon`.
10. Use SECURITY DEFINER only where required, owned by a tightly controlled migration role, with an empty search_path and fully qualified object references.

The client must not receive direct INSERT permission on `businesses` for this flow. Remove the policy that allows direct self-creation and remove the self-owner bootstrap member INSERT branch. Keep a separate owner-only member-management path for adding staff, with role allowlisting and tenant checks.

A function's transaction provides all-or-nothing business, owner membership, settings, and audit creation. A failed insert must leave no partial business.

## 3. Role helper requirements

Recreate `private.has_business_role(uuid,text[])` as a narrow membership predicate:
- SECURITY DEFINER, STABLE, empty search_path.
- Fully qualify `public.business_members` and `auth.uid()`.
- Return only a boolean; no membership rows or user details.
- Return false when `auth.uid()` is null.
- EXECUTE granted only to `authenticated` and the required trusted owner role.
- No EXECUTE to `PUBLIC` or `anon`.
- Do not grant general `USAGE` on the private schema merely to make helpers directly callable through PostgREST. Verify stored RLS expressions and function calls on a fresh project.

The old `private.can_bootstrap_owner(uuid)` is not required in the proposed Kit flow and should not be recreated unless a tested migration has a separate use for it.

## 4. RLS policy baseline

RLS must be enabled on every application table. Policies must target `authenticated` and combine membership/ownership predicates; role name alone is never authorization.

| Table | SELECT | INSERT | UPDATE | DELETE |
|---|---|---|---|---|
| profiles | own profile | Auth trigger only | own profile | no client delete |
| businesses | current members | create RPC only | owner/manager | no client delete |
| business_members | self; owner/manager in tenant | owner adds staff only; no self-owner bootstrap | owner only, role allowlist | owner only |
| business_settings | tenant members | owner/manager | owner/manager | owner only |
| products | tenant members | owner/manager | owner/manager | owner/manager |
| sales | owner/manager; cashier's own sales | RPC only | RPC only | RPC only |
| sale_items | owner/manager; cashier's own sale items via matching sale and business | RPC only | RPC only | RPC only |
| expenses | owner/manager; cashier's own expenses | tenant members, recorder must be auth.uid() | owner/manager | owner only |
| stock_movements | tenant members | owner/manager (or dedicated stock RPC) | no client update | no client delete |
| audit_logs | owner/manager | tenant members, actor must be auth.uid() | no client update | no client delete |

Preserve the production cashier restrictions for sales, sale_items and expenses. The sale_items cashier SELECT predicate must join to `sales` on both `sale_id` and `business_id`, and require `sales.cashier_id = auth.uid()`.

Every UPDATE policy must have both `USING` and `WITH CHECK`. Any policy permitting owner staff management must prevent an owner from promoting another user to an unsupported role or moving membership across businesses.

RLS does not replace table grants. A missing policy should deny the operation even when a grant exists; a table privilege must never expose an operation that bypasses RLS.

## 5. Table privilege baseline

Use explicit per-table grants after revoking all privileges from `PUBLIC`, `anon`, and `authenticated`. The companion SQL draft records the proposed matrix.

Key rules:
- `anon`: no privileges on application tables.
- `authenticated`: only the operations needed by the table and RLS model.
- No `TRUNCATE`, `REFERENCES`, or `TRIGGER` for browser roles.
- `sales` and `sale_items`: SELECT only for browser users; all writes go through reviewed RPCs.
- `audit_logs`: INSERT and SELECT only; no update/delete.
- `stock_movements`: SELECT and narrowly policy-controlled INSERT only.
- `businesses`: SELECT and UPDATE only; creation through the atomic RPC.
- `business_members`: SELECT plus policy-controlled owner staff-management writes.
- `service_role` is server-only and must never be included in browser configuration.

Important: the exact matrix must be reconciled against every frontend query and mutation before it is finalized. The current app has direct writes in places; a grant change without frontend reconciliation could break working screens.

## 6. Function execution boundary

- Public RPC wrappers exposed to the Data API must explicitly revoke EXECUTE from `PUBLIC` and `anon`, then grant only to `authenticated`.
- Internal SECURITY DEFINER functions belong in `private`, use empty search_path, fully qualified names, and enforce `auth.uid()` plus business role in the function body.
- Internal function EXECUTE must be limited to the wrapper/caller roles actually required. Never grant EXECUTE to `PUBLIC`.
- Trigger functions such as `public.handle_new_user()` and `public.set_updated_at()` should not be callable as application RPCs. Their execution is owned by their triggers.
- Keep restore owner-only; use the separate restore hardening proposal and acceptance plan before shipping it.

## 7. Default privileges and object ownership

The audit found creator-specific default ACLs. This is a clean-install risk: future objects may inherit dangerous privileges even if current objects are corrected.

- Create Kit objects under a documented migration owner with a known default-privilege baseline.
- Apply `ALTER DEFAULT PRIVILEGES FOR ROLE <actual_migration_owner> IN SCHEMA public ...` only for the role that actually creates the objects.
- Revoke dangerous defaults from `anon`, `authenticated`, and `PUBLIC` as applicable, then explicitly grant the intended rights.
- Verify effective privileges after object creation, not only the textual default ACL.
- Do not attempt to alter `supabase_admin` defaults from an ordinary `postgres` migration session.
- If Supabase platform-created objects use a different owner, document that separate path and inspect the resulting ACLs. Never elevate the migration role to bypass the boundary.

## 8. Function and trigger observations

Read-only source inspection confirmed:
- `private.has_business_role(uuid,text[])`: SECURITY DEFINER, STABLE, empty search_path; checks `business_members` for `auth.uid()` and an allowed role.
- `private.can_bootstrap_owner(uuid)`: SECURITY DEFINER, STABLE, empty search_path; checks business creator equals `auth.uid()`.
- `public.handle_new_user()`: SECURITY DEFINER, empty search_path; inserts profile using Auth user metadata. User metadata is used only for a display name, not authorization.
- `public.set_updated_at()`: SECURITY INVOKER, empty search_path; sets `updated_at = now()`.
- Public checkout/save/void wrappers are SECURITY INVOKER and call private SECURITY DEFINER implementations. Internal implementations check authenticated identity and role.

The source for all three internal business RPCs was inspected. Further changes to their behavior require separate review and disposable-environment tests; this document does not certify their correctness.

## 9. Required acceptance tests before release

1. Anonymous users cannot SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, or create triggers on any application table.
2. Authenticated users cannot TRUNCATE, REFERENCES, or create triggers on any application table.
3. Effective privileges match the table matrix for every one of the ten tables.
4. Authenticated user can create a business only through the atomic RPC.
5. Business, owner membership, settings and initial audit creation commit together or all roll back.
6. Caller cannot choose another user's `created_by`, initial `user_id`, or owner role for an unrelated business.
7. A second user cannot claim ownership by knowing a business UUID.
8. Owner can add/remove staff only within their tenant and cannot assign invalid roles.
9. Manager cannot grant/revoke owner privileges.
10. Cashier cannot read another cashier's sales, sale_items or expenses.
11. Cashier cannot write sales or sale_items directly.
12. Manager/owner product and expense permissions match the matrix.
13. Cross-tenant IDs fail for every write and RPC.
14. Removed members lose access after revalidation and token/session behavior is understood.
15. Every SECURITY DEFINER function has an empty search_path, fully qualified references, narrow EXECUTE grants and explicit caller checks.
16. No unintended PUBLIC/anon EXECUTE remains on exposed functions.
17. Effective grants and default ACLs are verified after install under the actual migration owner.
18. Auth profile trigger and updated_at triggers work in a fresh Supabase project.
19. Existing production Mini-Mart continues to work only in its current project; no production migration is used as a test.

## 10. Status and next work

This is a security design, not an executable migration. No production SQL, policy, grant, function, trigger, or Auth configuration was changed.

Next:
1. Reconcile the privilege matrix with the frontend's actual reads/writes.
2. Draft exact Kit RLS policies and RPCs against this model.
3. Review the complete migration-owner/default-ACL approach for a fresh Supabase project.
4. Execute the install and tests only in a disposable customer-like project.
5. Obtain explicit approval before any production changes (which are not required for the customer-hosted Kit).


## 11. Frontend permission reconciliation (2026-12-30)

A source-level scan of the current `index.html` is recorded in `docs/REUSABLE-KIT-FRONTEND-PERMISSION-MAP.md`. It narrows the initial grant design: the current page does not directly write memberships, business_settings, stock_movements, audit_logs, sales, or sale_items. It uses RPCs for sales, product create/edit, void, and restore; it directly updates business contact details and product archive state, and inserts expenses.

Therefore, do not grant future staff-management or settings permissions merely because a policy exists. Start with the actual page's narrow grants:
- businesses: SELECT, UPDATE;
- business_members: SELECT;
- products: SELECT, UPDATE (until archive is moved behind an RPC);
- sales and sale_items: SELECT only;
- expenses: SELECT, INSERT;
- profiles, business_settings, stock_movements and audit_logs: no direct browser table grants for the current page.

The membership discovery query embeds businesses, so both SELECT grants are needed. Product archival is the one direct product UPDATE; either retain it with manager/owner RLS or move it into a dedicated archive RPC before removing UPDATE. Business creation remains RPC-only. This matrix is source-level evidence and must be checked against all repository files and runtime tests before release.
