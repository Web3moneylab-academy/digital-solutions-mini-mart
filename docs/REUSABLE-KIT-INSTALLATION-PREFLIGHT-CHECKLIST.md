# Reusable Kit Installation Preflight Checklist

**Status:** Read-only verification checklist — draft.  
**Companion diagnostic:** `docs/sql/REUSABLE-KIT-INSTALLATION-PREFLIGHT-READ-ONLY.sql`  
**Use:** Disposable customer-like Supabase project first. Not a production change procedure.

## 1. Before running the diagnostic

- [ ] Confirm the project belongs to the intended customer/test environment.
- [ ] Confirm the project is not the DIGITAL SOLUTIONS Mini-Mart production project.
- [ ] Confirm no customer business data exists in the target project.
- [ ] Confirm a project-level recovery point exists if the target is not truly empty.
- [ ] Confirm the operator is using the supported Supabase CLI/database migration connection.
- [ ] Do not paste database passwords, service-role keys, JWTs, backup secrets, or connection strings into chat, GitHub issues, logs, or this report.
- [ ] Review the SQL against the target PostgreSQL version, especially catalog columns in `pg_auth_members`.

## 2. Migration identity

Record the diagnostic results:

| Item | Observed value | Pass condition |
|---|---|---|
| `session_user` |  | Expected supported migration connection identity |
| `current_user` |  | Expected effective migration role |
| PostgreSQL version |  | Supported and recorded |
| Effective search_path |  | No untrusted writable schema ahead of trusted schemas |
| Role memberships |  | No unexpected privileged membership |
| SUPERUSER / CREATEROLE / BYPASSRLS |  | No unexplained elevated capability |

**Stop conditions**
- The migration identity is not the expected supported connection.
- The migration process depends on membership in `supabase_admin`.
- An unexpected role has SUPERUSER, CREATEROLE, or BYPASSRLS.
- The migration identity cannot create required objects using the supported workflow.

Do not “fix” a failed preflight by granting additional managed-role membership. Escalate the ownership model for review.

## 3. Schema and object ownership

- [ ] Record owners of `public`, `private`, `auth`, and any required extension schemas.
- [ ] Record owners of all existing Kit application tables and sequences.
- [ ] Confirm no unexpected pre-existing application tables, functions, policies, or triggers exist.
- [ ] Confirm browser roles do not own application objects.
- [ ] Confirm private implementation functions have a deliberate owner.
- [ ] Confirm private schema is not exposed through the project's PostgREST exposed-schema configuration.
- [ ] Review API configuration in Supabase project settings; SQL catalog inspection alone does not prove exposure status.

## 4. Default ACL and effective privilege checks

Inspect both global and schema-specific default ACL entries for the actual object-creating role.

- [ ] Record default privileges for tables/views.
- [ ] Record default privileges for sequences.
- [ ] Record default privileges for functions.
- [ ] Distinguish global defaults from per-schema defaults.
- [ ] Remember: per-schema default ACL entries are additive; they do not cancel global grants.
- [ ] Inspect effective privileges for PUBLIC, anon, authenticated, service_role and the proposed trusted function-owner role.
- [ ] Confirm anon/authenticated cannot TRUNCATE, REFERENCES, or create triggers on application tables.
- [ ] Confirm sequence privileges are no broader than required.
- [ ] Confirm PUBLIC and anon do not have unintended function EXECUTE.

### Sentinel-object proof required

In a disposable project only, create test objects under the exact migration identity, then inspect effective privileges:

- [ ] Sentinel table.
- [ ] Sentinel sequence.
- [ ] Sentinel function.
- [ ] Repeat after applying the proposed default-ACL configuration.
- [ ] Confirm effective privileges match the intended baseline for each object type.
- [ ] Drop only the disposable sentinel objects after recording results.

Do not infer safe future-object defaults from existing table ACLs.

## 5. RLS and policy baseline

- [ ] Confirm every expected application table exists.
- [ ] Confirm RLS is enabled on every tenant-owned application table.
- [ ] Record whether FORCE ROW LEVEL SECURITY is enabled and why.
- [ ] Inspect every existing policy, including permissive/restrictive mode, roles, command, USING and WITH CHECK.
- [ ] Stop if unknown permissive policies exist; do not silently layer new policies over them.
- [ ] Confirm policy helper functions use the current authenticated identity and do not accept a caller-supplied user ID.
- [ ] Confirm the private membership helper returns only the minimum predicate needed by policy evaluation.
- [ ] Test tenant isolation with two independent authenticated users in separate businesses.

