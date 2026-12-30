# Reusable Kit Migration-by-Migration Reconciliation

**Status:** Documentation-only reconciliation of the current SQL drafts and authorization design.  
**Date:** 2026-12-30  
**Branch:** `product-kit-foundation`  
**Release status:** NOT INSTALL-READY.  
**Safety:** No SQL was executed. No Supabase project, role, grant, policy, migration, production resource, or deployed application was changed.

## 1. Executive finding

The branch does not yet contain a formal `supabase/migrations/` sequence. The current database artifacts are review drafts under `docs/sql/`; the core-schema and RLS/onboarding scripts are explicitly transactional review scripts ending in ROLLBACK. The privilege baseline is also a rolled-back proposal. They are not customer-installable migrations.

This reconciliation therefore defines the migration units that should be authored only after the listed gates close. It does not convert or execute the drafts.

## 2. Source-of-truth hierarchy

Use this precedence when source documents conflict:

1. User-approved product decisions recorded for the reusable Kit.
2. `REUSABLE-KIT-TRUSTED-FUNCTION-AUTHORIZATION-MODEL.md`.
3. `REUSABLE-KIT-AUTHORIZATION-DEPENDENCY-GRAPH-RECONCILIATION.md` and `REUSABLE-KIT-FUNCTION-TRIGGER-FK-POLICY-ADJACENCY.md`.
4. `REUSABLE-KIT-RPC-BODY-AUTHORIZATION-GAP-REGISTER.md`.
5. `REUSABLE-KIT-CLEAN-INSTALL-MIGRATION-MANIFEST.md` and its binding addenda.
6. Earlier frontend permission maps and SQL drafts only where not superseded.

Known supersessions: no direct browser product UPDATE; archive uses `archive_product`; public gateways target the dedicated trusted SECURITY DEFINER owner model subject to hosted proof; private implementations are not browser-executable; backup/restore is excluded from Kit v1; checkout requires a durable idempotency key; browser configuration must never fall back to the production Supabase project.

## 3. Actual draft inventory and limitations

| Artifact | What it currently defines | What it does not establish |
|---|---|---|
| `docs/sql/REUSABLE-KIT-CORE-SCHEMA-DRAFT.sql` | Ten application tables, their draft constraints and indexes | Auth/timestamp triggers, RLS, grants, RPCs, validated clean-install behavior |
| `docs/sql/REUSABLE-KIT-PRIVILEGE-BASELINE-DRAFT.sql` | Initial browser table grant matrix and dangerous-privilege revocations | Complete creator/default ACL strategy, sequence ACLs, final helper/gateway ACLs, verified effective privileges |
| `docs/sql/REUSABLE-KIT-RLS-AND-ONBOARDING-DRAFT.sql` | Membership helper, onboarding ledger/RPC, browser policies | Dedicated-owner integration, trusted-role policies, final policy graph, hosted JWT behavior and complete runtime tests |
| `docs/REUSABLE-KIT-TRUSTED-FUNCTION-AUTHORIZATION-MODEL.md` | Proposed trusted role, non-recursive membership root, gateway/implementation split and operation matrix | Actual hosted migration feasibility and executable function bodies |
| `docs/REUSABLE-KIT-RPC-BODY-AUTHORIZATION-GAP-REGISTER.md` | Required body behavior for onboarding, checkout, product save/archive and void | Complete final SQL and proven runtime behavior |

The core schema draft is not a migration merely because it contains CREATE TABLE statements. Its review transaction rolls back. The other SQL drafts also remain inert proposals. No migration history or version ledger is established by these files.

## 4. Proposed ordered migration units

The order below is a target architecture, not an authorization to create or run migrations. Each unit must be versioned, fail closed on unexpected existing objects, and have its own preflight, postflight and rollback plan.

### M000 — Installation preflight and environment contract

**Inputs:** Customer-owned fresh Supabase project; supported hosted PostgreSQL version; customer-owned publishable frontend configuration.

