# Reusable Kit SQL Draft Reconciliation Findings

**Status:** Static review findings — documentation only; no SQL executed.  
**Branch:** `product-kit-foundation`  
**Date:** 2026-12-30  
**Review basis:** Current core-schema, privilege, RLS/onboarding, trigger and business-RPC drafts compared with the disposable-project validation procedure and approved product decisions.  
**Safety:** No production project or database was accessed or changed during this review. No executable migration is approved.

## 1. Executive decision

**Do not convert the current SQL drafts into versioned migrations yet.** The drafts contain useful foundations, but several design gaps would either block a clean install or undermine the intended least-privilege model.

The most important blocker is the proposed dedicated `mini_mart_rpc_owner` model: the current RLS draft does not provide a proven, non-recursive way for that role to read membership rows or perform trusted writes while remaining a non-owner and `NOBYPASSRLS`. Simply making the role a SECURITY DEFINER owner does not bypass RLS. The onboarding function and business RPCs also need explicit RLS authorization paths for their writes.

No fix in this document is executable SQL. Each item must be designed, then proven in a disposable environment.

## 2. Release blockers — resolve before migration authoring

### B1. Membership helper can recurse through its own policy

**Affected:** `docs/sql/REUSABLE-KIT-RLS-AND-ONBOARDING-DRAFT.sql`, `private.has_business_role(uuid,text[])`, `business_members` SELECT policy.

The helper is SECURITY DEFINER and queries `public.business_members`. The proposed `members_read_self_or_managers` policy on that same table calls `private.has_business_role`. If the function owner is a dedicated role that is neither table owner nor `BYPASSRLS`, the helper's membership query remains subject to RLS; policy evaluation can call the helper again and recurse.

**Required correction:** Design an explicit, narrowly scoped RLS path for the non-login function-owner role to read only the membership facts required by approved functions, without calling the helper again. Keep that role non-login, non-owner of tenant tables, and NOBYPASSRLS. Alternatively, redesign the helper/access model. Do not solve this by granting BYPASSRLS or making the role a tenant-table owner.

**Proof required:** Two-tenant authenticated API tests, helper invocation, membership removal/downgrade, direct helper execution, and confirmation there is no recursion or cross-tenant disclosure.

### B2. Trusted SECURITY DEFINER writes have no complete RLS path

**Affected:** onboarding RPC, private business RPCs, and policies on businesses, business_members, business_settings, products, sales, sale_items, stock_movements and audit_logs.

The RLS draft intentionally provides no browser write policies for many tables. That is correct for browser access, but the proposed non-owner, NOBYPASSRLS function owner is also subject to RLS. The current draft does not define a complete policy path for that role to insert/update the business, owner membership, settings, audit rows, products, sales, sale items, stock and stock movements.

**Required correction:** For every SECURITY DEFINER function, document each table operation and the exact RLS policy/privilege that authorizes it when executing as the dedicated owner role. Policies must target only the non-login trusted role and avoid helper recursion. The function body must still derive `auth.uid()`, validate tenant membership/role, and constrain every row by business ID. Do not grant browser roles the same write permissions.

**Proof required:** Exercise each function as owner, manager, cashier, unrelated authenticated user and anon; verify unauthorized calls fail and no partial writes occur. Include policy evaluation under the actual function owner identity.

### B3. Public onboarding SECURITY DEFINER ownership is not assigned

**Affected:** `public.create_business_with_owner(...)`.

The function is created as SECURITY DEFINER but the draft does not transfer ownership to the proposed trusted role or otherwise state the intended owner. A function created by the migration executor will normally be owned by that creator. If that owner has broad privileges or bypasses RLS, onboarding may silently run with more power than the architecture intends.

**Required correction:** Assign an explicit, proven owner after the role/ownership test passes. Record owner attributes, schema/table privileges, RLS policies, search_path, references and effective EXECUTE ACL. Revoke PUBLIC/anon execution and grant authenticated only after the function is fully secured. Keep the wrapper and internal implementation boundary explicit.

