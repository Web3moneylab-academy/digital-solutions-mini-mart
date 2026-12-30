# Reusable Kit RLS and Onboarding Permission Reconciliation

**Status:** Source-level security review; implementation requirements only. Not executable SQL.
**Branch:** product-kit-foundation
**Captured:** 2026-12-30
**Production impact:** None. No SQL, production data, policies, grants, or deployments were changed.

## 1. Purpose and governing decisions

This review reconciles the RLS/onboarding draft, frontend permission map, migration-owner decision, and approved Kit v1 product decisions.

The earlier RLS draft is not ready to become an installation migration. It contains policies for operations that the Kit v1 browser must not perform, and its product UPDATE policy predates the approved `archive_product` RPC. The final install should use the narrowest policy set that matches the actual browser grants and trusted RPCs.

The authoritative target is the effective privilege matrix in `docs/REUSABLE-KIT-MIGRATION-ROLE-AND-ACL-DECISION.md`, together with the approved product decisions in `docs/REUSABLE-KIT-PRODUCT-DECISIONS.md`.

## 2. Reconciled browser access target

| Table | Browser grant | Required RLS behavior |
|---|---|---|
| profiles | None in v1 | No browser policy required; Auth trigger owns profile creation |
| businesses | SELECT; UPDATE only on phone/address columns | Members can read their tenant; owner/manager can update allowed columns |
| business_members | SELECT | User can read own membership; owner/manager can read tenant staff |
| business_settings | None | No browser policies needed in v1 |
| products | SELECT | All current tenant members can read; no direct browser write policy |
| sales | SELECT | Owner/manager can read tenant sales; cashier can read only own sales |
| sale_items | SELECT | Owner/manager can read tenant lines; cashier can read lines belonging to own sales |
| expenses | SELECT, INSERT | Owner/manager read tenant expenses; cashier reads own; inserts require tenant membership and recorded_by = auth.uid() |
| stock_movements | None unless a shipped screen demonstrably reads it | No browser write policy; all writes remain inside trusted RPCs |
| audit_logs | None unless a shipped screen demonstrably reads it | No browser insert/update/delete; audit writes remain inside trusted RPCs |
| business_onboarding_requests | None | No browser policies or grants; onboarding RPC alone accesses the ledger |

All tables must have RLS enabled. No browser role receives DELETE, TRUNCATE, REFERENCES, or TRIGGER privileges. Effective privileges must be verified after installation; policy definitions are not substitutes for grants.

## 3. Policies to remove from the current draft

The final migration should not create the following direct-write policies merely because the draft currently contains them:

- `profiles_update_self`: no profile table grant or current profile-edit workflow exists.
- `settings_insert_managers`, `settings_update_managers`, `settings_delete_managers`: settings are dormant and ungranted in v1.
- `products_update_managers`: obsolete after the approved archive RPC decision. Products are SELECT-only for browser roles; create/edit/archive are trusted RPCs.
- `expenses_manage_managers`, `expenses_delete_managers`: no direct expense update/delete workflow or grant exists in v1.
- `stock_create_managers`: stock movements are written by trusted RPCs; no direct browser write.
- `audit_create_members`: audit events must be emitted by trusted RPCs, not browser-supplied rows.

Also remove any business/member bootstrap, membership INSERT/UPDATE/DELETE, direct sales write, or direct sale-item write policy. Shop creation is through the atomic onboarding RPC; staff-management writes are deferred.

A policy without a matching grant is not an immediate privilege escalation, but it creates an unnecessary future exposure if a later grant is added. Keep the v1 policy set aligned with the actual grants.

## 4. Policies retained for the current application

The final RLS design should retain only the following policy behaviors:

1. **Businesses SELECT:** current owner, manager, or cashier membership for the business row.
2. **Businesses UPDATE:** owner/manager membership, with the browser grant limited to the phone and address columns actually edited by the current UI.
3. **Business members SELECT:** a user may see their own membership; owner/manager may see membership rows for their business.
4. **Products SELECT:** current owner, manager, or cashier membership.
5. **Sales SELECT:** owner/manager can see tenant sales; cashier can see only sales where cashier_id is auth.uid().
6. **Sale items SELECT:** owner/manager can see tenant lines; cashier can see lines only when the parent sale belongs to that cashier and tenant.
7. **Expenses SELECT:** owner/manager can see tenant expenses; cashier can see only rows recorded_by auth.uid().
8. **Expenses INSERT:** recorded_by must equal auth.uid() and caller must be a current owner, manager, or cashier in the same business.

No policy grants access across tenant boundaries. Every tenant-scoped policy must bind the business_id on the target row and use the authenticated caller's current membership.

## 5. Trusted RPC and trigger boundaries

The following write paths remain server-side and must not be replaced with direct browser table writes:

