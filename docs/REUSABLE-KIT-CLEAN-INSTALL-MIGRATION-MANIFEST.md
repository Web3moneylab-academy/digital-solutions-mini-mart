# Reusable Kit Clean-Install Migration Manifest

**Status:** Reconciliation document only — not an executable migration, installation guide, or release approval.  
**Branch:** `product-kit-foundation`  
**Review date:** 2026-12-30  
**Production boundary:** No production database, Auth, Storage, Edge Function, cron, secrets, or live application resources are changed by this document.

## 1. Decision

The repository now contains enough read-only catalog evidence to define a reliable migration order, but it does **not** yet contain a complete, tested installation sequence. Keep the core schema, privilege, RLS/onboarding, and function files as review drafts. Do not rename them as migrations or run them against the live DIGITAL SOLUTIONS Mini-Mart.

The clean Kit is a customer-owned Supabase installation. It must not inherit production tenant IDs, users, business data, Cloud billing/provisioning objects, or the production-only backup worker.

## 2. Source documents reconciled

| Source | What it establishes | Remaining limitation |
|---|---|---|
| `REUSABLE-KIT-CLEAN-INSTALL-SCHEMA-SPEC.md` | Scope boundary, invariants, proposed dependency order | Earlier column inventory was incomplete; use the later catalog addenda |
| `REUSABLE-KIT-FUNCTION-AND-SCHEMA-REVIEW.md` | Ten-table columns/defaults, six non-constraint indexes, RPC behavior findings | Does not include authoritative executable definitions for every function |
| `REUSABLE-KIT-CATALOG-DETAILS.md` | Foreign keys/delete actions, constraints, policy catalog evidence, triggers | Production policy set is evidence, not the proposed Kit authorization model |
| `sql/REUSABLE-KIT-CORE-SCHEMA-DRAFT.sql` | Reconstructed ten-table schema, constraints and indexes | Not executed; no triggers, RLS, grants or RPCs |
| `REUSABLE-KIT-SECURITY-BASELINE-DESIGN.md` | Least-privilege design and security acceptance requirements | Some implementation details still require reconciliation |
| `sql/REUSABLE-KIT-PRIVILEGE-BASELINE-DRAFT.sql` | Initial browser table-grant matrix from current frontend source | Does not finish default ACL, sequence, schema, or function ACL work |
| `REUSABLE-KIT-FRONTEND-PERMISSION-MAP.md` | Current page's direct Supabase reads/writes and RPC calls | Static scan of current page, not a runtime trace of every repository file |
| `sql/REUSABLE-KIT-RLS-AND-ONBOARDING-DRAFT.sql` | Proposed tenant policies, role helper, first-shop RPC and request ledger | Deliberately rolled back; function and policy behavior is untested |
| `REUSABLE-KIT-ONBOARDING-IDEMPOTENCY-DESIGN.md` | Caller-scoped request key and replay/concurrency contract | Requires disposable-project concurrency and failure-injection tests |

## 3. Proposed migration sequence and dependencies

This is the order to implement after the open gates in section 4 are closed. File names are illustrative.

| Order | Proposed migration unit | Depends on | Required contents / checks |
|---:|---|---|---|
| 0001 | Extensions and schema boundary | Fresh Supabase Auth project | Confirm UUID function availability; create `private`; revoke PUBLIC/anon access; verify schema owner and exposed-schema configuration |
| 0002 | Profile table and Auth profile trigger | 0001, `auth.users` | Create `profiles`; define reviewed `handle_new_user()`; attach Auth trigger; test signup, null/invalid metadata, rollback and profile uniqueness |
| 0003 | Tenant roots | 0001, Auth | Create `businesses`, then `business_members`; preserve creator and membership FKs, role check, unique (business_id,user_id) |
| 0004 | Tenant authorization helper | 0003 | Create `private.has_business_role(uuid,text[])`; SECURITY DEFINER, fixed empty search_path, fully qualified references, explicit owner and EXECUTE ACL review |
| 0005 | Business settings | 0003 | Create one-row-per-business settings table and low-stock check |
| 0006 | Operational tables | 0003, 0005 | Create products, sales, sale_items, expenses, stock_movements and audit_logs in FK dependency order |
| 0007 | Constraints and indexes reconciliation | 0003–0006 | Verify all catalogued PK/unique/check/FK definitions and six non-constraint indexes; avoid duplicate constraint indexes |
| 0008 | Timestamp triggers | 0002–0007 | Recreate `set_updated_at()` and attach only to profiles, businesses, business_settings and products as confirmed; verify exact trigger columns and behavior |
| 0009 | RLS policy baseline | 0004–0008 | Enable RLS on all ten app tables; install the deliberately narrowed Kit policy set; verify cashier visibility and cross-tenant denial |
| 0010 | Table, schema and default privileges | 0001–0009 | Apply actual migration-owner defaults; revoke dangerous browser privileges; grant only current frontend operations; verify effective privileges, including inherited PUBLIC rights |
| 0011 | Transactional business RPCs | 0004–0010 | Install reviewed private implementations and public wrappers for checkout, product save and sale void; test atomic stock/sale/audit behavior |
| 0012 | First-shop onboarding ledger and RPC | 0003–0010 | Create `business_onboarding_requests`; then create idempotent `create_business_with_owner`; grant authenticated EXECUTE only; test replay, payload mismatch, concurrency and rollback |
| 0013 | Optional staff-management operations | 0004, 0009–0010 | Only when staff write UI is implemented; owner-only scoped RPCs, role allowlist, last-owner protection and audit trail |
| 0014 | Optional backup/restore | 0004, 0009–0012 | Separate design and release gate; do not ship current restore/backup behavior until coverage, tenant validation, storage privacy, owner authorization, rate limits and restore tests pass |