RLS enabled is not proof that the application is secure. Owners and BYPASSRLS roles may bypass policies; effective grants and actual authenticated requests must also be tested.

## 6. Function and trigger ownership

For each public wrapper, private implementation, Auth trigger function and timestamp trigger function:

- [ ] Record exact identity arguments/signature.
- [ ] Record owner.
- [ ] Record SECURITY DEFINER versus SECURITY INVOKER.
- [ ] Record function-level settings, including search_path.
- [ ] Confirm all referenced objects are schema-qualified where required.
- [ ] Confirm PUBLIC and anon cannot execute trusted functions.
- [ ] Confirm authenticated can execute only approved public wrappers and the one policy helper if required.
- [ ] Confirm private implementations are not exposed as browser RPCs.
- [ ] Confirm trigger-only functions have no direct browser execution path.
- [ ] Confirm Auth metadata is used only for display information, never authorization.

## 7. Dedicated RPC-owner feasibility proof

Complete this section in a disposable Supabase project running the same supported migration workflow and PostgreSQL major version as the intended customer environment. Documentation that `postgres` can create roles is not a substitute for these tests.

- [ ] Record PostgreSQL major/minor version and exact `session_user` / `current_user` during a CLI migration.
- [ ] Confirm the effective migration role can create a dedicated `NOLOGIN` role with `NOSUPERUSER`, `NOCREATEROLE`, `NOCREATEDB`, `NOREPLICATION`, and `NOBYPASSRLS`.
- [ ] Confirm the migration role can grant only the required role membership with the correct PostgreSQL-version-specific `SET`/`ADMIN` options.
- [ ] Confirm the migration role can `SET ROLE` to the new function owner, or otherwise meets the server's ownership-transfer requirements.
- [ ] Create a disposable test function, transfer its owner to the new role, and verify `pg_proc.proowner` and effective EXECUTE ACLs.
- [ ] Verify the new role has no login, superuser, CREATEROLE, CREATEDB, replication, or BYPASSRLS capability and no membership in Supabase-managed roles.
- [ ] Verify the new function owner is not an owner of tenant application tables and does not bypass RLS.
- [ ] Exercise the test function against RLS-protected tenant rows; verify only explicitly permitted operations succeed.
- [ ] Test membership-helper access without recursive policy evaluation or cross-tenant visibility.
- [ ] Re-run the next migration and a fresh install to confirm repeatability and stable ownership.
- [ ] Record exact commands, role membership options, object owners, and effective grants in the redacted evidence report.

**Fail closed:** If any required role creation, membership, `SET ROLE`, ownership-transfer, or RLS test fails, stop. Do not grant `supabase_admin` membership, `BYPASSRLS`, or table ownership as a workaround. The alternative must be separately designed and reviewed.

## 8. Installation go/no-go record

| Gate | Result | Evidence / notes |
|---|---|---|
| Correct target project | Pending |  |
| Supported migration identity confirmed | Pending |  |
| Role memberships reviewed | Pending |  |
| Function-owner role creation + membership + ownership transfer proven | Pending |  |
| Global + schema defaults reviewed | Pending |  |
| Sentinel-object tests passed | Pending |  |
| No dangerous browser table privileges | Pending |  |
| Function EXECUTE ACLs verified | Pending |  |
| RLS/policies reviewed | Pending |  |
| Private schema/API exposure checked | Pending |  |
| Fresh-install migration test passed | Pending |  |

**Decision:** Do not author or execute customer migrations until all critical gates pass in a disposable project.

## 9. Evidence report template

Keep only non-secret metadata:

- Project label (not database password or connection string):
- PostgreSQL version:
- Date/time and operator:
- Migration identity:
- Object owner model:
- Default ACL summary:
- Effective browser privilege summary:
- RLS/policy summary:
- Function owner/security summary:
- PostgREST exposed schemas:
- Sentinel-object test results:
- Open blockers:
- Reviewer and approval:

## 10. Safety boundary

This checklist and its companion SQL are diagnostic artifacts only. They do not create roles, change default privileges, grant/revoke access, enable RLS, create tables, install triggers, or deploy the Mini-Mart. No production changes are authorized by completing this checklist.
