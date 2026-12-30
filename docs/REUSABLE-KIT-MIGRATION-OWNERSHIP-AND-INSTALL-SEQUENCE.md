# Reusable Kit Migration Ownership and Repeatable Installation Design

**Status:** Architecture decision draft — documentation only; not executable SQL. Dedicated RPC-owner review added 2026-12-30; customer-project proof remains outstanding.  
**Branch:** `product-kit-foundation`  
**Date:** 2026-12-30  
**Scope:** Migration identity, object ownership, default ACL handling, migration order, and fresh-install repeatability.  
**Safety:** No SQL was executed and no Supabase project was modified.

## 1. Decision summary

The current branch does not yet contain a `supabase/migrations/` directory or versioned executable migrations. The SQL under `docs/sql/` is proposal/review material and must not be treated as an installer.

For the first customer-hosted Kit release, use a **customer-owned Supabase project plus a versioned Supabase CLI migration bundle**. Run migrations using the supported project database migration identity (normally the project database owner connection used by Supabase CLI), not by granting the installer membership in `supabase_admin`.

The actual migration identity must be recorded and verified at installation time. The known DIGITAL SOLUTIONS production observation is that the inspected SQL session was `postgres`, with `session_user = postgres`; it was not a superuser and was not a member of `supabase_admin`. This is useful evidence, but it is not proof that every customer project, CLI connection, dashboard SQL editor, or managed Supabase environment uses identical role attributes/default ACLs.

**Never assume that a function owner, table owner, migration role, and Supabase service role are interchangeable.**

## 2. Ownership model to implement

### 2.1 Migration executor

- The customer runs the packaged migrations against their own Supabase project using the documented Supabase CLI workflow.
- The migration connection identity is the only role expected to create application schema objects during installation.
- The install preflight records `session_user`, `current_user`, role attributes, memberships, schema owners, and effective/default privileges.
- Stop installation if the migration identity is unexpected, cannot create the required objects, or would require granting it membership in `supabase_admin`.
- Do not use the browser's anon/publishable key, a service-role key, or a customer's application login as the migration credential.
- Never put database passwords or service-role keys in the frontend, repository, ZIP, logs, or support tickets.

### 2.2 Object ownership

- Tables, indexes, sequences, triggers, and ordinary functions are created by the migration executor and initially owned by that executor unless the migration explicitly assigns a different owner.
- Record the owner of every SECURITY DEFINER function explicitly in the ownership manifest.
- Do not change ownership to `supabase_admin` merely to bypass permission errors.
- Do not make the browser-facing `authenticated` or `anon` roles owners of application objects.
- Keep the `private` schema outside the PostgREST exposed-schema list.

### 2.3 SECURITY DEFINER function owner

Preferred design, subject to disposable-project proof:

1. Create a dedicated NOLOGIN role for trusted Kit function execution (proposed name: `mini_mart_rpc_owner`) only if the supported migration identity is permitted to create and manage that role safely.
2. Give it no SUPERUSER, CREATEROLE, CREATEDB, REPLICATION, BYPASSRLS, or login capability.
3. Grant only the schema/table/sequence privileges required by the reviewed internal functions.
4. Do not make it owner of tenant application tables. It must not inherit `BYPASSRLS`; RLS must remain an active boundary during its execution.
5. Add narrowly scoped RLS policies for this role only where trusted function operations need table access. Avoid policy-helper recursion and test the exact helper/table policy interaction. The functions must still derive the end-user identity from `auth.uid()` and enforce tenant membership/role checks themselves.
6. Make only approved internal SECURITY DEFINER functions owned by this role. Keep public RPC wrappers SECURITY INVOKER.
7. Revoke direct EXECUTE on private implementations from PUBLIC, anon, and authenticated. Grant only the exact wrapper/helper execution paths required.
8. Set a fixed safe `search_path` (or use fully qualified names) for every SECURITY DEFINER function and schema-qualify all sensitive objects.

