# Customer Installation Security Baseline — Execution Design

Status: design only; not executed.
Target branch: `product-kit-foundation`.
Purpose: define a safe, repeatable security setup for a customer-owned Mini-Mart Supabase project.

## Non-negotiable release rules

- Never run this baseline against the current live Mini-Mart project.
- Do not reuse production business IDs, users, rows, secrets, backup objects, or scheduled-job configuration.
- Keep customer projects isolated unless a separately reviewed cloud multi-tenant architecture is approved.
- Enable RLS on every exposed application table and prove cross-tenant denial with separate test identities.
- No browser role receives TRUNCATE, REFERENCES, or TRIGGER on application tables.
- Do not grant EXECUTE on maintenance, backup, restore, or internal functions to anon/PUBLIC.
- Use explicit per-table grants and per-function EXECUTE grants; do not use blanket GRANT ALL.

## Evidence from the current project (read-only)

- All ten audited public application tables are owned by `postgres`.
- The inspected public RPCs `checkout_sale`, `void_sale`, `save_product`, and `restore_business_backup` are owned by `postgres`.
- Default ACL entries exist for both `postgres` and `supabase_admin` in `public`.
- The `postgres` default table ACL grants TRUNCATE, REFERENCES, and TRIGGER to anon, authenticated, and service_role.
- The `supabase_admin` defaults include broad table and sequence grants to browser roles and EXECUTE on new functions to anon/authenticated/service_role.
- The database tool's session is `postgres`; it is not a superuser and is not a member of `supabase_admin`. It cannot alter `supabase_admin`'s default privileges in this role context.

These observations describe the current project only. A fresh customer project may have different roles, ownership, ACLs, and migration execution context. Re-inspect every installation.

## Required installation sequence

### Phase 0 — preflight (read-only)

Capture and review:
1. `current_user` and `session_user`.
2. Ownership of every application table, sequence, view, and function.
3. Existing table, sequence, schema, and function ACLs.
4. Default ACLs for every role that creates objects in `public`.
5. Role memberships and whether the migration role can set/alter each creator role.
6. Existing policies, triggers, function security mode, function search_path, and exposed schemas.
7. Which RPCs the browser actually calls.

Stop if the execution role, ownership, or ACL provenance is unclear.

### Phase 1 — create schema objects

Run the reviewed schema migrations using one documented owner/execution role. Prefer predictable ownership for all application objects. Do not mix object creators casually; default privileges are specific to the role that creates each object.

Enable RLS immediately for every exposed application table. Add policies only after defining the intended owner/manager/cashier access matrix.

### Phase 2 — existing object privileges

For application tables:
- Revoke all direct table privileges from `anon` and `PUBLIC`.
- Remove `TRUNCATE`, `REFERENCES`, and `TRIGGER` from `authenticated` and `PUBLIC`.
- Grant only the specific SELECT/INSERT/UPDATE/DELETE operations required by the application to `authenticated`.
- Keep RLS policies as the row-level authorization boundary.
- Review sequence privileges separately; do not assume table grants cover generated IDs.
- Check schema USAGE and inherited privileges as well as direct ACL entries.

Do not copy the exact existing-table SQL to a customer database until table names, owners, current grants, and application dependencies have been confirmed.

### Phase 3 — future-object defaults

For each object-creating role:
- Set table defaults to no browser-role access by default.
- Set sequence defaults to no browser-role access by default.
- Set function defaults so `PUBLIC` and `anon` do not receive EXECUTE by default.
- Add explicit grants for each intended browser-facing table, sequence, and RPC after policies and behavior are reviewed.

**Administrator-only boundary:** the current project demonstrates that the normal `postgres` migration role cannot alter `supabase_admin` defaults. If a platform-managed role creates application objects, its defaults must be handled through a separately authorized administrator procedure. Do not add role membership or elevate privileges just to make a migration pass. If the platform does not provide a safe supported path, use a different documented object-creation strategy and verify it in a disposable project.

### Phase 4 — function hardening

For every function:
- Record owner, SECURITY INVOKER/DEFINER mode, search_path, arguments, and EXECUTE ACL.
- Use SECURITY INVOKER unless elevated privileges are demonstrably required.
- For SECURITY DEFINER functions, set a safe fixed search_path and schema-qualify referenced objects.
- Validate `auth.uid()`, business membership, role, and business scope inside the function; never trust a client-supplied user ID or role.
- Revoke EXECUTE from `PUBLIC` and `anon` unless there is a documented public use case.
- Grant EXECUTE to `authenticated` only for intended browser-facing RPCs.
- Keep backup/restore and maintenance entry points server-side unless separately proven safe.

### Phase 5 — automated acceptance tests

Use at least two independent business tenants and two owner identities, plus manager/cashier users.

Required tests:
- Anonymous access denied to application data and private RPCs.
- Owner can perform intended operations only within their own business.
- Manager and cashier permissions match the documented matrix.
- Tenant A cannot SELECT, INSERT, UPDATE, DELETE, or invoke RPCs against Tenant B.
- A user cannot self-assign an owner membership in an existing tenant.
- Revoked membership immediately removes access.
- No browser role has TRUNCATE, REFERENCES, or TRIGGER on application tables.
- Generated IDs work with the minimum sequence privileges.
- Checkout, void, product save, backup and restore pass positive and negative tests.
- Future test table/function/sequence objects receive the intended defaults.

Verify effective privileges, not just ACL text. Include `has_table_privilege`, `has_sequence_privilege`, and `has_function_privilege` checks, plus actual authenticated requests under each test identity.

## Release gate

Do not label the Starter Kit production-ready until:
- A clean disposable customer-like project can be provisioned from documented migrations.
- The installation completes without manual production data or privileged secrets.
- All security acceptance tests pass.
- Backup/restore and recovery are tested.
- The installation guide identifies every manual administrator-only step.
- A rollback and customer recovery procedure is documented.

## Current project boundary

The current live Mini-Mart has not been changed. The SQL in `docs/sql/PRIVILEGE-REMEDIATION-PROPOSAL.sql` remains a proposal and contains an administrator-only section that must not be run by the normal `postgres` migration role.
