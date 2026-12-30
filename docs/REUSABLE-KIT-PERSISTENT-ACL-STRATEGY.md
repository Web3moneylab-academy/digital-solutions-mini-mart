# Reusable Kit Persistent ACL Strategy

**Status:** Proposed architecture; documentation only; not executable SQL.  
**Branch:** `product-kit-foundation`  
**Date:** 2026-12-30  
**Scope:** Persistent default ACLs, object-creator separation, explicit object grants, verification, and rollback.  
**Safety:** No database was modified by this document. No production SQL, merge, deployment, release, or customer installation is authorized.

## 1. Decision summary

Do not apply the tested `postgres` function-default change as a blanket fix. The transactional disposable test proved that the normal `postgres` connection can change its own defaults, but revoking function EXECUTE from PUBLIC in the global defaults affects every future function created by `postgres` in every schema. It is not a public-schema-only control.

Adopt a creator-aware, two-layer design:

1. **Tables and sequences:** keep their creation under the documented migration executor only after its global and schema-specific defaults have been inventoried. Remove unsafe browser-role defaults for the application schema, then apply exact object-level grants/revokes and verify effective privileges after every migration.
2. **Functions:** prefer a dedicated, non-login, non-BYPASSRLS Kit function-owner/creator role if (and only if) the disposable proof in section 5 succeeds. Establish safe function defaults for that dedicated creator, not for the general `postgres` role. Create Kit functions under that role and explicitly grant EXECUTE only to the intended caller on each approved public RPC wrapper. Keep internal and trigger functions unavailable to browser roles.
3. **Fallback if dedicated function creator is not feasible:** create functions as the migration executor, but revoke EXECUTE from PUBLIC and browser roles on every function by exact signature in the same migration transaction, before the migration is considered complete. Add mandatory post-migration and sentinel regression checks. This fallback is less protective against a future developer forgetting the revoke and must remain a documented release risk.
4. **supabase_admin:** do not change its defaults, grant membership, or attempt role elevation. Prefer not to create Kit application objects as `supabase_admin`. If platform-managed objects are created by it, inventory and treat those objects separately; do not mutate platform-wide defaults.

The target is the resulting effective privileges, not a presumed role-name recipe.

## 2. Evidence and limits

The disposable PostgreSQL 17.12 test established:

- The ordinary migration connection was `postgres`, not superuser, and not a member of `supabase_admin`.
- In one explicit transaction, it could revoke its own public table and sequence defaults from `anon`, `authenticated`, and `service_role`.
- It could revoke function EXECUTE from PUBLIC in its global defaults and from the three roles in its public-schema defaults.
- Temporary table, sequence, and function sentinels then had none of the tested effective privileges.
- The transaction was rolled back; the original defaults were verified unchanged and all sentinels were absent.

This proves capability for the tested connection and version only. It does not prove that the same defaults exist in every customer project, that the `supabase_admin` path is changeable, or that a dedicated function-owner role can be created, assumed, and used for ownership transfer.

## 3. Creator and object classification

Before choosing any persistent statement, classify each Kit object by actual creator and owner:

| Object class | Preferred creator/owner | Required treatment |
|---|---|---|
| Application tables, indexes, constraints | Documented migration executor (normally `postgres`) | Safe table defaults plus explicit object ACLs; RLS enabled and verified |
| Application sequences | Same migration executor, only if actually required | No browser privileges unless a tested API operation requires them |
| Public RPC wrappers | Dedicated Kit function creator if proven; otherwise migration executor | No PUBLIC/anon EXECUTE; grant authenticated only on individually approved wrappers |
| Private implementation functions | Dedicated Kit function creator if proven | No browser EXECUTE; private schema not exposed |
| Auth trigger function | Explicitly documented owner chosen for Auth trigger compatibility | Trigger-only; no browser EXECUTE; separate signup/failure tests |
| Supabase/platform-managed objects | Actual platform owner | Inventory only; do not apply blanket application ACL mutations |

Do not assume that the owner, creator, migration executor, Auth trigger invoker, and service role are interchangeable.

## 4. Persistent default-ACL strategy

### 4.1 Migration executor: tables and sequences

For the actual migration executor:

