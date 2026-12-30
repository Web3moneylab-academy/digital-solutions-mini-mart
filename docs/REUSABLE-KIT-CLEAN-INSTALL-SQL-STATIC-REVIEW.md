# Reusable Kit Clean-Install SQL Static Review

**Status:** Static source review only — not executed.  
**Branch:** `product-kit-foundation`  
**Review date:** 2026-12-30  
**Scope:** Core schema, privilege baseline, RLS/onboarding review script, and dependency matrix.  
**Environment:** Repository artifacts only; no Supabase project was modified.

## 1. Executive result

The clean-install SQL set is **not ready to be converted into executable customer migrations**. The separation of schema, privileges, RLS, and RPC concerns is useful, and the RLS/onboarding draft explicitly revokes default function execution for its public onboarding RPC. However, several integration details remain unresolved.

One stale conflict was corrected in the privilege proposal during this review: it previously granted browser UPDATE on `products.is_active`, which contradicts the approved dedicated `archive_product` RPC decision. The proposal now grants product SELECT only and describes product writes as RPC-only.

No SQL was executed. No production resources were changed.

## 2. Findings and required actions

### F-01 — Product archive privilege proposal contradicted approved design

**Severity:** High (release-blocking if carried into implementation)  
**Evidence:** `docs/sql/REUSABLE-KIT-PRIVILEGE-BASELINE-DRAFT.sql`

The earlier proposal granted `UPDATE(is_active)` to authenticated users and described direct browser archiving. The approved Kit decision replaces that path with a dedicated owner/manager-authorized `archive_product` RPC.

**Correction made:** The privilege draft now grants only SELECT on products. It states that `save_product` and `archive_product` are the approved mutation paths.

**Still required:** Verify the frontend no longer performs direct `products.update({is_active:false})`; implement and test the exact `archive_product` wrapper/internal function and its EXECUTE ACL in the product branch before release.

### F-02 — Default privilege strategy is not yet sufficient or executable

**Severity:** Critical (release blocker)  
**Evidence:** `docs/sql/REUSABLE-KIT-PRIVILEGE-BASELINE-DRAFT.sql`

The privilege draft correctly refuses to assume the migration role and leaves default ACL statements as examples. However, the earlier examples used schema-scoped default-privilege revokes as if they were sufficient for every default grant.

PostgreSQL default privileges are additive: per-schema defaults do not cancel privileges granted by global defaults. In particular, the default PUBLIC EXECUTE grant on newly created functions must be reviewed and, where required, revoked at the global default-privilege level for the actual object-creating role. Schema-specific defaults must then be reconciled separately.

**Required before executable migration:**
1. Identify the actual role that creates each object during the intended installation path.
2. Inspect both global and per-schema default ACLs for that role.
3. Inspect role membership/inheritance and effective privileges for PUBLIC, anon, authenticated, and service_role.
4. Create sentinel tables, sequences, and functions under that role in a disposable project.
5. Prove effective privileges are safe on the newly created objects.
6. Repeat sentinel creation after applying the proposed default ACL configuration.

Do not grant migration-role membership in `supabase_admin` as a workaround. If a managed creator's defaults cannot be safely configured by the available migration identity, document the installation prerequisite and choose a supported deployment path.

### F-03 — Core schema draft omits required triggers and trigger functions

**Severity:** High (fresh-install functional blocker)  
**Evidence:** `docs/sql/REUSABLE-KIT-CORE-SCHEMA-DRAFT.sql`

The core schema creates tables and indexes, but it does not create:
- `public.handle_new_user()` and the Auth `auth.users` insert trigger that creates profile rows.
- `public.set_updated_at()` and BEFORE UPDATE triggers for the tables that rely on automatic timestamp updates.

The core schema comments acknowledge these are separate work, but no complete trigger migration is present in the reviewed SQL set.