### Dependency notes

- The membership helper must exist before policies that invoke it.
- The onboarding ledger depends on both Auth identity and the businesses table; the onboarding RPC depends on the ledger, settings table, helper, grants and RLS design.
- Public RPC wrappers and private implementations are separate security objects. Record signatures, ownership, security mode, search_path, callers and EXECUTE ACLs for each.
- The profile Auth trigger and updated-at triggers are absent from the core schema draft and must not be silently omitted from a finished install.
- The current frontend invokes `restore_business_backup`. If the optional restore migration is not release-ready, the restore UI/action must remain disabled or be removed from the customer Kit build. Do not expose an unimplemented or unsafe RPC merely to preserve a menu item.
- Production-specific backup archives, Edge Function, cron, Vault secret, Storage bucket, and hard-coded business UUID are excluded. Cloud subscriptions, platform staff, invitations and provisioning are also excluded from the standalone Kit.

## 4. Reconciliation findings and unresolved gates

### A. Schema reconstruction

**Resolved at documentation level:** The ten application tables' columns, defaults, nullability, key constraints, foreign-key actions, checks and six non-constraint indexes are now recorded across the schema review and catalog addendum.

**Still required before migration authoring:**
- Verify the draft against a newly created Supabase project, including exact data types, FK names/actions, uniqueness semantics and default expressions.
- Decide whether to retain single-column product references in `sale_items` and `stock_movements` with explicit trusted tenant checks, or add tenant-aware composite references. The current product FK does not itself prove that a referenced product belongs to the same business.
- Preserve historical Auth user references deliberately; do not accidentally change their NO ACTION behavior.
- Document business deletion's cascade across tenant data before customer release.

### B. RLS policy set

The production catalog lists the original policy set, while the Kit draft deliberately removes the direct business-creation and self-owner membership bootstrap paths and narrows staff writes. This is a security redesign, not a one-for-one policy copy.

The Kit draft creates a smaller set of policies (21 in the current draft) and leaves business-member writes disabled pending separate staff-management RPCs. It also includes policies for settings and stock movements that the current page does not directly use. This is acceptable only if the final grant matrix remains narrower than the policy set and the extra policies are intentional.

Before approval:
- Generate a machine-readable comparison of every production policy and every Kit policy, including command, USING and WITH CHECK expressions.
- Confirm there are no leftover permissive policies after a clean install; PostgreSQL permissive policies combine with OR.
- Test owner, manager, cashier, removed member, second tenant and unauthenticated cases through the actual Supabase API.
- Test cashier sale-item reads against both sale ID and business ID, and require the parent sale to belong to the cashier.
- Confirm the chosen schema/function privileges allow policy helper evaluation without making `private` an exposed PostgREST schema.

### C. Table grants and default ACLs

The current browser grant draft matches the visible page's direct operations:

- `businesses`: SELECT and column UPDATE on phone/address.
- `business_members`: SELECT only.
- `products`: SELECT and column UPDATE on is_active (archive path).
- `sales`, `sale_items`: SELECT only.
- `expenses`: SELECT and INSERT.
- `profiles`, `business_settings`, `stock_movements`, `audit_logs`: no direct browser table grants.

The corresponding RLS policies must still constrain each operation. In particular, table-level UPDATE policy eligibility does not override column-level GRANT restrictions.

**Open security gate:** The privilege draft revokes table privileges from PUBLIC, anon and authenticated and explicitly removes TRUNCATE, REFERENCES and TRIGGER. It does not yet constitute a complete ACL migration. It must also address:
- actual object-creating migration role and creator-specific default privileges;
- schema USAGE and sequence privileges where applicable;
- function EXECUTE grants for public wrappers and private helpers;
- effective privileges inherited through PUBLIC or role membership;
- platform-created objects whose owner/default ACL differs from the normal migration role.

