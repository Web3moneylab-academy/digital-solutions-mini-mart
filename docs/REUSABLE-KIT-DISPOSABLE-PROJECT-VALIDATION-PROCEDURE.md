# Reusable Kit Disposable-Project Validation Procedure

**Status:** Test procedure only — no migration is approved or supplied here.  
**Branch:** `product-kit-foundation`  
**Date:** 2026-12-30  
**Purpose:** Prove the migration identity, dedicated RPC-owner feasibility, effective ACLs, RLS behavior, and migration repeatability before writing executable customer migrations.  
**Safety:** This procedure has not been run. It does not authorize creating a paid project, using production, or changing any existing Supabase project.

## 1. Decision and test-environment options

The immediate objective is to validate the proposed `mini_mart_rpc_owner` model and safe object defaults without spending money or touching production.

Use this order:

1. **Preferred when available:** a genuinely disposable local Supabase CLI stack, pinned to the same Supabase CLI version and PostgreSQL major version intended for customer installs. It can validate PostgreSQL syntax, role attributes, role-membership semantics, function ownership, basic RLS, and migration reruns.
2. **Required before release:** a disposable hosted Supabase project using the supported customer CLI migration workflow. It proves the hosted managed-role and migration-identity behavior that local Supabase cannot guarantee.
3. **Not acceptable:** DIGITAL SOLUTIONS production, a live customer project, a project containing real business data, or a paid project/branch created without a separate explicit decision.

**Important limitation:** A local Supabase stack is useful but is not a substitute for hosted proof. It may not reproduce hosted `cli_login_postgres`, managed roles, platform-owned Auth objects, default ACLs, or the hosted PostgREST configuration. If no local stack is already available, prepare the test artifacts and wait; do not create a hosted project or incur a charge merely to complete this document.

Record the exact Supabase CLI version, Docker version, PostgreSQL server version, migration command, `session_user`, and `current_user`. Use the same CLI migration path that a customer will use. Do not use Dashboard SQL Editor as a substitute if the intended install path is Supabase CLI.

## 2. Preconditions and stop conditions

Before testing:

- [ ] Confirm the target is disposable and contains no customer/business data.
- [ ] Confirm it is not the production project `aduhbunvufcrzoqcltgg`.
- [ ] Confirm no paid project/branch is being created.
- [ ] Pin and record Supabase CLI and PostgreSQL versions.
- [ ] Use a separate local test database or disposable hosted project.
- [ ] Keep database passwords, access tokens, service-role keys, JWTs, and connection strings out of the repository and evidence report.
- [ ] Take a disposable snapshot or ensure the environment can be reset from scratch.
- [ ] Review the preflight SQL against the actual PostgreSQL version before running it; catalog columns differ by version.

Stop immediately if the connection is production, the environment contains real data, the identity is unexpected, or any step appears to require membership in `supabase_admin`, `BYPASSRLS`, superuser, or ownership of tenant tables as a workaround.

## 3. Phase A — establish the migration identity

Run the read-only preflight diagnostic from `docs/sql/REUSABLE-KIT-INSTALLATION-PREFLIGHT-READ-ONLY.sql`, after adapting version-specific catalog fields if required.

Record these values from the exact CLI migration connection:

- `version()` and `server_version_num`
- `session_user` and `current_user`
- `rolsuper`, `rolcreaterole`, `rolcreatedb`, `rolreplication`, `rolbypassrls`, `rolcanlogin`
- Memberships of the effective migration role, including PostgreSQL 16+ `admin_option`, `inherit_option`, and `set_option` where available
- Owners of `public`, `private`, and the application objects created by the test

**Expected result:** the documented supported migration connection is identified exactly; the operator can explain why it has the capabilities required by the install. Do not assume the role is `postgres` solely from a local shell prompt or from another project’s result.

**Fail:** identity cannot be determined, differs from the documented install path, or has unexplained elevated membership. Resolve the install connection before proceeding.

## 4. Phase B — prove role creation, membership, and ownership transfer

Use a unique disposable test role name if the environment may be reused. The examples below use `mini_mart_rpc_owner_test`; never run them in production.

### B1. Create the candidate role

As the exact migration identity, attempt to create a dedicated non-login role with no elevated capabilities:

```sql
CREATE ROLE mini_mart_rpc_owner_test
  NOLOGIN
  NOSUPERUSER
  NOCREATEDB
  NOCREATEROLE
  NOREPLICATION
  NOBYPASSRLS;
```

**Expected result:** creation succeeds without changing the migration role or granting membership in any Supabase-managed role.