**Operations:** Read-only inspection only. Record `session_user`, `current_user`, actual object-creating identity, PostgreSQL/Supabase version, role memberships and SET options, schema owners, exposed schemas, global/schema default ACLs, existing objects and migration history.

**Must not:** Create roles, alter ACLs, create application objects, inspect or import production customer data, use `supabase_admin` as a workaround, or embed production project URL/keys.

**Pass gate:** The actual supported migration path is known; target is clean; hosted dedicated-role feasibility has a separately approved disposable test record. If not, stop before M001.

**Rollback:** None; read-only.

### M001 — Application schema boundary and trusted-role foundation

**Depends on:** M000; proven ability for the supported migration identity to create and assign a dedicated role.

**Objects:** Non-login `mini_mart_rpc_owner` (or the finally approved name); private non-exposed schema; narrowly scoped schema/role membership settings.

**Required ownership/security:** NOLOGIN, NOINHERIT as selected, NOSUPERUSER, NOCREATEDB, NOCREATEROLE, NOREPLICATION, NOBYPASSRLS; not a table/schema owner; not granted to browser roles, humans, `service_role`, or `supabase_admin`.

**ACL rules:** No broad CREATE after function creation; no unrelated table, sequence, schema or role privileges. Do not configure global defaults until creator identity and global/schema composition are fully inventoried. Do not change `supabase_admin` defaults.

**Pass gate:** Exact role attributes/membership, ownership and effective privileges match the approved manifest. Future-object sentinel tests prove the intended defaults for each actual creator.

**Rollback:** Drop only newly created objects/role if unreferenced and if the migration can safely reverse its own changes; otherwise halt and require a reviewed repair. Never cascade through unknown dependencies.

### M002 — Tenant root tables

**Depends on:** M001; Auth schema availability.

**Objects:** `profiles`, `businesses`, `business_members`.

**Dependencies:** `auth.users(id)`; UUID generation; business/member uniqueness and role constraints; deliberate FK delete actions.

**Ownership:** Application tables remain owned by the migration/table owner, not `mini_mart_rpc_owner`.

**Pass gate:** Exact columns, defaults, nullability, key names, FK actions and tenant uniqueness match the final schema contract. Do not silently alter historical Auth FK behavior.

**Rollback:** Drop only tables created by this migration, in reverse FK order, only on an empty installation and only after verifying no dependent objects/data. Customer upgrades require a forward repair, not destructive rollback.

### M003 — Business settings and operational tables

**Depends on:** M002.

**Objects:** `business_settings`, `products`, `sales`, `sale_items`, `expenses`, `stock_movements`, `audit_logs`.

**Dependencies:** Tenant root FKs; sale-to-item relationships; product references; indexes and constraints.

**Must resolve before authoring:** Same-tenant product references (composite FK or explicit invariant enforced in every trusted write); positive selling price; numeric precision/rounding; whole-number versus fractional stock/threshold/quantity; delete behavior; all FK/index names and actions.

**Pass gate:** Fresh-project catalog comparison confirms exact constraints and indexes, including tenant consistency. No application data imported.

**Rollback:** Reverse dependency order only for empty fresh install; never cascade or drop populated customer tables.

### M004 — Creator-specific ACL defaults and browser privilege baseline

**Depends on:** M001–M003 and proven object creator identities.

**Objects:** Creator-specific global/schema default ACLs where required; explicit schema, table, sequence and function ACLs; browser role privileges.

**Browser target for v1:**
- `businesses`: SELECT and column UPDATE on approved phone/address fields only.
- `business_members`: SELECT only.
- `products`: SELECT only; no UPDATE, INSERT or DELETE.
- `sales`, `sale_items`: SELECT only.
- `expenses`: SELECT and INSERT, with RLS enforcing actor identity and tenant membership.
- `profiles`, `business_settings`, `stock_movements`, `audit_logs`, `business_onboarding_requests`: no direct browser table grants.
- No browser TRUNCATE, REFERENCES or TRIGGER.