**Proof required:** Verify `pg_proc.proowner`, `prosecdef`, `proconfig`, effective grants and actual RLS behavior on the hosted disposable migration identity.

### B4. Default ACL strategy is not yet implementable

**Affected:** privilege baseline and migration-owner design.

The privilege draft correctly leaves default ACL statements unresolved. It therefore is not a complete privilege migration. The actual migration creator, global defaults, per-schema defaults, inherited role grants, PUBLIC function EXECUTE and future-object behavior remain unproven.

**Required correction:** Do not write generic default-ACL statements until the disposable role test identifies the exact object creator and proves its authority. The final migration must address tables, sequences and functions separately and test global plus schema-specific defaults. Keep explicit per-object revokes/grants and post-migration effective privilege assertions even if defaults are configured.

**Proof required:** Sentinel table, sequence and function created both before and after the ACL baseline, using the exact documented CLI migration identity; inspect effective privileges for PUBLIC, anon, authenticated and trusted roles.

### B5. Column-level UPDATE privileges may survive table-level REVOKE

**Affected:** `docs/sql/REUSABLE-KIT-PRIVILEGE-BASELINE-DRAFT.sql`.

The draft revokes table-level privileges, then grants column UPDATE on `businesses(phone,address)`. PostgreSQL column privileges are separately represented; a table-level `REVOKE ALL ON TABLE` should not be treated as proof that earlier column-level grants were removed.

**Required correction:** Explicitly revoke any existing column-level UPDATE privileges on all columns from PUBLIC, anon and authenticated before granting only the intended `phone,address` columns. Audit all column ACLs and inherited privileges, not only table-level ACLs.

**Proof required:** Start with a sentinel pre-existing column grant; apply the final baseline; verify allowed columns update and forbidden columns fail for each relevant role.

### B6. Drafts are not safe to rerun against drifted databases

**Affected:** core schema and RLS/onboarding drafts.

The core schema uses plain CREATE TABLE and will fail on existing objects, which is acceptable for a strict fresh install. The RLS/onboarding draft uses `CREATE TABLE IF NOT EXISTS` and `CREATE OR REPLACE FUNCTION`, and drops only a fixed list of known policy names. These constructs can conceal schema/function drift or leave unknown permissive policies in place. PostgreSQL permissive policies combine with OR.

**Required correction:** Keep a clean-install migration strict: assert that conflicting objects do not exist, create exact objects, and fail on drift. Do not use `IF NOT EXISTS` to accept an unknown definition. Do not rely on a list of known policy names to clean an arbitrary existing database. For upgrades, use separate versioned migrations with explicit preconditions and definition checks. A fresh customer install should start from a verified empty application schema.

**Proof required:** Fresh install succeeds; second no-op CLI run is clean; deliberately conflicting object/policy causes a clear stop rather than silent acceptance.

## 3. Schema and business-rule corrections

### S1. Selling-price constraint contradicts approved decision

**Affected:** `docs/sql/REUSABLE-KIT-CORE-SCHEMA-DRAFT.sql`.

The products table currently allows `selling_price >= 0`. The approved first-release rule is `selling_price > 0`, matching the RPC contract.

**Required correction:** Change the table constraint and its name/definition in the schema specification, then test zero, negative, positive, NULL and numeric edge cases. The RPC must enforce the same rule.

### S2. Product references are not tenant-composite

**Affected:** `sale_items.product_id` and `stock_movements.product_id` foreign keys.

The current single-column product FKs do not themselves prevent a row in one tenant from referencing a product in another tenant. The RPC spec requires same-tenant validation, but the schema does not enforce it.

**Required correction:** Choose and document one approach:
- Add a tenant-aware composite uniqueness/FK design, with delete behavior that preserves historical sale-item snapshots; or
- Retain nullable single-column references and require trusted functions to prove product/business ownership on every write and restore-like path.