**Required:** Add a separate reviewed trigger/function specification and migration draft. Verify function owner, SECURITY DEFINER status where needed, empty/fixed search_path, schema-qualified references, exact EXECUTE ACL, trigger attachment, and fresh Auth signup/update behavior in a disposable project. Trigger functions must not become public RPC endpoints.

### F-04 — Onboarding SECURITY DEFINER function has explicit PUBLIC/anon revoke

**Severity:** Medium (positive control; retain and test)  
**Evidence:** `docs/sql/REUSABLE-KIT-RLS-AND-ONBOARDING-DRAFT.sql`, lines around the onboarding function ACL.

The onboarding function is created in `public` as SECURITY DEFINER with an empty search_path. The draft then revokes all function privileges from PUBLIC and anon and grants EXECUTE to authenticated. This is the correct direction and avoids leaving the default PUBLIC EXECUTE grant in place for this specific function, assuming the script runs atomically and the exact overload is the one exposed.

**Required:** Test effective privileges, owner, search_path, direct RPC behavior, and RLS-bypass implications on a disposable project. Keep the exact-signature revoke/grant adjacent to function creation in the final migration.

### F-05 — Private membership helper requires careful schema and function ACL verification

**Severity:** High (release blocker until verified)  
**Evidence:** `docs/sql/REUSABLE-KIT-RLS-AND-ONBOARDING-DRAFT.sql`

The draft grants authenticated USAGE on the `private` schema and EXECUTE on `private.has_business_role(uuid,text[])` because RLS policies call it. It revokes PUBLIC and anon EXECUTE on that helper.

This may be a valid policy-helper arrangement, but schema USAGE is not the same as a guarantee that no other private function is callable. The complete private function inventory and effective ACLs must be reviewed.

**Required:**
- Revoke PUBLIC/anon/authenticated EXECUTE from private functions by default, then grant only the helper required by policy evaluation.
- Verify `private` is not exposed through PostgREST/Data API configuration.
- Test direct invocation of the helper and confirm it reveals only a boolean for the supplied business/role predicate, not member or business data.
- Verify the helper uses current `auth.uid()`, has no caller-supplied user ID, and is owned by a trusted role.
- Test actual policy evaluation as each role and an unrelated tenant user.

### F-06 — SECURITY DEFINER owner and RLS behavior remain unproven

**Severity:** Critical (release blocker)  
**Evidence:** Onboarding/helper definitions and RLS draft comments.

The RLS script enables RLS but does not FORCE RLS. Table owners normally bypass RLS unless FORCE RLS is enabled; roles with BYPASSRLS also bypass it. SECURITY DEFINER code runs with its function owner's privileges. Therefore, the installation must deliberately establish which trusted role owns the helper and onboarding function, and which tables that role can access.

Do not assume the migration role, postgres, or a Supabase-managed role has the same bypass behavior across all customer installation paths.

**Required:** In the disposable environment, inspect `pg_proc.proowner`, `prosecdef`, `proconfig`, table owners, `relrowsecurity`, `relforcerowsecurity`, role `rolbypassrls`, and effective table privileges. Test actual RPC operations and RLS policies under authenticated JWTs. Document the exact ownership model before promoting the SQL.

### F-07 — Core product references do not enforce tenant match through foreign keys

**Severity:** Medium (trusted-function invariant)  
**Evidence:** Core schema `sale_items.product_id` and `stock_movements.product_id` foreign keys reference `products(id)` only.

The schema's sale-to-sale_items relationship is tenant-scoped with a composite foreign key, but product references are single-column FKs. A database-level FK therefore proves that a product exists, not that it belongs to the same business as the sale item or stock movement.

**Required:** Either introduce tenant-aware composite foreign keys in a separately reviewed schema revision, or preserve strict tenant checks in every trusted RPC that writes/updates sale items and stock movements. Add direct negative tests using Tenant B product IDs with Tenant A business IDs. Do not rely on frontend filtering.

### F-08 — The privilege proposal and RLS proposal are separate, and must be integrated carefully

**Severity:** High (release blocker)  
**Evidence:** The privilege draft revokes all browser table privileges before granting a narrow baseline; the RLS draft defines row policies separately.