Verify with `pg_roles`: `rolcanlogin=false`, `rolsuper=false`, `rolcreatedb=false`, `rolcreaterole=false`, `rolreplication=false`, and `rolbypassrls=false`.

If role creation fails, stop. Do not elevate the migration role as a workaround.

### B2. Test role membership using the server-version-specific syntax

First identify the PostgreSQL major version.

- **PostgreSQL 16 and later:** membership has separate `SET`, `INHERIT`, and `ADMIN` options. Test the narrow membership required for the migration identity to assume the function-owner role. The intended target is `SET TRUE`, `INHERIT FALSE`, `ADMIN FALSE`, if the server and migration identity permit it.
- **PostgreSQL 15 and earlier:** the newer per-membership options are unavailable. Test the version’s supported membership and role-level inheritance behavior. Do not paste PostgreSQL 16 syntax into an older server.

For PostgreSQL 16+, the candidate statement to test is:

```sql
GRANT mini_mart_rpc_owner_test TO CURRENT_USER
  WITH SET TRUE, INHERIT FALSE, ADMIN FALSE;
```

If the server rejects `CURRENT_USER` as a grantee in this context, or if the migration role lacks authority to grant the membership, record the exact error and stop. Do not substitute a grant to `supabase_admin` or another managed role. Use the actual role name only after it has been read from the identity check.

**Expected result:** only the documented migration role receives the minimum membership needed to assume the dedicated role; it cannot administer that role or inherit its privileges by default. On older PostgreSQL versions, record the actual membership semantics and review whether they still meet least privilege.

### B3. Prove SET ROLE and function ownership transfer

Create a harmless test schema and function owned initially by the migration identity. Grant the candidate role only the schema CREATE privilege needed for the ownership test. Then:

1. Confirm the migration identity can `SET ROLE mini_mart_rpc_owner_test`.
2. Confirm `current_user` changes to the candidate role and `session_user` remains the original connection identity.
3. Reset role.
4. Attempt to transfer ownership of the test function to the candidate role using the documented migration identity.
5. Verify `pg_proc.proowner` resolves to the candidate role.
6. Verify the candidate role is not owner of any tenant application table.

**Expected result:** the intended migration connection can create and transfer ownership of the test function without superuser status or managed-role membership. The function owner is the dedicated non-login role, not a browser role and not a tenant-table owner.

**Fail:** role creation works but membership, `SET ROLE`, or ownership transfer fails. This is a blocker; it is not evidence that the dedicated-owner design is partially acceptable.

## 5. Phase C — prove RLS behavior and helper access

Use only synthetic rows and a disposable schema/table. Create two synthetic tenants and test principals. The test must establish all of the following:

1. The candidate function-owner role is not the table owner and has no `BYPASSRLS`.
2. RLS is enabled on the test tenant table.
3. A SECURITY DEFINER test function owned by the candidate role executes with the expected effective identity.
4. The function cannot see or change rows outside the policy predicate.
5. A membership-helper equivalent can read only the minimum membership facts it needs.
6. The policy/helper combination does not recursively invoke itself or broaden visibility.
7. Authenticated callers cannot directly execute the private implementation function.
8. Authenticated callers can execute only the intended public wrapper, which derives the user from `auth.uid()` and validates tenant membership/role internally.

**Expected result:** a tenant-A caller cannot read or mutate tenant-B rows; the function-owner role does not bypass RLS; the private implementation is not directly callable by browser roles; the wrapper succeeds only for an authorized caller.

**Required evidence:** capture the table owner, function owner, RLS flag, policy definitions, function security mode, function search path, effective EXECUTE privileges, and results for both tenants.

Do not treat a toy test that uses a caller-controlled custom GUC as proof of the final tenant policy. The final proof must use Supabase Auth JWT claims and the same `auth.uid()` identity path as the shipped application.

## 6. Phase D — prove default ACLs and effective privileges

Default ACLs must be tested for the exact role that creates future objects. Inspect both global and schema-specific defaults for that creator. Remember that global and per-schema default ACL entries compose additively; a schema-level revoke does not cancel a global grant.

Under the exact migration identity, create disposable sentinel objects:

- A table in the target application schema
- A sequence in the target application schema
- A function in the target application schema

Inspect effective privileges, not just ACL text:

- `has_table_privilege` for SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER
- `has_sequence_privilege` for USAGE, SELECT, UPDATE
- `has_function_privilege` for EXECUTE
- Schema USAGE/CREATE where relevant
- PUBLIC, anon, authenticated, service_role, and the candidate function-owner role

Repeat the sentinel test after applying the proposed ACL baseline in the disposable environment.