1. Capture the complete global and per-schema default ACL state before changing anything.
2. Determine whether unsafe table and sequence grants originate globally, in the application schema, or both.
3. Remove unsafe defaults only for the intended application object-creation path. In the tested project, schema-specific revokes were sufficient for public table and sequence defaults; repeat that proof against the actual target before relying on it.
4. Do not globally revoke or alter defaults in Supabase-managed schemas as a shortcut.
5. Do not grant `service_role` table/sequence privileges by default merely because it is a server role. Add only the exact server-side access that the application contract needs.
6. After each migration, assert effective privileges on every application table and sequence. Check table-level and column-level grants separately.

Because schema-specific defaults are additive to global defaults, a schema-specific REVOKE cannot cancel an unsafe global grant. If inventory shows an unsafe global default, the design must explicitly account for it; do not assume a schema REVOKE overrides it.

### 4.2 Dedicated function creator — preferred, conditional

Proposed role: `mini_mart_function_owner` (name provisional).

Required properties:

- NOLOGIN; no SUPERUSER, CREATEROLE, CREATEDB, REPLICATION, or BYPASSRLS.
- Not an owner of tenant tables and not a member of privileged Supabase-managed roles.
- Receives only the schema and table privileges needed by reviewed functions.
- Does not automatically inherit broad privileges from `postgres` or `service_role`.
- Has a safe function default-ACL baseline for its own functions: remove default EXECUTE from PUBLIC globally for this creator; do not add browser-role EXECUTE as a blanket default.
- Each public wrapper receives an explicit EXECUTE grant to `authenticated` only if its API contract requires it.
- Private implementation and trigger functions receive no browser EXECUTE.
- All SECURITY DEFINER functions use a fixed safe search_path, fully qualified object references, reviewed ownership, and explicit identity/tenant/role checks.

This isolates the global PUBLIC-function-default consequence to the dedicated creator, rather than changing defaults for every `postgres`-created function in every schema. It is not approved for implementation until the exact role-creation, membership, SET ROLE, ownership-transfer, RLS, and rerun tests pass.

### 4.3 Fallback: functions created by migration executor

If the dedicated role cannot be proven:

- Do not change the migration executor's global function defaults automatically.
- In every migration, immediately revoke EXECUTE from PUBLIC, `anon`, and `authenticated` for each newly created function by exact identity signature.
- Then grant EXECUTE only on explicitly approved public wrappers to `authenticated`.
- Keep internal, trigger, and private functions denied to browser roles.
- Ensure the revoke/grant statements are in the same transaction as function creation wherever supported.
- Add a migration linter/checklist and database postcondition query that fails if any newly created Kit function has unintended effective EXECUTE.
- Create representative public and private function sentinels in regression testing and prove the default behavior is corrected by the migration's exact ACL step.

This fallback does not make the creator's defaults intrinsically safe. It is acceptable only if the migration pipeline reliably applies and verifies the per-function ACL step and future-object sentinel test. A missed revoke is a release-blocking defect.

### 4.4 supabase_admin and platform objects

- No membership grant to `postgres`; no elevation; no direct attempt to alter `supabase_admin` defaults.
- Do not create application tables or trusted Kit functions as `supabase_admin`.
- For platform-managed objects that appear in inventories, record actual owner, ACL, schema, and effective access. Do not change them unless a separate documented Supabase-supported procedure and a separately approved test justify the change.
- If a required Kit object can only be created by `supabase_admin`, stop and redesign the installation path. Do not silently accept broad defaults.

## 5. Required disposable proof before adopting the preferred path

A separate, narrowly scoped user approval is required before any database test. No such test is authorized by this design document.

Test only in `MiniMart-Disposable-Validation`, PostgreSQL 17.12, after capturing a fresh baseline:

1. Verify actual migration identity, role attributes, role memberships, and current default ACLs.
2. Test whether the migration identity can create `mini_mart_function_owner` with the exact restricted attributes.
3. Test the PostgreSQL 17 membership grant syntax/options and confirm the migration executor can assume the role with `SET ROLE` without granting unnecessary authority.
4. Test creating a harmless function under that role, transferring/retaining ownership as designed, and re-running the migration path.
5. Apply only the proposed dedicated-role function defaults within a transaction.
6. Create public and private function sentinels under the dedicated creator; verify PUBLIC, anon, authenticated, and service_role effective EXECUTE results.
7. Verify an explicit authenticated grant on one harmless public wrapper works, while private implementation and trigger sentinels remain non-callable by browser roles.
8. Verify the role has no BYPASSRLS and is not a tenant-table owner. Exercise representative RLS reads/writes with the intended policies; test cross-tenant denial and revoked membership.
9. Confirm functions created by the normal `postgres` role and platform-managed schemas retain their pre-test behavior.
10. Roll back the transaction, verify every sentinel is absent, and verify all pre-test defaults and ACLs are restored.