**Important:** Revoke stale column-level UPDATE ACLs explicitly before relying on table-level revokes. PUBLIC and inherited grants must be included in effective-privilege checks. Do not use broad grants as a substitute for exact per-operation ACLs.

**Pass gate:** Catalog and `has_*_privilege` sentinels prove exact effective privileges for anon, authenticated, service role and trusted owner; future table/sequence/function objects created by each actual creator inherit only intended defaults.

**Rollback:** Restore only ACLs captured by the migration's preflight snapshot. If unknown grants or drift are detected, abort rather than overwrite.

### M005 — Non-recursive membership authorization root

**Depends on:** M002 and M004.

**Objects:** `private.current_user_has_business_role` (final signature/name subject to review); trusted-role SELECT policy on `business_members`; browser membership SELECT policy.

**Order inside migration:** Create helper with explicit trusted owner and fixed empty search_path; grant only the minimum schema/function access needed for policy evaluation; establish the trusted-role root policy that does not call the helper; then create helper-dependent browser policies.

**Forbidden:** Any policy/helper cycle, including membership root policy calling the helper; any helper accepting caller-supplied user ID; exposing private schema via PostgREST.

**Pass gate:** Dependency graph is acyclic; actual policy evaluation works for owner/manager/cashier and second tenant; authenticated cannot assume trusted role or enumerate membership through a direct private API; minimum schema USAGE/EXECUTE semantics are proven.

**Rollback:** Drop policies before helper; revoke exact grants; drop helper only if no dependent policies/functions remain.

### M006 — Tenant RLS baseline and trusted-role operation policies

**Depends on:** M005; all tenant tables exist.

**Objects:** RLS enablement on all ten application tables; final browser policies; exact trusted-role policies per table/command.

**Trusted-role operations must match function needs only:** onboarding ledger SELECT/INSERT/UPDATE; businesses INSERT for bootstrap; business_members INSERT for owner bootstrap and SELECT for membership checks; business_settings INSERT; products SELECT/INSERT/UPDATE; sales INSERT/SELECT/UPDATE; sale_items SELECT/INSERT; stock_movements INSERT; audit_logs INSERT. Final operation set must be reconciled against exact function bodies, not copied blindly from this summary.

**Browser policy boundaries:** Tenant-scoped reads; cashier sees own sales/items/expenses; owner/manager tenant visibility; expense INSERT requires `recorded_by = auth.uid()`; no browser write paths for products, sales, sale_items, members, settings, movements, audit or onboarding ledger.

**Pass gate:** No unintended permissive legacy policies remain; permissive-policy OR behavior is accounted for; RLS applies to the trusted owner (NOBYPASSRLS, non-table-owner); all role/tenant matrix tests pass.

**Rollback:** Remove only policies created by this migration and restore prior RLS flags only on a clean disposable target. Customer upgrades use forward correction.

### M007 — Trusted private implementations

**Depends on:** M005–M006; final table/constraint/trigger contracts.

**Objects:** Private implementations for onboarding, checkout, save product, archive product and void sale; internal helpers as required.

**Required behavior:** Follow the RPC body gap register statement-by-statement. Derive actor from `auth.uid()`; validate membership/role and exact business scope; lock deterministically; use server-derived prices/costs; perform atomic writes; validate same-tenant product references; write audit/movements consistently.

**Release blockers:** Checkout request idempotency; duplicate-line aggregation; numeric and rounding semantics; stock quantity semantics; archive-versus-checkout race; void concurrency; failure-injection rollback; all product/tenant FK invariants.

**Ownership:** Explicit trusted role; never implicit migration executor. Private implementation EXECUTE is restricted to the trusted owner role; browser roles cannot call them directly.

**Pass gate:** Each body and every SQL read/write/lock/trigger side effect reconciled to the trusted-role policy matrix; no client-supplied actor authority; all failure and concurrency tests pass.

**Rollback:** Drop exact new functions in dependency order and revoke exact grants. Do not use broad function drops or `CREATE OR REPLACE` to mask signature/body drift.

