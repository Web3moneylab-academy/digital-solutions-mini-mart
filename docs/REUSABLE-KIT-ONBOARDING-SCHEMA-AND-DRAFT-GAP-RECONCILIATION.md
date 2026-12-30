# First-Shop Onboarding — Clean-Schema and SQL-Draft Gap Reconciliation

**Status:** Static design review only. No SQL executed; no migration approved.
**Date:** 2026-12-30 · **Branch:** `product-kit-foundation`

## Sources reviewed

- `docs/REUSABLE-KIT-FIRST-SHOP-ONBOARDING-CONTRACT-AND-RLS-RECONCILIATION.md`
- `docs/REUSABLE-KIT-CLEAN-INSTALL-SCHEMA-SPEC.md`
- `docs/REUSABLE-KIT-CLEAN-INSTALL-MIGRATION-MANIFEST.md`
- `docs/REUSABLE-KIT-ONBOARDING-IDEMPOTENCY-DESIGN.md`
- `docs/REUSABLE-KIT-MIGRATION-ROLE-AND-ACL-DECISION.md`
- `docs/REUSABLE-KIT-CATALOG-DETAILS.md`
- `docs/sql/REUSABLE-KIT-CORE-SCHEMA-DRAFT.sql`
- `docs/sql/REUSABLE-KIT-RLS-AND-ONBOARDING-DRAFT.sql`

The core schema draft identifies the onboarding fields: businesses require name and created_by, with NGN/₦/Africa-Lagos defaults and optional phone/address; business_members requires business_id, user_id and role, with a unique business/user pair and owner/manager/cashier role check; business_settings has one row per business and a low-stock default; audit_logs records tenant, actor, action, entity and details. This is reconstructed draft evidence, not proof of a clean hosted install.

## Blocking gaps

### G-01 — Function ownership is unspecified
The RLS/onboarding draft creates SECURITY DEFINER functions but does not explicitly assign a proven owner. SECURITY DEFINER alone does not establish safe execution or bypass RLS. Prove creation/assignment of the dedicated NOLOGIN NOBYPASSRLS role, membership/SET ROLE, function ownership and RLS behavior on a disposable hosted project. Do not fall back to a superuser, supabase_admin, table ownership or BYPASSRLS.

### G-02 — Trusted-role write policies are missing
The onboarding function writes businesses, business_members, business_settings, audit_logs and the request ledger. The draft supplies no narrow RLS policies for the intended trusted function owner. With a NOBYPASSRLS, non-table-owner role, these writes will be subject to RLS. Add table-specific policies bound to the Auth UID and the newly created business, only after role behavior is proven.

### G-03 — Membership SELECT policy can recurse
The draft's members_read_self_or_managers policy calls has_business_role; that helper reads business_members, the same table whose policy is running. A SECURITY DEFINER helper owned by a NOBYPASSRLS role remains subject to RLS. Design a non-recursive root SELECT policy for the exact membership lookup, separate from manager staff-list visibility, and test it.

### G-04 — Public gateway/private implementation split is absent
The draft places the full operation in a public SECURITY DEFINER function. Split this into a narrow public gateway and a private implementation, both with explicit trusted ownership, fixed empty search_path and fully qualified references. The private implementation must not be directly executable by browser roles. Prove auth.uid() propagation.

### G-05 — Auth deletion conflicts with ledger retention
The draft's ledger user_id foreign key uses ON DELETE CASCADE. That erases request-key history when an Auth user is deleted, contrary to the contract's unresolved replay-retention requirement. Decide a privacy-preserving retention/tombstone or documented expiry policy before migration; do not silently retain personal identifiers indefinitely or silently erase replay protection.

### G-06 — Ledger trusted RLS path is absent
The draft revokes browser grants and enables RLS on the ledger, but has no trusted-role policies for INSERT, SELECT FOR UPDATE or UPDATE. Add narrow policies for the captured user and exact request key, with no browser policy or grant. Verify PostgREST cannot expose the ledger.