**Supabase-specific feasibility finding (documentation review, not project proof):** Supabase documents that the standard `postgres` database role has administrator privileges including creating roles, while not being a superuser. Supabase also documents that the Supabase CLI's temporary `cli_login_postgres` role switches to `postgres` for migrations, so migration-created objects belong to `postgres`. Supabase-managed service roles such as `supabase_admin` are reserved; do not grant membership in them. This makes a dedicated NOLOGIN role plausible under the documented standard workflow, but it does not by itself prove that a given project's migration session can grant membership with the required `SET`/`ADMIN` options or transfer ownership of functions. PostgreSQL 16+ changed role-membership semantics; installer logic must inspect the actual server version and membership options rather than assume pre-16 behavior.

**Ownership-transfer requirement:** The migration executor must be able to create the role and be authorized to `SET ROLE` to it (or otherwise satisfy PostgreSQL's ownership-transfer rules) before changing function ownership. Test the exact `CREATE ROLE`, membership grant, `SET ROLE`, `ALTER FUNCTION ... OWNER TO`, and subsequent migration rerun sequence in a disposable Supabase project. Do not infer success merely because `CREATE ROLE` succeeds.

**RLS requirement:** A non-login function owner without `BYPASSRLS` does not automatically bypass row policies. Keep it separate from tenant table ownership, and design/test the policies needed for its function queries. If the helper needs to read membership rows, explicitly test whether its policy can evaluate without recursion or accidental tenant broadening. Do not solve a policy problem by making the role a table owner or granting `BYPASSRLS` without a separate security decision.

If the supported Supabase migration identity cannot safely create/manage this role and transfer ownership, **do not improvise with supabase_admin membership or broad BYPASSRLS**. Pause and evaluate a supported alternative in a disposable project before authoring executable migrations. The fallback ownership model must be documented and security-reviewed, not silently substituted.

### 2.4 Auth trigger function

The Auth profile trigger is a separate trust boundary. Its owner/security mode must be proven independently. It must only create a profile keyed by `NEW.id`; user metadata is display-only and must never grant roles, business membership, or tenant access. It is trigger-only and must not be exposed as a callable browser RPC.

### 2.5 Default privileges

The production audit showed why default ACLs must be tied to the actual object creator:

- Objects created by `supabase_admin` had broad default grants in `public` (including table, sequence, and function grants).
- Objects created by `postgres` had a different default-ACL profile; in the inspected environment, new tables received dangerous TRUNCATE/REFERENCES/TRIGGER defaults for browser roles, while sequences and functions were narrower.
- PostgreSQL global and schema-specific default privileges compose additively. A per-schema REVOKE does not cancel a global grant.

Therefore:

- Do not write generic `ALTER DEFAULT PRIVILEGES` statements until the creator and both global and schema defaults are inspected in a fresh customer-like project.
- The install must revoke dangerous effective privileges on every application table after creation, including TRUNCATE, REFERENCES, and TRIGGER for anon/authenticated.
- Revoke PUBLIC/anon EXECUTE on every browser-facing or internal function by exact signature, then grant only the intended authenticated wrapper/helper calls.
- Verify effective privileges using `has_table_privilege`, `has_sequence_privilege`, and `has_function_privilege`, not only ACL text or information_schema.
- Create sentinel table, sequence, and function objects before and after the proposed default-ACL setup to prove the result for future migrations.
- If a customer-managed role has unsafe global defaults that the installer cannot change, use explicit per-object grants/revokes in every migration and retain the sentinel regression test. Do not claim future objects are automatically safe.

## 3. Migration bundle layout

The final repository should use an ordered, immutable migration directory. Proposed sequence:

| Order | Proposed migration | Responsibility |
|---|---|---|
| 0001 | `0001_private_schema_and_core_tables.sql` | Create required schemas, core tables, constraints, indexes; enforce selling_price > 0; no browser grants yet. |
| 0002 | `0002_timestamp_and_auth_triggers.sql` | Create `set_updated_at`, attach only approved timestamp triggers; create Auth profile trigger function and attach to `auth.users`. |
| 0003 | `0003_role_and_object_privilege_baseline.sql` | Establish/verify trusted function owner role if supported; revoke unsafe table/sequence/function privileges; apply exact object ACLs. |
| 0004 | `0004_rls_and_membership_helper.sql` | Create membership helper, enable RLS, install reviewed tenant policies; keep private schema non-exposed. |
| 0005 | `0005_onboarding_rpc.sql` | Create onboarding request ledger and atomic `create_business_with_owner` wrapper/internal implementation; exact ACLs. |
| 0006 | `0006_business_rpcs.sql` | Create checkout, save_product, archive_product, and void_sale internal functions/wrappers; exact ACLs and validations. |
| 0007 | `0007_grants_and_api_contract_checks.sql` | Apply final narrow browser grants and explicit function grants; assert expected grants and schema exposure. |
| 0008 | `0008_installation_postconditions.sql` | Non-destructive assertions and installation version marker; fail if required security conditions are not met. |

The order is provisional. For example, the trusted function-owner role may need to exist before RPC creation, and policies may need to exist before trusted functions are exercised. Any reordering must be explained in the manifest and validated from an empty database.

Do not include backup/restore, Cloud subscription billing, super-admin platform tables, or customer deletion in Kit v1.

## 4. Repeatable installation contract

### Phase A — Preflight (read-only)

1. Confirm the target is a new customer-owned Supabase project, not the DIGITAL SOLUTIONS production project.
2. Confirm project status is healthy and the customer has a recoverable project-level backup/snapshot before any non-empty upgrade.
3. Record migration connection identity: `session_user`, `current_user`, role attributes, role memberships.
4. Record owners and exposed status of `public`, `private`, and required schemas.
5. Record global and per-schema default ACLs for the actual creator.
6. Record effective table, sequence, schema, and function privileges for PUBLIC, anon, authenticated, service_role, and the proposed trusted function role.
7. Stop if this is not a clean install or if unexpected objects/policies/grants already exist. Do not silently overwrite an existing customer database.

### Phase B — Apply migrations

1. Apply only versioned migrations, in order, through Supabase CLI migration history.
2. Each migration must be transactional where PostgreSQL supports it and must fail closed on unmet preconditions.
3. Never use `IF NOT EXISTS` to conceal a conflicting object definition. If an object already exists, compare its definition/owner/ACL and stop on drift.
4. Keep schema creation, triggers, role setup, RLS, RPCs, and grants in logically separated migrations with documented dependencies.
5. Do not embed project IDs, user IDs, business IDs, secrets, or environment-specific values in SQL migrations.
6. Do not include production backup/restore functions or any hard-coded production tenant identifiers.

### Phase C — Post-install verification

1. Confirm migration history is complete and matches the repository manifest.
2. Confirm all 10 application tables have RLS enabled and no unexpected permissive policies.
3. Confirm anon/authenticated cannot TRUNCATE, REFERENCES, or create triggers on application tables.
4. Confirm direct table writes are denied except the explicitly approved expense insert and business profile update paths.
5. Confirm product writes are RPC-only; `selling_price > 0`; archive RPC is owner/manager-only and idempotent.
6. Confirm PUBLIC/anon cannot execute any public/private trusted function; authenticated can execute only approved public wrappers and the specifically required policy helper.
7. Confirm private schema is not exposed through PostgREST.
8. Run Auth signup tests, timestamp tests, tenant-isolation tests, role tests, checkout concurrency/oversell tests, archive/void idempotency tests, and multi-shop onboarding replay tests.
9. Verify the app's customer-specific Supabase URL and publishable key are configured without any service-role credential.
10. Produce a redacted installation report listing migration versions, object owners, effective grants, RLS status, test outcomes, and unresolved warnings.

### Phase D — Safe rerun and upgrade behavior

- Supabase migration history is the source of truth for applied migrations; do not rerun the whole install script manually.
- A previously applied migration is immutable. Fixes are delivered as a new forward migration.
- A failed migration must leave no partial state where transactional DDL permits; document any non-transactional operation and its recovery.
- Before an upgrade, compare the customer's applied migration version with the release's expected base version.
- If schema drift is detected, stop and produce a repair plan; never auto-drop/recreate customer tables.
- A fresh install and an upgrade from every supported prior release must both be tested before release.
- No automatic rollback should drop customer data. Rollback guidance should prefer a forward fix or customer restore from a verified backup.

## 5. Mandatory ownership/default-ACL preflight query set

The final installer should include a documented read-only diagnostic (not a blind mutation) that reports:

- `current_user` and `session_user`.
- `pg_roles`: superuser, create-role, create-db, inherit, login, replication, bypass-RLS.
- `pg_auth_members`: direct and inherited memberships relevant to the migration role.
- `pg_namespace` and `pg_class`: schema/table owners, RLS enabled/forced flags.
- `pg_proc`: function owner, SECURITY DEFINER flag, `proconfig`, language and identity arguments.
- `pg_default_acl`: global and per-schema defaults for the actual creator.
- `aclexplode(coalesce(...))` plus effective privilege functions for tables, sequences, schemas, and functions.

This diagnostic must not print secrets or customer records. The exact query should be reviewed against the Supabase Postgres version before it is packaged.

## 6. Release blockers

The following remain blockers before executable migrations or customer distribution:

1. Prove the actual Supabase CLI migration identity and object ownership in a disposable customer-like project.
2. Prove the dedicated NOLOGIN function-owner role can be created, granted with the required membership options, assumed for ownership transfer, and used without RLS bypass under the target PostgreSQL version.
3. Complete global + schema default-ACL and sentinel-object tests.
4. Integrate core schema, triggers, RLS, onboarding, business RPCs, and exact ACLs into ordered versioned migrations.
5. Prove no effective browser TRUNCATE/REFERENCES/TRIGGER privileges.
6. Prove no unintended PUBLIC/anon function execution.
7. Test fresh install, repeat install, failed install recovery, and forward upgrade from a prior supported version.
8. Complete all tenant isolation and business RPC acceptance tests.

## 7. Explicit safety status

- Documentation only; no executable migration files were created.
- No SQL was executed.
- No Supabase project was queried or modified during this task.
- No production tables, grants, policies, functions, triggers, users, backups, cron jobs, or Edge Functions were changed.
- No merge to `main`, deployment, or customer publication occurred.


## 8. Dedicated function-owner disposable proof — 2026-12-30

A separately approved, transaction-only test on `MiniMart-Disposable-Validation` (PostgreSQL 17.12) confirmed the minimal dedicated function-owner mechanics:

- The normal `postgres` connection could create a restricted NOLOGIN / NOINHERIT / NOBYPASSRLS role without superuser or CREATEROLE capability being granted to that new role.
- Membership could be granted to `postgres` with ADMIN FALSE, INHERIT FALSE, SET TRUE; `SET ROLE` succeeded.
- The migration role could transfer a harmless function to the dedicated role, and functions created while acting as the dedicated role were owned by it.
- The dedicated role was not the tenant probe table owner and did not have BYPASSRLS. Its direct query and its SECURITY DEFINER function both remained subject to RLS and saw only the permitted tenant row.
- Its own global default ACL could revoke PUBLIC EXECUTE for its functions. An explicit grant to authenticated, made while acting as the function owner, enabled the test wrapper; anon and service_role remained denied.

All test DDL and ACL changes were inside a transaction and rolled back. Read-only verification confirmed the role, probe schema, table, functions, and dedicated-role default ACL entries were absent afterward.

This upgrades the dedicated role from merely plausible to technically feasible for the tested PostgreSQL 17.12 path. It does not validate the complete Mini-Mart policy graph, helper recursion, auth.uid() propagation, Auth triggers, the Supabase CLI migration lifecycle end-to-end, or customer projects with differing configuration. The proposed owner role remains a candidate design, not an executable migration decision. Its privileges must be narrowly derived from the reviewed function dependency graph. No supabase_admin path was tested.

No persistent changes, application migrations, production changes, merge, deployment, release, or customer installation occurred.


## 9. Temporary schema CREATE lifecycle verified — 2026-12-30

A separately approved transaction-only disposable test validated the ownership phase boundary. The dedicated function-owner role received temporary USAGE and CREATE on an isolated schema, created a SECURITY DEFINER function, and received an explicit authenticated EXECUTE grant. CREATE was then revoked while USAGE remained.

The role could no longer create a new function in that schema, while the already-owned function continued to execute for authenticated and returned the expected result. The transaction rolled back, and read-only verification confirmed all probe objects, role, and role-specific default ACL entries were absent.

The install sequence may therefore use temporary schema CREATE only around reviewed function creation/ownership transfer, followed by immediate revoke and catalog assertions. This remains a narrow PostgreSQL 17.12 proof, not authorization to execute an application migration or production change.