### M008 — Public RPC gateways

**Depends on:** M007; successful real-JWT hosted proof that nested calls preserve `auth.uid()`.

**Objects:** Public SECURITY DEFINER gateways for `create_business_with_owner`, `checkout_sale`, `save_product`, `archive_product`, `void_sale` (final public signatures only).

**Ownership/ACL:** Explicit `mini_mart_rpc_owner` ownership; fixed empty search_path; fully qualified implementation calls; EXECUTE revoked from PUBLIC and anon; EXECUTE granted only to authenticated for intended signatures. Private implementations remain unavailable to authenticated/anon.

**Pass gate:** Through PostgREST with actual authenticated JWT, gateway preserves caller identity into implementation; anonymous calls fail; authenticated can invoke only intended public gateways; no unintended PUBLIC EXECUTE or private schema exposure.

**Rollback:** Revoke gateway EXECUTE first, then drop exact public gateways. Private implementation cleanup remains M007's responsibility.

### M009 — Auth profile and updated-at triggers

**Depends on:** M002, M004 and chosen trigger security path.

**Objects:** `handle_new_user()` and Auth trigger; `set_updated_at()` and triggers on profiles, businesses, business_settings and products only where confirmed.

**Special boundary:** Trigger functions are trigger-only, not browser RPCs. Decide owner, invoker/definer mode, function ACL and profile insert RLS path explicitly. Do not assume trigger execution has the same behavior as direct RPC execution.

**Pass gate:** Real Auth signup creates one profile; duplicate/invalid metadata behavior is safe; signup failure semantics are known; updated_at changes only intended rows; trusted product updates and allowed business contact updates trigger correctly.

**Rollback:** Detach exact triggers before dropping their functions. Do not modify Supabase-managed Auth triggers.

### M010 — Frontend/API contract and customer configuration

**Depends on:** M008–M009 and completed source-level audit.

**Required frontend changes:** Remove backup/restore UI, handlers and RPC references; use `archive_product` instead of direct products UPDATE; add checkout idempotency key and `other` payment method; implement first/additional-shop onboarding with stable user-scoped request keys; preserve authenticated zero-membership state; use customer-owned Supabase publishable configuration with no production fallback.

**Pass gate:** Repository-wide API scan matches grants/RLS/RPC signatures; no production URL/key, business UUID, data, secret or production-specific resource is packaged. Sales/expense list caps are disclosed or replaced by pagination/aggregation.

**Rollback:** Revert frontend changes independently of database migration state; do not undo committed customer data or schema with a blind reset.

### M011 — Fresh-install, upgrade, drift and release verification

**Depends on:** M000–M010.

**Required tests:** Empty install; exact no-op rerun; next versioned migration; drift detection; ACL sentinels; role membership and ownership; policy graph; cross-tenant access; RLS owner behavior; signup; JWT gateway identity; onboarding replay/mismatch/concurrency/failure injection; checkout idempotency/concurrency/stock; save/archive/checkout race; void concurrency; trigger behavior; full frontend API reconciliation.

**Pass gate:** All required tests pass on disposable customer-like hosted Supabase project matching supported Postgres version and actual migration identity. Evidence is recorded. No unresolved blocker is waived implicitly.

**Rollback:** Migration-specific documented reversal or forward repair. No production rollback is authorized by this plan.

## 5. Object-level dependency matrix