Do not casually add composite `ON DELETE SET NULL` without considering that it may null the business_id as well; confirm supported column-list semantics for the target PostgreSQL version if considering that route.

**Proof required:** Cross-tenant product references rejected at both database and RPC boundaries, including stock movement writes and any future import/restore.

### S3. Checkout and schema invariants need exact reconciliation

**Affected:** core schema and business RPC specification.

The RPC contract requires positive, finite quantities, duplicate-line aggregation, database-authoritative prices/costs, deterministic product lock order, no oversell, and atomic writes. Some of these invariants cannot be expressed by the current table constraints alone.

**Required correction:** Preserve the RPC validations and add database constraints where they provide defense in depth without breaking legitimate fractional units. Decide whether duplicate product lines are stored aggregated or preserved as separate receipt lines, and ensure totals, stock movements and audit semantics match that decision. Define numeric precision/rounding and currency minor-unit rules explicitly; do not infer them from unconstrained NUMERIC columns.

### S4. Whole-number stock rules must be consistent

**Affected:** product save RPC and frontend contract.

The spec says stock and low-stock threshold must be whole numbers to match the current UI. The table draft uses unconstrained NUMERIC checks and therefore permits fractional stock.

**Required correction:** Decide whether all products use integer quantities or whether selected units (e.g. weight) permit fractions. Apply the same rule in UI validation, RPC validation and database constraints. Do not silently make the database stricter than supported business units.

## 4. Privilege and API-surface corrections

### P1. Revoke column ACLs explicitly

See B5. Final ACL acceptance must include per-column privilege inspection in addition to `has_table_privilege`.

### P2. Function EXECUTE defaults and wrapper boundary

New PostgreSQL functions normally receive EXECUTE for PUBLIC unless the creator's default privileges remove it. Revoking PUBLIC/anon on only the five intended wrappers is not enough if other public/private functions are created later.

**Required correction:** Set and verify creator-specific default function ACLs where supported, revoke PUBLIC/anon on every created function by exact signature, and apply explicit authenticated grants only to intended wrappers and the membership helper path. Inspect overloads and trigger functions too. Ensure private implementation functions are not callable through PostgREST or direct API routes.

### P3. Private schema USAGE needs a tested rationale

The RLS draft grants `USAGE ON SCHEMA private TO authenticated` so policies can invoke the helper. That may be necessary for policy evaluation, but it creates a schema-level capability and must not be confused with exposing the schema through PostgREST.

**Required correction:** Keep `private` out of the PostgREST exposed schema list. Grant authenticated USAGE only if the actual policy execution test requires it; grant EXECUTE only on the minimal helper. Revoke PUBLIC/anon and ensure no other private function is executable. Test the Data API directly; catalog settings alone may not prove the hosted exposed-schema configuration.

### P4. Effective privilege checks must include inherited roles

The current privilege draft checks anon/authenticated directly. Role membership and PUBLIC inheritance can reintroduce rights even after direct ACL cleanup.

**Required correction:** Inspect role memberships and use effective privilege functions for all relevant roles, including service_role and the dedicated function owner. Confirm no browser role inherits a privileged role. Keep the migration identity separate from runtime roles.

## 5. Trigger and Auth corrections

### T1. Auth trigger function needs an explicit owner and RLS path

The trigger specification correctly marks `handle_new_user()` as a separate trust boundary, but its exact DDL and owner remain unimplemented. If SECURITY DEFINER is required, it must not inherit a broad migration owner with unintended bypass privileges. The profile insert must work under the final profile RLS/ACL model without opening direct profile writes to browser roles.

**Required correction:** Decide the minimum role/ownership model for this trigger separately from the business RPC owner. Confirm whether it needs SECURITY DEFINER, exact privileges, owner attributes, fixed search_path, trigger-only execution, and no browser EXECUTE.