Capture exact SQLSTATEs, role membership options, object owners, ACLs, and effective privilege results. A successful `CREATE ROLE` alone is not sufficient evidence.

If any step fails, stop. Do not try role elevation, `supabase_admin` membership, table ownership transfer, or BYPASSRLS as a workaround.

## 6. Existing-object ACL remediation is separate

Default ACLs govern future objects; they do not repair existing application objects. The eventual install/upgrade migrations must separately:

- Revoke unsafe existing table privileges from PUBLIC and `anon`.
- Remove browser `TRUNCATE`, `REFERENCES`, and `TRIGGER` privileges.
- Inspect and remove stale column-level UPDATE/INSERT grants before regranting approved columns.
- Revoke sequence privileges not required by the browser API.
- Revoke PUBLIC and browser EXECUTE on every existing function by exact signature, then grant only approved wrapper calls.
- Verify schema USAGE and PostgREST exposure independently.
- Preserve only explicitly justified server-side permissions; never use broad GRANT ALL.

Apply the approved table/column matrix in `docs/REUSABLE-KIT-MIGRATION-ROLE-AND-ACL-DECISION.md`. RLS and grants are independent controls and both must pass.

## 7. Acceptance and regression gates

A clean install and a second migration that creates representative new objects must both pass:

- No anon effective privileges on application tables, sequences, or RPCs.
- Authenticated table and column privileges exactly match the approved matrix.
- No browser TRUNCATE, REFERENCES, or TRIGGER on application tables.
- No unintended PUBLIC or anon function EXECUTE.
- Authenticated can execute only the explicitly approved public wrappers.
- Private implementation and trigger functions cannot be called directly by browser roles.
- service_role retains only explicitly required server-side behavior.
- No unsafe inherited privilege through role membership.
- All object owners match the ownership manifest.
- RLS remains active for all tenant tables; cross-tenant and revoked-membership tests fail closed.
- Private schema remains outside PostgREST exposed schemas.
- The next migration's sentinels do not reintroduce unsafe privileges.
- Rollback restores the exact captured pre-test ACL state.

Use effective checks (`has_table_privilege`, `has_sequence_privilege`, `has_function_privilege`, `has_schema_privilege`) and inspect column ACLs, PUBLIC grants, and role memberships. ACL text alone is insufficient.

## 8. Rollback and change control

Before any separately approved persistent test or installation, capture exact global and schema-specific default ACLs, existing object ACLs, owners, role attributes, and memberships.

Rollback must restore only the captured entries and remove only test sentinels created by that test. Do not use blanket GRANT ALL, blanket schema-wide changes, or broad platform-schema revocations. Verify effective privileges after rollback.

Any persistent change requires:
- a specific disposable-project test approval;
- an explicit SQL diff and scope review;
- pre-change baseline capture;
- transaction/rollback plan;
- post-change effective privilege report;
- separate approval for production, merge, deployment, release, or customer installation.

## 9. Current decision and blockers

**Decision:** Do not persistently alter `postgres` global function defaults at this stage. Prefer a dedicated restricted function creator if the proof passes; otherwise use exact per-function ACL statements plus mandatory postconditions and sentinel regression tests. Do not alter `supabase_admin` defaults.

Still blocked:

1. Dedicated function creator feasibility and RLS behavior are unproven.
2. The actual customer migration executor/default ACL inventory procedure is not yet validated across customer-like projects.
3. The exact fallback per-function ACL enforcement and sentinel regression test are not implemented in versioned migrations.
4. Existing application object ACL remediation is not implemented or tested.
5. All other previously recorded product/security release blockers remain open.

**No persistent ACL changes were made. No SQL was executed. No production resource was changed. No merge, deployment, release, or customer installation is authorized.**


## 10. Disposable dedicated-function-owner feasibility test — 2026-12-30

