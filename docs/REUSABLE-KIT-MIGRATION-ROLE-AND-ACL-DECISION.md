# Reusable Kit Migration-Owner and ACL Decision Record

**Status:** Review gate / implementation decision record. Not executable SQL.
**Branch:** product-kit-foundation
**Captured:** 2026-12-30
**Production impact:** None. No SQL was executed and no production resource was changed.

## 1. Purpose

The clean-install Kit needs a privilege model that is safe after installation and remains safe when later migrations create new tables, sequences, and functions. The production audit found creator-specific default ACLs and a meaningful difference between objects created by postgres and objects created by supabase_admin. The normal production migration session cannot alter supabase_admin defaults, and must not be elevated merely to work around that limitation.

This record prevents the Kit migration files from assuming that a role name, owner, or default ACL is the same across Supabase projects. The companion `docs/REUSABLE-KIT-MIGRATION-OWNERSHIP-AND-INSTALL-SEQUENCE.md` now records the Supabase documentation review of a dedicated `NOLOGIN` RPC-owner role: plausible under the standard `postgres` migration workflow, but not proven until role membership options, `SET ROLE`, ownership transfer, and RLS behavior pass in a disposable project.

## 2. Non-negotiable boundary

- Use a newly created, disposable Supabase project for all installation experiments.
- Never use the production project as a test target.
- Do not grant membership in supabase_admin, become superuser, or otherwise elevate the migration role to modify another role's defaults.
- Do not assume that postgres is the owner of every object created by Supabase platform services.
- Do not treat textual GRANT statements as proof of effective privileges.
- Do not expose the private schema through PostgREST.
- Do not grant browser roles TRUNCATE, REFERENCES, or TRIGGER on application tables.
- Keep service-role credentials out of the browser bundle and customer-facing configuration.

## 3. Required discovery on a disposable project

Before finalizing executable migrations, capture and review:

1. current_user, session_user, role membership and superuser status for the intended migration connection.
2. Owners of every application table, sequence, and function after installation.
3. Default ACL entries for the actual object-creating role in public and private.
4. Effective privileges for anon, authenticated, PUBLIC where inspectable, and the trusted server role.
5. Whether the migration connection can set defaults for its own created objects without changing another role's ACL.
6. Whether Supabase Auth triggers and platform-created objects have a different owner or ACL path.
7. Whether private is absent from the exposed PostgREST schema list.
8. Whether RLS expressions can evaluate the private membership helper without granting browser users general private-schema access or direct invocation of internal implementation functions.
9. Whether the migration role can create the proposed `NOLOGIN` RPC-owner role, grant the required PostgreSQL-version-specific membership options, assume it for function ownership transfer, and keep its functions subject to the intended RLS policies.

Record exact outputs and role/object owners in a disposable-project test report. Redact credentials and project secrets.

## 4. ACL design target

The target is the effective privilege state, not a particular role-name recipe.

### Browser table access

| Table | Authenticated direct access in Kit v1 | Notes |
|---|---|---|
| profiles | No table CRUD | Auth trigger creates profile; any profile UI needs a separately reviewed narrow path |
| businesses | SELECT; UPDATE only on phone/address columns | Creation only through atomic onboarding RPC |
| business_members | SELECT | Staff-management writes deferred |
| business_settings | No direct browser access | No current frontend operation |
| products | SELECT | Create/edit/archive through reviewed RPCs |
| sales | SELECT | All writes through checkout/void RPCs |
| sale_items | SELECT | All writes through checkout RPC |
| expenses | SELECT, INSERT | RLS must bind recorder to auth.uid and tenant membership |
| stock_movements | SELECT only if required by UI; otherwise none | No browser INSERT/UPDATE/DELETE |
| audit_logs | SELECT only if required by UI; otherwise none | No browser INSERT/UPDATE/DELETE |

For every table, anon must have no effective privileges. Neither anon nor authenticated may have effective TRUNCATE, REFERENCES, or TRIGGER privileges. No client role may receive direct DELETE on tenant data in v1.

Column-level grants must be checked with effective privilege functions as well as the table-level matrix. RLS remains mandatory; grants alone do not authorize rows.

### Function access

- Public RPC wrappers: revoke EXECUTE from PUBLIC and anon; grant only to authenticated where the API contract requires it.
- Private implementation functions: do not grant direct browser EXECUTE. A narrowly scoped policy helper may require a specific execution arrangement, which must be tested and documented.
- Trigger functions: no browser EXECUTE.
- Restore and backup functions: excluded from Kit v1.
- Every SECURITY DEFINER function: empty or otherwise fixed safe search_path, fully qualified object references, explicit identity/tenant/role checks, reviewed owner and narrow ACL. Prefer a dedicated `NOLOGIN`, `NOBYPASSRLS` owner for approved internal business functions only after the role/ownership/RLS proof passes; do not use `supabase_admin` membership or broad `BYPASSRLS` as a workaround.