This separation is sound for review, but the combined migration must preserve the intended order and dependencies. Policies do not grant SQL privileges, and SQL grants do not create tenant isolation. In particular, column-level UPDATE grants must be tested together with row policies and both UPDATE USING and WITH CHECK behavior.

**Required:** Build a final privilege/RLS dependency order and test effective table/column privileges plus actual PostgREST requests. Confirm that no legacy permissive policies are present in a clean install. Verify no browser TRUNCATE, REFERENCES, or TRIGGER privilege is effective.

### F-09 — Onboarding ledger retention and deletion semantics need a lifecycle decision

**Severity:** Medium (before customer deletion/retention feature)  
**Evidence:** `business_onboarding_requests.business_id` references `businesses(id)` with ON DELETE RESTRICT; user_id references auth.users with ON DELETE CASCADE.

The RESTRICT reference prevents business deletion while its onboarding request row remains. Self-service business deletion is excluded from Kit v1, so this is not an immediate release blocker, but support-led deletion and data retention must account for the ledger.

**Required:** Keep deletion out of v1. Before adding support-led deletion, define whether request records are retained, anonymized, or removed and how this interacts with audit and legal retention requirements.

### F-10 — Core schema checks and RPC validation must be reconciled

**Severity:** High (release blocker)  
**Evidence:** Core schema and approved product decisions.

The table constraint permits `selling_price = 0`, while the approved first-release rule requires `selling_price > 0`. The RPC must reject invalid values, but the database constraint should also match the approved invariant so alternate trusted write paths cannot create invalid products.

The payment-method constraint already includes `other`; the checkout RPC, UI and tests must accept the same canonical set.

**Required:** Update the clean-install schema constraint to strictly positive selling price and verify `cash`, `pos`, `transfer`, `other` consistently across UI, RPC, table constraints and expense flow. Do not change production schema.

### F-11 — The RLS/onboarding draft is a review script, not a migration

**Severity:** High (process/release blocker)  
**Evidence:** Draft begins a transaction and ends with ROLLBACK; it assumes core tables already exist.

It is suitable for reviewing intended policies and function definitions, but cannot be treated as an installation migration. It also uses conditional policy drops and table creation for review repeatability, which need to be converted into explicit, ordered migration steps with a known starting schema.

**Required:** Keep this file labelled review-only. Create separate versioned migrations only after role/default ACL decisions, trigger definitions, RPC source reconstruction, and dependency ordering are resolved. Validate the migration sequence from an empty disposable project.

## 3. Corrected privilege draft

The privilege baseline was updated in this review:
- Removed the direct authenticated `UPDATE(is_active)` grant on products.
- Changed product access to SELECT-only at the table layer.
- Documented `save_product` and `archive_product` as trusted product mutation paths.
- Added a warning that global and per-schema default ACLs compose additively and must both be inspected.
- Clarified that exact RPC EXECUTE grants are a separate reviewed migration concern.

Updated file: `docs/sql/REUSABLE-KIT-PRIVILEGE-BASELINE-DRAFT.sql`.

## 4. Recommended order of remaining static work

1. Freeze the exact owner/role model for clean installation and object creation.
2. Complete the global + schema default ACL design for that role.
3. Add trigger function and trigger migration specification.
4. Complete the final RPC source and ACL inventory, including `archive_product`.
5. Reconcile schema constraints with approved product decisions.
6. Decide whether to use composite tenant-aware product foreign keys or rely on trusted RPC checks.
7. Produce an ordered migration manifest with preconditions and postconditions.
8. Run static SQL lint/review and then disposable-project installation/tests when a separate project is explicitly available.

## 5. Explicit safety status

- No SQL was executed.
- No Supabase project was queried or modified in this review.
- No production tables, policies, grants, RPCs, Auth users, backups, cron jobs, or Edge Functions were changed.
- No branch merge, deployment, or publication occurred.
- All findings are design/review work pending disposable-project verification.