The production review established that a normal `postgres` migration session cannot alter `supabase_admin` default ACLs. Do not grant extra role membership to work around this. On a disposable project, inspect the actual role/owner behavior and prove that future application objects are safe under the role that creates them.

### D. Private schema helper privilege question

The RLS/onboarding draft grants `USAGE` on `private` and EXECUTE on `private.has_business_role` to authenticated. The security design cautions against granting general private-schema usage merely to make helpers callable through PostgREST.

Reconcile this explicitly: determine the minimum schema/function privileges needed for PostgreSQL to evaluate the helper from RLS expressions, confirm that `private` is not exposed as a PostgREST schema, and prove authenticated users cannot invoke unintended private functions. Do not resolve this by broadly exposing the schema.

### E. First-shop onboarding

The current draft's request ledger and RPC are intentionally coupled in one transaction:
- unique (user_id, request_key);
- user identity derived from `auth.uid()`;
- normalized payload comparison;
- same-key replay returns the same business;
- different payload under the same key is rejected;
- business, owner membership, settings and audit event are created atomically.

This design is coherent with the current multi-shop picker, but product policy must explicitly confirm that a user may create multiple shops by starting distinct requests with distinct keys. Test concurrent calls, injected failures at every insert, rollback, Auth deletion and the RESTRICT business FK. Keep the ledger inaccessible to browser table operations.

### F. Transactional RPCs and business-rule mismatches

The current source review found:
- Checkout accepts cash/POS/transfer while the sales table also permits `other`.
- Product save requires selling price greater than zero while the table constraint permits zero.
- Checkout should aggregate duplicate product lines before stock validation.
- Product save does not handle SKU, barcode, category, unit or is_active; archive currently uses direct column UPDATE.
- Restore needs explicit validation that sale-item product IDs belong to the target business; current product FK is not tenant-composite.
- Restore idempotency and missing sale-item behavior need explicit tests.

These decisions must be resolved and documented before RPC migration files are generated.

### G. Triggers and Auth integration

The core schema draft does not include:
- `public.handle_new_user()` and its Auth user trigger for profile creation;
- `public.set_updated_at()` and the four confirmed updated-at triggers.

Both must be reconstructed from reviewed source, with explicit security mode, search_path, ownership, trigger events and failure behavior. Trigger functions should not be callable as public application RPCs.

### H. Restore and backup scope

The current frontend permission map includes `restore_business_backup`, but the restore hardening SQL remains an untested proposal. The production backup Edge Function is single-business, production-ID-specific and incomplete for a reusable multi-tenant Kit. Do not port it.

Before enabling backup/restore in the Kit, settle table coverage (including stock movements and audit logs), consistent snapshot behavior, private storage access, owner-only requests/downloads, size/rate limits, retention, checksum/manifest validation, cross-tenant references, and transactional rollback. Otherwise ship the core Kit with those controls unavailable.

## 5. Mandatory disposable-project verification

A fresh customer-like Supabase project must pass all of the following before any migration is called install-ready:

1. Apply every migration in order from an empty project with no manual undocumented SQL.
2. Verify all ten tables, columns, defaults, constraints, FK actions and indexes.
3. Verify Auth signup creates a profile and updated_at triggers update only intended rows.
4. Verify RLS is enabled on every application table and no unintended permissive policy remains.
5. Verify effective privileges for anon and authenticated: no TRUNCATE, REFERENCES or TRIGGER; exact SELECT/INSERT/UPDATE/DELETE rights; safe sequence and function rights.
6. Verify the actual migration owner and future-object default ACL behavior.
7. Verify all SECURITY DEFINER functions' owner, search_path, fully qualified references, and authorization checks.
8. Verify only intended public RPCs are callable by authenticated users; anon and PUBLIC cannot call them.
9. Verify owner/manager/cashier permissions and cross-tenant denial for every table and RPC.
10. Verify checkout, duplicate product lines, concurrent checkout, stock depletion, void, and audit consistency.
11. Verify product save field behavior and documented price/payment rules.
12. Verify onboarding first call, same-key replay, payload mismatch, concurrent requests, failure injection, and multi-shop policy.
13. Verify removed membership loses access after a fresh authorized request.
14. Verify restore is absent/disabled unless its full acceptance plan passes.
15. Confirm no production UUIDs, users, business records, secrets, backup resources or Cloud platform dependencies exist in the Kit package.

## 6. Release status