### Sequence and schema access

The current schema draft uses UUID defaults and does not yet establish a need for browser sequence access. Do not grant sequence privileges pre-emptively. Verify whether any identity/serial columns or frontend operations actually require them.

Grant schema USAGE only where the API access path demonstrably requires it. The private schema must remain outside PostgREST's exposed schemas. Do not grant broad private-schema USAGE merely to make internal RPC implementations callable.

## 5. Required frontend alignment

The earlier privilege draft predates the approved archive RPC decision. Its direct product archive grant is obsolete.

Required Kit v1 browser behavior:
- products: SELECT only; product creation/editing use save_product; archiving uses archive_product.
- sales and sale_items: SELECT only; checkout and void are trusted RPC operations.
- Checkout selector includes cash, pos, transfer, and other.
- Restore UI, restore file handling, and restore RPC invocation are absent from the customer Kit bundle.
- Business creation uses create_business_with_owner; no direct browser INSERT on businesses.
- Onboarding request ledger has no browser table grants or policies.

Before release, scan the entire shipped browser bundle and source tree for direct writes that contradict this table. Static scans must be supplemented by runtime API tests.

## 6. Acceptance checks

Run these checks after a disposable install and after a second migration that creates representative new objects:

1. anon cannot SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, or create triggers on any application table.
2. authenticated has only the exact table and column privileges in the approved matrix.
3. authenticated cannot TRUNCATE, REFERENCES, or create triggers on application tables.
4. PUBLIC grants and inherited role membership do not reintroduce dangerous privileges.
5. New tables created by the documented migration role do not acquire dangerous browser grants by default.
6. New functions do not acquire unintended PUBLIC or anon EXECUTE.
7. New sequences do not acquire unnecessary browser privileges.
8. The test reports object owners and effective privileges, not only migration text.
9. private is not exposed through PostgREST.
10. Authenticated RLS queries can evaluate the role helper while direct browser calls to private implementation functions remain denied.
11. Public wrappers are callable by authenticated users only and enforce their own tenant and role checks.
12. The frontend has no direct product archive update, restore UI, or restore RPC reference.
13. A second tenant and cashier/manager/owner test set confirms row-level isolation independently of grants.

A failure in any item blocks Kit v1 release.

## 7. Decision rule if Supabase role behavior differs

If the disposable project shows that the documented migration role cannot establish a safe default ACL for objects it creates, do not silently change owners or elevate privileges. Stop and choose one of these reviewed paths:

- Use a documented migration connection/owner that is already authorized to establish its own defaults, with the exact role and ownership recorded; or
- Use explicit per-object ACL statements in every migration, plus a mandatory post-migration effective-privilege audit, while documenting the residual default-ACL risk for future objects.

The second path is not considered complete until the acceptance checks prove that later migrations cannot accidentally expose new objects. Platform-managed objects with different owners require a separately documented and tested treatment.

## 8. Disposable probe addendum — 2026-12-30

The controlled public-schema probe on `MiniMart-Disposable-Validation` confirmed the following for temporary objects created by `postgres`:

- A new public table inherited broad privileges for anon, authenticated and service_role, including TRUNCATE.
- A new public sequence inherited USAGE/SELECT/UPDATE for anon, authenticated and service_role.
- A new public function inherited EXECUTE for PUBLIC, anon, authenticated and service_role.

All probe objects and the isolated probe schema were dropped, and their absence was verified. No application migration or remediation SQL was run.

This evidence corrects an earlier assumption in the companion privilege proposal that postgres-created sequences did not need browser-role default-ACL review. The proposal was revised to require inspection and treatment of global and schema-specific defaults separately. PostgreSQL schema-specific defaults are additive to global defaults; a schema-level REVOKE alone does not cancel a global default grant.

The updated companion `docs/sql/PRIVILEGE-REMEDIATION-PROPOSAL.sql` is still a design document only. In particular, no procedure for changing `supabase_admin` defaults has been proven or authorized. Do not run a remediation test until the exact disposable-project test plan and scope are separately approved.

## 9. Transactional postgres default-ACL test — 2026-12-30

The user approved a narrowly scoped test of whether the disposable project's normal migration connection can establish safe defaults for its own future public objects.

The test ran on `MiniMart-Disposable-Validation` (PostgreSQL 17.12). The connection reported:
- `current_user = postgres`
- `session_user = postgres`
- `rolsuper = false`
- not a member of `supabase_admin`