- `create_business_with_owner`: derives the user from auth.uid(); creates business, owner membership, settings, audit event, and idempotency ledger row atomically.
- `save_product`: owner/manager only; validates product fields and performs product/stock/audit writes atomically.
- `archive_product`: owner/manager only; locks a product scoped by business ID and product ID, deactivates it, and writes an audit event. Repeated archive requests must be safe.
- `checkout_sale`: owner/manager/cashier; validates all input, uses database prices/costs, locks products deterministically, aggregates duplicate product lines, prevents overselling, and commits sale, sale items, stock movements, and audit event atomically.
- `void_sale`: owner/manager only; locks same-tenant completed sale, requires valid reason, restores stock once, and writes movement/audit records atomically.

Public wrappers must revoke EXECUTE from PUBLIC and anon and grant only the required authenticated role. Private implementations must not receive direct browser EXECUTE. SECURITY DEFINER functions need an approved owner, empty search_path, fully qualified references, and explicit caller/tenant/role checks.

The Auth user-created trigger may insert the caller's profile. The updated_at trigger may update timestamps. Trigger functions are not browser APIs and receive no browser EXECUTE grant.

The `private.has_business_role` helper is needed by RLS. Grant only the schema/function access required for policy evaluation; do not grant direct EXECUTE on internal business RPC implementations. Verify that authenticated RLS queries work while direct browser RPC calls to private implementations fail. Keep `private` out of the exposed PostgREST schema list.

## 6. Onboarding ledger controls

`business_onboarding_requests` remains inaccessible to anon and authenticated table access. The onboarding RPC must:
- Require auth.uid() and a non-null request UUID.
- Normalize and validate all shop fields before building the payload.
- Scope uniqueness to (user_id, request_key).
- Lock the request row and reject a reused key with a different payload.
- Return the existing business ID for a completed matching request.
- Create the business, owner membership, settings, audit row, and ledger completion in one transaction.
- Never accept a caller-supplied user ID, role, business ID, or owner ID.

Test simultaneous requests using the same key and same payload, the same key with changed payload, different keys creating different shops, and rollback after forced failure at each bootstrap insert.

## 7. Required frontend alignment before migration freeze

The shipped Kit frontend must be updated and statically scanned to confirm:

- Product archive calls `archive_product`; no direct `products.update` remains.
- Product create/edit still calls `save_product`.
- Checkout UI offers cash, pos, transfer, and other; RPC and database validation accept the same set.
- Restore UI, restore file handling, and every `restore_business_backup` reference are removed from the Kit bundle.
- Shop creation calls `create_business_with_owner`; no direct business/member INSERT exists.
- No direct writes exist for sales, sale_items, stock_movements, or audit_logs.
- Expense creation remains the only direct INSERT path among current operational tables.
- Any business profile update is restricted to the intended phone/address columns.

Static text search is not sufficient by itself. Exercise the app under owner, manager, cashier, and a second unrelated tenant, and inspect actual Supabase requests.

## 8. Disposable-project acceptance suite

A clean install remains blocked until a disposable Supabase project proves all of the following:

1. Effective anon and authenticated privileges match the approved matrix, including column-level grants and inherited privileges.
2. Browser roles cannot TRUNCATE, REFERENCES, or create triggers on application tables.
3. A second migration does not introduce unsafe default ACLs for newly created tables, functions, or sequences.
4. No public/anon EXECUTE is inherited by any application RPC or internal function.
5. The private helper works in RLS evaluation, but internal functions cannot be called directly by browser roles.
6. Cross-tenant reads and writes fail for every table and RPC.
7. Cashier cannot read another cashier's sales, sale items, or expenses.
8. Owner/manager can read and manage only their own tenant through approved UI/RPC paths.
9. Direct product UPDATE, direct business INSERT, direct membership writes, direct sales writes, and direct sale-item writes fail.
10. Expense INSERT succeeds only for a valid member recording their own expense in that tenant.
11. Checkout, void, save product, archive product, and multi-shop onboarding pass positive and negative tests.
12. Restore and backup are absent from the Kit v1 UI/API surface.
13. Function owners, SECURITY DEFINER flags, search_path, schema exposure, and effective EXECUTE ACLs are captured in the test report.

## 9. Status and next gate

This is a reconciliation document only. It does not modify the draft SQL or application source and is not approval to execute migrations.

Next implementation work on the product branch should be:
1. Update the SQL review draft to reflect this narrow policy set.
2. Update the frontend permission map to reflect archive RPC, no restore, and payment method `other`.
3. Prepare an RPC test matrix covering the five trusted write paths.
4. Only then assemble executable clean-install migrations for a disposable project.

No production changes, paid staging project, merge to `main`, deployment, or customer installation is authorized.