**Not install-ready.** This manifest defines the implementation order and the remaining gates. The SQL drafts still end in ROLLBACK or are otherwise marked proposal-only. No SQL has been run against production, no migration has been deployed, no live frontend has been changed by this work, and no merge to `main` is authorized by this document.

Next safe task: produce a line-by-line policy/grant/function dependency matrix and resolve the private-schema/default-ACL questions before converting any draft into numbered migration files.


---

## 7. Binding migration-order and supersession addendum — 2026-12-30

This addendum supersedes any earlier sequence or policy/grant assumptions in this manifest that conflict with the latest authorization dependency graph, RPC-body gap register, and approved product decisions.

### Authoritative dependency order

The following is a planning order, not permission to generate or execute migrations before the gates pass:

1. **Preflight and environment proof:** record hosted Supabase/PostgreSQL version, actual migration `session_user` and `current_user`, schema ownership, role memberships/options, object-creation identity, exposed schemas, global and schema default ACLs. Prove the dedicated trusted-role approach in a disposable hosted project with the matching migration path.
2. **Schema and constraints:** create the clean tenant schema, indexes and explicit constraints. Enforce `selling_price > 0`; align stock/threshold integer semantics and numeric precision with UI/RPC contracts; settle same-tenant product references; exclude backup/restore and platform billing/provisioning objects.
3. **Role and ACL foundation:** only after feasibility proof, create/configure the dedicated `NOLOGIN`, non-table-owner, `NOBYPASSRLS` trusted role and narrowly grant required membership/ownership capabilities. Do not use `supabase_admin`, broad role escalation, BYPASSRLS or tenant-table ownership. Configure defaults for the actual object creator and prove future-object sentinel ACLs.
4. **Private authorization root:** create the membership helper with explicit owner, fixed empty search_path and fully qualified references. Establish the non-recursive `business_members` root policy for the trusted role first; that root policy must not invoke the helper. Prove no policy/helper cycle before adding dependent policies.
5. **Tenant RLS:** enable RLS and install only the final Kit policy set. Add narrowly scoped trusted-role policies for each required operation. Do not copy production policies wholesale; permissive policies OR together. Add browser policies only where a direct browser grant and shipped UI operation both require them.
6. **Trusted implementations:** create private transaction implementations with explicit ownership and narrow dependencies. Confirm `auth.uid()` survives the gateway-to-implementation call chain, and each function validates the current membership, role, tenant IDs and business invariants.
7. **Public gateways and onboarding:** create public SECURITY DEFINER gateways owned explicitly by the proven trusted role; grant EXECUTE only to authenticated for the intended public API. Internal implementations remain unavailable to anon/PUBLIC/authenticated direct invocation. Treat onboarding bootstrap as a separately tested path.
8. **Function and schema ACL closure:** revoke unintended PUBLIC/anon EXECUTE by exact signature; grant only the necessary gateway and helper access. Verify private schema is not PostgREST-exposed. Check both schema USAGE and function EXECUTE requirements rather than granting broadly.
9. **Triggers and Auth integration:** install timestamp triggers and the Auth profile trigger as a separately reviewed security path. Decide and prove trigger function ownership, SECURITY DEFINER/INVOKER mode, profile insert rights and signup failure semantics. Trigger invocation must be tested separately from direct RPC execution.
10. **Frontend integration:** remove restore UI/calls; add checkout payment method `other`; replace direct archive UPDATE with `archive_product`; integrate multi-shop onboarding with stable distinct request keys; implement checkout idempotency before release.
11. **Verification and evidence:** run fresh install, exact no-op rerun, later versioned migration, privilege sentinels, role matrix, policy-cycle tests, cross-tenant tests, failure injection, concurrency, trigger/signup, archive-vs-checkout race, and full frontend API reconciliation. Record evidence and unresolved exceptions.

### Non-negotiable sequencing rules

- Ordering alone does not cure RLS recursion; the root membership policy must be structurally non-recursive.
- A SECURITY DEFINER function owned by a NOBYPASSRLS non-table-owner role remains subject to RLS. Its exact writes need explicit policies.
- Never assign a SECURITY DEFINER owner implicitly to the migration executor.
- Never use `CREATE TABLE IF NOT EXISTS`, `CREATE OR REPLACE FUNCTION`, or fixed-name policy drops to silently accept unknown drift. Fresh install must fail on conflicting pre-existing objects; upgrades must be versioned and assert expected prior state.
- Explicitly revoke old column-level UPDATE ACLs where needed before granting the approved contact columns.
- Checkout request idempotency, tenant-consistent product references, numeric/stock semantics, and actual trusted-role hosted feasibility are release blockers until resolved and tested.

**Status remains NOT INSTALL-READY.** This document remains a manifest/design artifact; no SQL has been run and no production resource, merge, deployment or customer publication is authorized.