| Object | Created/changed in | Required owner / access | Depends on |
|---|---|---|---|
| `profiles` | M002 | Table owner remains migration/table owner; browser no direct grants | `auth.users`, Auth profile trigger |
| `businesses` | M002 | Table owner; authenticated SELECT + phone/address UPDATE; trusted bootstrap INSERT | Auth user, membership helper/RLS |
| `business_members` | M002 | Table owner; browser SELECT; trusted role SELECT root + bootstrap INSERT | businesses, auth.users, non-recursive helper |
| `business_settings` | M003 | Table owner; no browser grants; trusted bootstrap INSERT | businesses |
| `products` | M003 | Table owner; browser SELECT; trusted role exact S/I/U | businesses, stock movement and timestamp trigger |
| `sales` | M003 | Table owner; browser SELECT; trusted role S/I/U as functions require | businesses, members, sale_items |
| `sale_items` | M003 | Table owner; browser SELECT; trusted role S/I | sales, same-tenant product integrity |
| `expenses` | M003 | Table owner; browser SELECT/INSERT with RLS actor/tenant checks | businesses, members |
| `stock_movements` | M003 | Table owner; no browser grants; trusted role INSERT | businesses, products, sales |
| `audit_logs` | M003 | Table owner; no browser grants; trusted role INSERT | businesses, Auth actor |
| `business_onboarding_requests` | M007 or a separate M006a before onboarding function | Table owner; no browser grants; trusted role ledger access | auth.users, businesses |
| `private.current_user_has_business_role` | M005 | Explicit trusted owner; minimum policy-evaluation EXECUTE | business_members trusted root policy |
| Private RPC implementations | M007 | Explicit trusted owner; EXECUTE only to trusted owner | RLS policies, tables, helper, triggers |
| Public RPC gateways | M008 | Explicit trusted owner; authenticated EXECUTE only | private implementations, JWT context |
| Auth profile trigger function | M009 | Explicit trigger security/owner decision; no browser EXECUTE | profiles, Auth trigger |
| `set_updated_at()` | M009 | Trigger-only; no browser EXECUTE | target table update operations |

Note: The onboarding ledger may be placed in a distinct migration immediately before the onboarding implementation if that produces clearer dependency isolation. It must not be created after the function that references it.

## 6. Cross-migration hard stops

Do not generate executable migrations until all are closed:

1. Dedicated trusted-role creation/assignment works under the actual customer-hosted migration identity without privileged-role escalation.
2. The membership root policy and helper form a proven acyclic path.
3. Minimum private schema USAGE and helper EXECUTE privileges are proven without exposing private through PostgREST.
4. Every trusted function body has exact table/command/lock/trigger side effects reconciled to RLS.
5. Same-tenant product references are structurally or procedurally enforced for checkout, stock movements and void.
6. Checkout idempotency, duplicate product lines, receipt concurrency, payment methods, rounding and stock semantics are frozen.
7. Archive/checkout race and void concurrency are resolved.
8. Auth profile trigger owner, security mode and signup failure behavior are proven.
9. All older grant/policy assumptions are reconciled; no leftover permissive policy or column ACL survives.
10. Customer frontend cannot connect to production by default; backup/restore is fully absent from Kit v1.

## 7. Migration authoring and drift rules

- Use numbered, immutable migration files only after design gates pass.
- Each migration must assert expected prior state and fail on unknown objects, owners, ACLs, policies or version drift.
- Do not use `CREATE TABLE IF NOT EXISTS`, `CREATE OR REPLACE FUNCTION`, or fixed-name `DROP POLICY IF EXISTS` as a way to silently accept unknown state.
- A clean install and a later upgrade are separate acceptance paths.
- Capture preflight ACL/owner/policy state before any approved write; rollback must restore only known state.
- Keep platform-managed Supabase schemas and objects outside the Kit's ownership and migration scope.
- Never use `supabase_admin`, table ownership or BYPASSRLS as a fallback for failed trusted-role feasibility.
- Do not grant broad schema/table/sequence/function privileges to make a test pass.
- No migration may contain production IDs, records, secrets, backup resources, or production-only assumptions.

## 8. Current decision

**NOT INSTALL-READY.** This document reconciles the current drafts into an ordered, object-aware plan. It does not create numbered migrations, authorize a database write, authorize a disposable test, merge to `main`, deploy the app, or publish the Kit.

**Next safe task:** reconcile the exact proposed schema table definitions and constraints against the latest product decisions, then produce a machine-checkable schema acceptance checklist before any migration SQL is authored.