### G-07 — Currency validation is too permissive
The draft accepts any three-letter uppercase currency code and accepts a caller-supplied symbol. The contract requires an explicit supported-currency allowlist and a server-controlled code/symbol mapping. Decide the Kit v1 currency set; do not assume arbitrary ISO-shaped values are supported.

### G-08 — Text normalization is incomplete
The draft trims and bounds several fields but does not reject control characters or fully specify phone normalization. Define canonical normalization, length bounds, accepted phone characters, Unicode behavior and boundary tests for name, phone and address.

### G-09 — Settings and audit semantics need to be frozen
The settings insert relies on schema defaults; verify low_stock_default and other required defaults against the final schema. Define the minimum audit fields and visibility. Actor must be the authenticated user. A successful logical create must produce one settings row and one audit event; replay must not duplicate either.

### G-10 — Private helper exposure/ACL is too broad or unproven
The draft grants private schema USAGE and helper EXECUTE to authenticated. Policy evaluation may require a narrow helper grant, but direct browser invocation must not become an unintended capability. Reconcile schema exposure, function ACLs and policy execution in the hosted disposable project; private must not be exposed through PostgREST.

### G-11 — Draft is not drift-safe
CREATE SCHEMA/TABLE IF NOT EXISTS, CREATE OR REPLACE FUNCTION and fixed DROP POLICY IF EXISTS can conceal incompatible objects or remove unexpected policies. Fresh install must fail closed on unknown objects; upgrades must be versioned and preconditioned. This review draft is not a repeatable migration.

## Required dependency order

1. Fresh-project preflight: supported Supabase/PostgreSQL version, migration identity, object creators and schema exposure.
2. Install and catalog-verify core schema, including business creator FK, membership uniqueness/role check, one-row-per-business settings and audit fields.
3. Prove dedicated trusted-role creation, membership, ownership transfer and NOBYPASSRLS behavior.
4. Establish schema/table/function/default ACLs for actual object creators; verify anon/authenticated have no dangerous privileges.
5. Install and test a non-recursive membership root policy.
6. Finalize ledger unique key, payload/completion constraints and Auth-deletion retention policy.
7. Install narrow trusted-role RLS policies for the ledger and each onboarding insert target.
8. Install private implementation and public gateway with explicit owners, fixed search paths, qualified references and exact grants.
9. Test Auth UID propagation, replay, concurrency and rollback with real hosted requests and failure injection.
10. Wire the browser UI only after backend gates pass; keep the feature flag disabled until separate release approval.

## Mandatory validation

- Trusted function owner is neither table owner nor BYPASSRLS; required writes succeed only through narrow policies.
- Direct authenticated inserts into businesses, business_members, settings, audit_logs and ledger are denied.
- Membership helper works without recursion; removed members and cross-tenant users are denied.
- Private implementation is unavailable to browser roles through PostgREST/SQL API.
- Auth UID remains the caller through gateway to private implementation.
- Same-user/same-key/same-payload replay returns one business; payload mismatch conflicts; distinct keys create distinct shops; concurrent requests create exactly one set of rows.
- Injected failures after each write boundary roll back all rows; Auth deletion follows the approved retention design.
- Currency allowlist, server-derived symbol, timezone, text normalization and bounds are enforced.
- Effective table, column, schema and function ACLs are verified, including PUBLIC and inherited grants.
- Unknown schema/policy/function drift causes installation to stop.

## Decision register

| Area | Conclusion |
|---|---|
| Core onboarding columns | Identified in draft; hosted clean-install validation pending |
| Atomic creation/idempotency | Algorithm documented; SQL draft not safe to run |
| Membership recursion | Blocking defect in current draft |
| Trusted role/ownership | Unproven; blocking |
| Trusted-role write policies | Missing; blocking |
| Ledger retention on Auth deletion | Contradiction; decision required |
| Currency and text validation | Incomplete |
| Private function ACL/exposure | Incomplete |
| Drift-safe migrations | Incomplete |

**Release status: NOT INSTALL-READY.** No SQL run, no Supabase project created or changed, no production resources changed. `ENABLE_FIRST_SHOP_CREATION=false`; create-shop remains disabled.