**Expected result:**

- anon has no effective access to application tables, sequences, or functions.
- authenticated has only the approved table/column privileges in `docs/REUSABLE-KIT-MIGRATION-ROLE-AND-ACL-DECISION.md`.
- anon/authenticated have no effective TRUNCATE, REFERENCES, or TRIGGER on application tables.
- PUBLIC and anon have no unintended function EXECUTE.
- No unnecessary browser sequence privileges exist.
- Newly created objects after the ACL baseline remain safe under the exact documented migration identity.

If a future object becomes publicly executable or gains dangerous table privileges, the default-ACL design has failed. Do not paper over the failure by checking only existing tables.

## 7. Phase E — migration lifecycle and repeatability

This phase starts only after the role/ownership and ACL tests pass.

1. Build a disposable branch of the migration bundle; do not create release migrations until the preceding phases pass.
2. Reset the disposable database to an empty state.
3. Apply the full migration bundle once through the intended CLI migration path.
4. Capture migration history, object owners, RLS policies, effective ACLs, function definitions, trigger inventory, and PostgREST exposed schemas.
5. Run the application acceptance suite with two tenants and owner/manager/cashier test identities.
6. Apply a second test migration that creates a representative new table, sequence, and function under the same migration identity.
7. Re-run the preflight and sentinel checks. Verify the second migration has not introduced broader privileges.
8. Run the CLI migration command again without changing migration files.
9. Confirm it reports no pending migrations and makes no schema/data changes.
10. Reset the disposable database and repeat the fresh install from zero.
11. Compare the resulting schema, ownership, RLS, and effective ACL state with the first clean install.

**Expected result:** first install succeeds; second no-op run is clean; a later migration remains safe; a fresh reset/install produces the same security posture. Any ownership or ACL drift blocks release.

Do not use `CREATE TABLE IF NOT EXISTS` or similar guards to hide conflicting definitions. A conflicting object must cause a clear stop and manual review.

## 8. Phase F — cleanup

After evidence has been reviewed:

- [ ] Export a redacted test report containing no secrets.
- [ ] Drop only the explicitly named disposable test schema, sentinel objects, and test role, after confirming no dependencies remain.
- [ ] If using a local stack, stop and remove only that disposable local stack and its volumes after preserving the test report.
- [ ] If using a hosted disposable project, deletion is a separate irreversible action and requires a separate explicit user decision. This procedure does not authorize project creation, pause, or deletion.
- [ ] Do not clean up or modify any production resources.

## 9. Required evidence report

| Evidence | Required result |
|---|---|
| Supabase CLI version | Exact version recorded |
| PostgreSQL version | Exact major/minor recorded |
| Migration connection | Exact session_user/current_user recorded |
| Role attributes | Candidate owner has no login/elevated attributes |
| Membership | Exact version-specific SET/INHERIT/ADMIN behavior recorded |
| SET ROLE | Success with expected identity transition |
| Ownership transfer | Test function owner verified as candidate role |
| Table ownership | Candidate role owns no tenant tables |
| RLS | Tenant A/B isolation passes; no bypass |
| Helper | No recursion, no cross-tenant visibility |
| Default ACLs | Global and schema defaults recorded for actual creator |
| Sentinel objects | Table/sequence/function effective grants pass before and after ACL baseline |
| Browser privileges | Exact approved matrix passes |
| Function grants | Private implementations not browser-callable |
| Fresh install | Pass |
| No-op rerun | Pass; no drift |
| Later migration | New objects retain safe privileges |
| Cleanup | Disposable-only cleanup documented |

**Go/no-go rule:** every row must pass and be reviewed before executable customer migrations are authored. A failed or untested item remains a release blocker.

## 10. Current outcome

At the time this procedure was committed:

- No disposable hosted Supabase project was created.
- No paid branch or project was created.
- No local Supabase test was run.
- No production SQL, migration, role, ACL, RLS, Auth, or application resource was changed.
- The dedicated RPC-owner model remains **plausible but unproven**.
- Executable customer migrations remain blocked pending successful disposable validation and explicit approval.

## 11. Related documents

- `docs/REUSABLE-KIT-MIGRATION-OWNERSHIP-AND-INSTALL-SEQUENCE.md`
- `docs/REUSABLE-KIT-INSTALLATION-PREFLIGHT-CHECKLIST.md`
- `docs/REUSABLE-KIT-MIGRATION-ROLE-AND-ACL-DECISION.md`
- `docs/sql/REUSABLE-KIT-INSTALLATION-PREFLIGHT-READ-ONLY.sql`
