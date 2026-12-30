# Reusable Kit RLS and First-Owner Onboarding Review

**Status:** Draft SQL created; not approved for execution or installation.  
**Captured:** 2026-12-30.  
**Branch:** `product-kit-foundation`.  
**Production changes:** None.

## 1. Scope

The companion `docs/sql/REUSABLE-KIT-RLS-AND-ONBOARDING-DRAFT.sql` contains:
- A narrow `private.has_business_role(uuid,text[])` predicate.
- A public `create_business_with_owner(...)` SECURITY DEFINER RPC.
- RLS enablement and proposed policies for all ten application tables.
- No direct client-side business or first-owner membership INSERT policy.
- A final ROLLBACK so the file is inert if run as written.

It is a review artifact, not a deployable migration. The separate privilege baseline must be reconciled and tested before the policies are useful.

## 2. First-owner transaction

The new onboarding RPC accepts only shop profile fields. It derives the caller from `auth.uid()` and internally creates:
1. `businesses` row with caller as `created_by`.
2. `business_members` row with caller as `owner`.
3. `business_settings` row with table defaults.
4. `audit_logs` event recording initial creation.

All four inserts run in the same PostgreSQL transaction. Any error aborts the whole function call. The caller cannot provide a business ID, user ID, role, membership row, or audit actor ID.

The RPC validates name length, a three-character uppercase currency code, symbol length, known PostgreSQL time zone, and optional phone/address lengths. These validations are conservative input checks, not a complete ISO currency registry or phone-number validator.

### Important design choices

- No client-side INSERT policy on `businesses`.
- No client-side INSERT policy on `business_members`.
- The first owner is established only by the SECURITY DEFINER function.
- Staff management is intentionally not granted in this phase. Add separate owner-authorized functions for inviting/adding, changing, and removing staff, with explicit last-owner and role-escalation protections.
- No idempotency key is included yet. A user retry after a successful response loss could create a second shop. Before production onboarding, decide whether to add a caller-scoped request key and unique constraint.

## 3. Membership helper

The helper returns only a boolean for the current caller and requested business/role set. It does not return member rows or other users' identities. It uses SECURITY DEFINER, STABLE, empty search_path, and fully qualified references.

The draft grants schema USAGE on `private` and EXECUTE only on this helper to `authenticated`, because RLS policy evaluation needs to invoke it. Verify the exact schema/function privilege requirements in a fresh Supabase project. Do not expose the private schema through the Supabase Data API. Review every other function already present in `private` when schema USAGE is granted; do not broaden their EXECUTE privileges.

## 4. RLS policy model

The proposed policy set preserves the core authorization model:
- Profiles: self-read and self-update.
- Businesses: member-read; owner/manager update; create via RPC only.
- Business members: self-read and owner/manager tenant roster visibility; no browser writes.
- Business settings: member-read; owner/manager insert/update; owner delete. The current frontend has no direct table grant for this table.
- Products: member-read; owner/manager update for the current archive action. Creation/edit remain through `save_product`.
- Sales: owner/manager tenant-wide read; cashier reads only their own sales.
- Sale items: owner/manager tenant-wide read; cashier reads only items attached to their own sale, matching both sale ID and business ID.
- Expenses: member insert with `recorded_by = auth.uid()`; owner/manager read all; cashier reads only own; manager/owner update; owner delete.
- Stock movements: member-read; owner/manager insert policy retained for future use, but no direct browser grant in current page.
- Audit logs: tenant-member insert policy and manager read policy retained for future use; no direct browser grant in current page.

RLS policies do not grant table privileges. Apply the separately reviewed least-privilege grants, including column-level UPDATE restrictions for `businesses(phone,address)` and `products(is_active)`, before runtime use.

## 5. Key risks and unresolved design decisions

1. **Function ownership:** SECURITY DEFINER functions execute with their owner privileges. Confirm the clean-install migration owner, ownership of the function, and table RLS bypass behavior in a disposable Supabase project. Never transfer function ownership to a superuser just to bypass a test failure.
2. **Private schema:** Granting `USAGE` permits name resolution for functions in that schema. Confirm that only deliberately granted functions are executable and the schema is not exposed through PostgREST.
3. **Last-owner protection:** Current phase creates the first owner but deliberately does not implement staff mutation. A later staff-management design must prevent removal/demotion of the last owner and restrict role assignment.
4. **Onboarding retries:** A lost response can lead to duplicate shop creation. Add an idempotency key if the user experience requires safe retry.
5. **Column-level grants:** The browser should update only `businesses.phone,address` and `products.is_active` in the current page. Do not grant broad table UPDATE if those are the only direct changes.
6. **Auth trigger:** The profile row is created by `auth.users` trigger. Confirm that the trigger is installed and behaves as expected in a clean Supabase project.
7. **Function ACLs:** Review public wrappers and private implementations separately. Public RPC wrappers must deny PUBLIC/anon EXECUTE and allow authenticated only. Internal SECURITY DEFINER functions need explicit caller checks and narrowly scoped EXECUTE.
8. **RLS and privileged RPC interaction:** The current SQL draft does not use FORCE ROW LEVEL SECURITY. Test that intended RPC owners bypass RLS while browser queries remain constrained.
9. **Restore:** Do not use the existing production restore function unchanged. Follow the separate restore hardening proposal and its acceptance plan.

## 6. Mandatory disposable-project tests

Before installation or customer release:
- Run the clean-install schema and all security migrations from an empty Supabase project.
- Test each of the ten tables as anon, owner, manager, cashier, removed member, and a user belonging only to a second tenant.
- Verify no anon/authenticated TRUNCATE, REFERENCES, or TRIGGER privileges using `has_table_privilege`.
- Verify effective CRUD privileges, including column-level update privileges, after all default ACLs have been applied.
- Test that a direct business INSERT and direct first-owner membership INSERT fail.
- Test successful atomic onboarding and force failures at business, membership, settings, and audit inserts to verify rollback.
- Test unauthenticated RPC denial and ensure caller cannot choose another user, role, or business ID.
- Test duplicate submissions and decide idempotency behavior.
- Test cashier history restrictions and cross-tenant sale-item references.
- Test the current frontend's shop selection, product archive, expenses, checkout, void, and restore.
- Test function owners, SECURITY DEFINER flags, search_path, EXECUTE ACLs, and private-schema exposure.

## 7. Status

The SQL file ends in ROLLBACK and has not been executed. No production table, policy, function, grant, Auth trigger, or setting was changed. No customer installation should use this draft yet.


## 8. Retry-safe onboarding update

The SQL review draft now includes a private-to-browser caller-scoped request ledger and extends create_business_with_owner with a required UUID request key. The unique (user_id, request_key) constraint serializes concurrent calls; normalized JSONB payload equality prevents accidental reuse of a key with changed shop details. The request ledger row and all shop bootstrap records are written in one transaction. The same key and same payload return the original business ID; failures roll back the ledger row and shop together.

The companion security design is in docs/REUSABLE-KIT-ONBOARDING-IDEMPOTENCY-DESIGN.md. The ledger has no browser table grants or policies. Its business FK uses ON DELETE RESTRICT to avoid losing replay protection when a shop is deleted. Request-row retention and whether distinct keys may create multiple shops remain explicit product-policy decisions.

This remains an unexecuted proposal. Concurrency behavior, function ownership/RLS bypass, grants/default ACLs, failure rollback and direct browser denial must all pass in a disposable Supabase project. The SQL file still ends in ROLLBACK.