The user separately approved a narrowly scoped transaction test on `MiniMart-Disposable-Validation` (PostgreSQL 17.12). The test used only a disposable schema, a two-row tenant-labelled probe table, two harmless functions, and the proposed dedicated role. It did not touch application objects.

**Passed checks:**

- Created `mini_mart_function_owner` with `NOLOGIN`, `NOINHERIT`, `NOSUPERUSER`, `NOCREATEDB`, `NOCREATEROLE`, `NOREPLICATION`, and `NOBYPASSRLS`.
- Granted membership to `postgres` with `ADMIN FALSE`, `INHERIT FALSE`, and `SET TRUE`; the recorded `pg_auth_members` options matched.
- `postgres` successfully executed `SET ROLE mini_mart_function_owner`.
- `postgres` successfully transferred ownership of a harmless function to the dedicated role.
- A function created while `SET ROLE mini_mart_function_owner` was active was owned by that role.
- The dedicated role was not the probe table owner and did not have `BYPASSRLS`. Its direct SELECT saw only the row allowed by its RLS policy.
- The role's global function default ACL successfully revoked EXECUTE from PUBLIC. A SECURITY DEFINER probe function owned by the dedicated role had no default PUBLIC EXECUTE; `anon` and `service_role` had no effective EXECUTE.
- An explicit EXECUTE grant to `authenticated`, issued while acting as the function owner, allowed an authenticated-role invocation. The function returned only the RLS-permitted row (one row), confirming RLS remained active for this non-owner, non-BYPASSRLS definer.
- A prior attempt to issue the explicit grant outside `SET ROLE` did not complete the test; its transaction rolled back. The corrected test performed the grant as the dedicated function owner and passed.

**Rollback verification:** the final transaction rolled back. Follow-up read-only checks confirmed the role, probe schema, probe table, probe functions, and dedicated-role default ACL entries were all absent. No persistent ACL or role change remained.

**Conclusion:** On this disposable PostgreSQL 17.12 project, the proposed restricted function-owner role is technically feasible for the tested minimal path, including role membership options, SET ROLE, function ownership, creator-specific PUBLIC EXECUTE defaults, and RLS enforcement. This materially supports the preferred architecture, but it is not yet a production-ready implementation.

**Limits still requiring design and tests:** this did not validate the full Mini-Mart RLS policy graph, membership-helper recursion, auth.uid() propagation, onboarding/checkout functions, Auth triggers, Supabase CLI migration invocation end-to-end, customer projects with different role configuration, or any `supabase_admin` creator path. The dedicated role's actual grants and ownership manifest must be derived from the reviewed function dependency graph; do not grant broad table or schema access. A separate approved test is required before any further database experiment.

No persistent database changes, application migrations, production changes, merge, deployment, release, or customer installation were made or authorized.

 
## 11. Ownership-transfer schema CREATE caveat

The dedicated-owner transaction test granted USAGE and CREATE on the isolated probe schema to mini_mart_function_owner before transferring function ownership. The test did not revoke CREATE after transfer or prove continued function operation without it. Therefore, do not describe the no-CREATE steady-state requirement as fully proven yet. The intended design remains temporary CREATE only during exact function ownership transfer, followed by immediate revoke and effective-privilege verification. A separate disposable test must prove this sequence before executable migration authoring. The final trusted-role grant manifest records this as an open proof item.


## 12. Temporary schema CREATE lifecycle proof — passed

A separately approved transaction-only test on MiniMart-Disposable-Validation (PostgreSQL 17.12) confirmed the proposed lifecycle:

- Temporarily grant USAGE and CREATE on an isolated schema to mini_mart_function_owner.
- Create a SECURITY DEFINER function while acting as that role and grant EXECUTE explicitly to authenticated.
- Revoke schema CREATE while retaining USAGE.
- Verify effective CREATE is false and USAGE remains true.
- Attempt to create another function as the dedicated role; PostgreSQL denies it for insufficient privilege.
- Invoke the existing SECURITY DEFINER function as authenticated after the revoke; it succeeds and returns the expected result.

The transaction rolled back. Follow-up checks confirmed the test role, schema, function, and role-specific default ACL rows were absent.

This closes the isolated proof for temporary schema CREATE followed by a no-CREATE steady state. It does not validate the complete Mini-Mart function dependency graph, production migration, or customer projects. The final grant manifest continues to require exact ownership, ACL, and effective-privilege assertions.