### T2. Trigger functions are not necessarily invisible because they are attached to triggers

PostgreSQL function EXECUTE ACLs and trigger execution behavior must be tested separately. Do not assume revoking browser EXECUTE breaks or secures the trigger path without testing the actual trigger owner/caller.

**Required correction:** Test Auth signup and timestamp updates with final ACLs, then test direct RPC invocation is denied. Keep the timestamp function SECURITY INVOKER unless a proven permission requirement says otherwise.

### T3. Profile creation failure behavior must be explicit

The Auth trigger spec requires signup/trigger atomicity to be documented. A trigger exception generally aborts the transaction that fired it.

**Required correction:** Decide whether profile insert failure should fail Auth signup (likely safer than silently creating a user without the expected profile) and test the exact behavior. Avoid silent partial account creation.

## 6. Onboarding-specific corrections

### O1. Ledger access and concurrency must be tested under the final owner

The current ledger is in `public`, RLS-enabled and browser-revoked, which is a reasonable starting point. The onboarding SECURITY DEFINER function must still have the precise table privileges and RLS policy required to insert, lock, update and return the row.

**Required correction:** Include the ledger in the trusted function-owner table-operation matrix and test concurrent same-key calls, payload mismatch, rollback at every insert point, and distinct-key multi-shop creation.

### O2. Foreign-key deletion behavior needs a product decision

The ledger references businesses with ON DELETE RESTRICT and Auth users with ON DELETE CASCADE. This preserves idempotency history while preventing deletion of a referenced shop, but it may conflict with future account deletion/offboarding.

**Required correction:** Keep self-service deletion out of v1 as approved. Document the controlled support procedure and retention/deletion implications before any future deletion feature. Do not change the FK casually.

## 7. Required authoring order after blockers are closed

1. Freeze the supported migration identity and role ownership model with disposable hosted evidence.
2. Finalize the function-owner RLS policy model, including the membership helper non-recursion proof.
3. Reconcile schema invariants, tenant-aware product references, numeric rules and selling-price constraint.
4. Finalize Auth and timestamp trigger ownership/security behavior.
5. Finalize global/schema default ACLs and per-object/per-column grants.
6. Finalize RLS policies against the actual trusted function operation matrix.
7. Implement and statically review business RPC definitions and exact wrapper ACLs.
8. Implement onboarding ledger/RPC under the same proven owner and RLS model.
9. Remove restore/backup UI and direct product archive UPDATE from the Kit frontend.
10. Generate versioned migrations using the supported Supabase CLI workflow; test fresh install, rerun, later-object sentinel, two-tenant isolation and all RPC acceptance cases in a disposable project.

## 8. Status checklist

| Finding | Status |
|---|---|
| B1 membership-helper recursion design | Open blocker |
| B2 trusted function write policies | Open blocker |
| B3 onboarding function owner | Open blocker |
| B4 creator-specific default ACL proof | Open blocker |
| B5 column-level ACL cleanup | Open blocker |
| B6 strict clean-install/drift handling | Open blocker |
| S1 selling_price > 0 | Open correction |
| S2 tenant-aware product references | Open design decision |
| S3 checkout numeric/rounding/storage invariants | Open design decision |
| S4 whole/fractional stock policy | Open design decision |
| P1 column ACL verification | Open correction |
| P2 function default EXECUTE strategy | Open blocker |
| P3 private schema/API exposure | Open proof |
| P4 inherited-role privilege checks | Open proof |
| T1 Auth trigger owner/RLS path | Open blocker |
| T2 trigger execution vs direct RPC | Open proof |
| T3 signup failure semantics | Open decision/test |
| O1 ledger trusted access/concurrency | Open proof |
| O2 offboarding/retention | Deferred; v1 deletion excluded |

**Current release status: NOT INSTALL-READY.** These findings are static analysis only. No SQL has been executed, no disposable project has been created, no production resource has been changed, and no migration/merge/deployment is authorized.