Inside a single explicit transaction, the test changed only the `postgres` creator defaults needed for the probe, then created a temporary public table, sequence and function. The tested defaults revoked table and sequence privileges from `anon`, `authenticated` and `service_role`; function EXECUTE was revoked from `PUBLIC` globally and from those three roles in `public`.

All tested effective privileges returned false: table SELECT/TRUNCATE for anon and authenticated, table TRUNCATE for service_role, sequence USAGE for all three, and function EXECUTE for PUBLIC, anon, authenticated and service_role. The transaction was rolled back. A separate verification confirmed all three sentinels were absent and the original `postgres` default ACL entries were unchanged.

**Conclusion:** the normal `postgres` connection can execute the tested `ALTER DEFAULT PRIVILEGES` statements, and the resulting defaults govern newly created public objects. This was a transactional proof only; no persistent ACL changes were made.

**Important scope warning:** revoking function EXECUTE from `PUBLIC` in `postgres` global defaults affects future `postgres`-created functions in every schema, not just `public`. A persistent design must inventory those schemas and explicitly restore only required execution grants for trusted callers. A schema-specific REVOKE cannot cancel the built-in global PUBLIC function EXECUTE default. Do not apply the global change blindly.

The test did not change or attempt to change `supabase_admin` defaults. That path remains unproven and requires a separately authorized administrator procedure or a different documented migration/object-creation strategy.

## 10. Release status

This record is a review gate, not a migration. No executable migration is authorized by it. The clean-install SQL sequence remains blocked until the role/owner behavior, private-helper execution model, frontend grants, and disposable-project tests are proven.

No merge to main, production SQL, deployment, or customer installation is authorized by this document.


## 11. Dedicated function-owner disposable transaction test — 2026-12-30

The user approved a transaction-only feasibility test on `MiniMart-Disposable-Validation` (PostgreSQL 17.12), explicitly excluding production, `supabase_admin`, application migrations, and persistent ACL changes.

The disposable test passed these checks:

- Created `mini_mart_function_owner` with NOLOGIN, NOINHERIT, NOSUPERUSER, NOCREATEDB, NOCREATEROLE, NOREPLICATION, and NOBYPASSRLS.
- Granted membership to `postgres` with ADMIN FALSE, INHERIT FALSE, SET TRUE; the catalog recorded those exact options and SET ROLE succeeded.
- Transferred a harmless function's ownership to the dedicated role and created another function while SET ROLE was active; both had the expected owner.
- Revoked the dedicated creator's global default function EXECUTE from PUBLIC within the transaction. The new function had no PUBLIC default EXECUTE; anon and service_role had no effective EXECUTE.
- Explicitly granted EXECUTE to authenticated while acting as the function owner. An authenticated-role invocation succeeded.
- The role was not the probe table owner and did not have BYPASSRLS. Both a direct query as the role and a SECURITY DEFINER function owned by the role saw only the single row permitted by the test RLS policy.

The transaction rolled back. Follow-up verification found no dedicated role, probe schema, probe table, probe functions, or default-ACL rows for the test role. No persistent changes remained.

**Decision update:** the dedicated restricted function-owner model is now feasible on the tested disposable PostgreSQL 17.12 project and remains the preferred design candidate. It is not yet approved for production implementation. The full Mini-Mart policy graph, helper recursion, auth.uid() propagation, complete RPC dependency grants, CLI migration flow, and customer-project variation remain untested. Do not broaden the role's grants beyond the eventual reviewed dependency manifest.

A first test attempt failed at the explicit function-call permission check because the grant was not issued while acting as the function owner; that transaction rolled back cleanly. The corrected transaction issued the grant under SET ROLE and passed.

No supabase_admin changes, application migrations, persistent ACL changes, production changes, merge, deployment, release, or customer installation occurred.


## 12. Temporary schema CREATE revoke test — 2026-12-30

A user-approved disposable transaction test passed on MiniMart-Disposable-Validation (PostgreSQL 17.12). The test temporarily granted USAGE and CREATE on an isolated schema to mini_mart_function_owner, created a SECURITY DEFINER function as that role, explicitly granted authenticated EXECUTE, then revoked CREATE while retaining USAGE.

After revocation:
- Effective schema CREATE was false; schema USAGE remained true.
- A new function creation attempt by the dedicated role was denied for insufficient privilege.
- The existing SECURITY DEFINER function remained callable by authenticated and returned the expected result (42).

The transaction rolled back. Read-only verification confirmed the test role, schema, function, and role-specific default ACL entries were absent. This validates the temporary-CREATE/no-CREATE-steady-state pattern only for the isolated test case, not the complete application migration or production/customer environments. No persistent ACL changes or application migrations occurred.
