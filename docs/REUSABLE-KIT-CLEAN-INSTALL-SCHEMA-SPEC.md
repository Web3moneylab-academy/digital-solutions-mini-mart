# Reusable Kit Clean-Install Database Schema Specification

**Status:** Design specification only — not an executable migration or release approval.  
**Target:** Customer-hosted Mini-Mart Reusable Kit.  
**Working branch:** `product-kit-foundation`.  
**Production boundary:** The live DIGITAL SOLUTIONS Mini-Mart project, its users, business records, scheduled jobs, Storage bucket, Vault secrets and Edge Functions are excluded.

## 1. Purpose and installation boundary

Define a repeatable, customer-safe database installation for a brand-new Supabase project. Each customer installation owns its own Supabase project, Auth users, database, Storage and backup configuration. The Reusable Kit must not connect to the DIGITAL SOLUTIONS production project or depend on Cloud subscription, platform-staff, billing or provisioning tables.

The install should be deterministic: a clean project can be built from versioned migrations, followed by an explicitly optional demo seed and a customer-specific configuration step.

## 2. Evidence and confidence

The following application objects are confirmed by the read-only production review and existing product documentation:

| Object | Confirmed purpose / dependency | Clean-install status |
|---|---|---|
| `profiles` | User profile data; linked to Supabase Auth identity | Column-level definition still to extract |
| `businesses` | Shop/tenant root | Column-level definition still to extract |
| `business_members` | User-to-business membership and role; tenant authorization source | Column-level definition still to extract |
| `business_settings` | Business-specific settings | Column-level definition still to extract |
| `products` | Tenant-owned inventory/product records | Column-level definition still to extract |
| `sales` | Tenant-owned sales; cashier identity reference | Column-level definition still to extract |
| `sale_items` | Sale line items; references parent sale and optional product | Column-level definition still to extract |
| `expenses` | Tenant-owned expenses; recorder identity reference | Column-level definition still to extract |
| `stock_movements` | Tenant-owned inventory movement history | Column-level definition still to extract |
| `audit_logs` | Tenant-scoped audit history | Column-level definition still to extract |

The reviewed authorization helper is `private.has_business_role(uuid,text[])`. The observed client-facing operations include `checkout_sale`, `save_product`, `void_sale` and `restore_business_backup`. The existing product save, checkout and void implementations use privileged internal functions with explicit role checks. The clean installer must reproduce only reviewed behavior, not blindly copy production function bodies.

**Important evidence gap:** The current repository documentation does not contain a complete authoritative schema export covering every column, type, default, check, unique constraint, foreign key, index, trigger, function signature/body, policy, grant and dependency. Therefore this specification deliberately does not invent those details or provide pseudo-complete SQL.

## 3. Scope exclusions

Do not include these production-specific or Cloud-only objects in the standalone kit baseline:

- Production business UUIDs, production Auth user IDs, sales, products, expenses or other live records.
- Production-specific scheduled backup function, cron job, Vault secret, backup bucket or hard-coded business ID.
- Cloud platform tables such as `platform_staff`, `platform_audit_logs`, `platform_provisioning_requests`, `platform_approvals`, `business_subscriptions`, `subscription_plans`, `plan_entitlements`, `billing_events`, `business_backup_jobs` and `platform_outbox`.
- Platform super-admin console, Cloud invitation flow, shared-platform billing and subscription entitlements.
- Any service-role key, database password, JWT secret, backup secret or other credential.

The kit may include a customer-managed backup/restore feature, but its server-side implementation and storage policies must be designed and tested separately for the customer's own project.

## 4. Required dependency order

The final migration sequence should respect these dependencies:

1. **Extensions and schemas:** install only extensions actually required; create and lock down the `private` schema before adding helper functions.
2. **Auth-linked profile layer:** create profile table and its Auth-user relationship; add the profile-maintenance trigger only after its function and grants are reviewed.
3. **Tenant core:** create `businesses`, then `business_members`, then the membership/role helper.
4. **Business configuration:** create `business_settings`.
5. **Operational records:** create `products`, `sales`, `sale_items`, `expenses`, `stock_movements` and `audit_logs` in foreign-key dependency order.
6. **Integrity and performance:** add confirmed foreign keys, unique/check constraints and indexes; do not infer missing business rules.
7. **Authorization:** enable RLS on every exposed table, add reviewed policies, set schema/table/sequence/function grants and creator-specific default privileges.
8. **Transactional operations:** add internal implementation functions, then public RPC wrappers, then explicit EXECUTE grants.
9. **Owner bootstrap:** add a secure first-owner onboarding mechanism that cannot let a later user claim an existing business.
10. **Optional backup/restore:** add only after tenant scoping, Storage access and restore integrity tests pass.

Migration order is a design sequence, not proof that the current production schema already follows it.

## 5. Tenant and identity invariants

The finished schema and its tests must enforce all of the following:

- Every business-owned row carries a non-null tenant/business reference where the data model requires it.
- A user's access is derived from the authenticated identity and a current `business_members` record; a browser-supplied business UUID is only a selector, never proof of authorization.
- Membership role checks happen in the database or trusted server-side code, not only in frontend visibility rules.
- Foreign keys and, where necessary, composite tenant-aware constraints prevent child records from linking to another business's parent or product.
- Removed membership immediately removes access on the next authorized request.
- Historical staff identity references may remain on old sales/expenses after staff removal, provided the referenced Auth identity still exists and the record remains within its original tenant.
- First-owner creation must be atomic: create a new business and its owner membership together through a trusted, one-time bootstrap path. Never allow arbitrary users to self-assign owner to an existing business.
- No platform administrator role is implicitly created in the customer-hosted kit.

## 6. RLS, grants and function security baseline

The previous production audit found a serious privilege issue: RLS alone does not protect a table from a role with `TRUNCATE` privilege. The production review also found broad creator-specific default privileges. The reusable kit must be designed from least privilege rather than copying those effective grants.

Required baseline:

- Enable RLS on every customer-facing application table.
- Revoke application-table access from `anon`; anonymous users must not read or mutate shop data.
- Grant `authenticated` only the table-level operations required by the UI. Remove `TRUNCATE`, `REFERENCES` and `TRIGGER` from browser roles.
- Keep privileged maintenance, onboarding and backup functions inaccessible to `PUBLIC`, `anon` and ordinary browser users.
- Set explicit default privileges for every role that creates objects in the application schema. Review tables, sequences and functions separately; default ACLs are creator-specific.
- Grant EXECUTE only on intentionally client-callable RPC wrappers. Internal helpers should be inaccessible to browser roles.
- Every SECURITY DEFINER function must use a safe fixed/empty `search_path`, fully qualified object references, explicit authorization, bounded inputs and reviewed ownership.
- Do not assume that a normal migration role can alter defaults belonging to a privileged Supabase administrator role. Verify the actual role authority in a disposable project; do not grant role membership merely to bypass that boundary.
- Verify effective privileges with `has_table_privilege`, `has_sequence_privilege` and `has_function_privilege`, including inherited and PUBLIC grants.

The exact GRANT/REVOKE statements must be generated only after the full object and application dependency inventory is available.

## 7. RPC and trigger inventory to reconstruct

The clean installation must include documented, tested definitions for:

- Checkout: validates current user membership and cashier/manager/owner role; validates products and quantities inside the target business; writes sale, sale items, stock changes and audit records transactionally.
- Product save: restricts create/update and stock adjustments to authorized management roles and the selected tenant.
- Sale void: restricts voiding to authorized roles; updates sale status, restores stock, records movement and audit data atomically.
- Backup restore: owner-only; validates backup origin, shape, size and row limits; rejects cross-tenant IDs/references; runs transactionally; documents duplicate/idempotent behavior.
- Profile maintenance trigger, if required: safe Auth-to-profile synchronization without granting browser access to privileged implementation details.
- Timestamp/updated-at triggers, if present: inventory their exact affected columns and behavior rather than assuming all tables share one trigger.

For every function, record signature, owner, language, SECURITY INVOKER/DEFINER, search_path, grants, callers, authorization checks, table dependencies and negative tests. Public wrapper and private implementation must be treated as separate security objects.

## 8. Backup and restore contract

A customer-hosted kit must never inherit the production hard-coded backup worker. Before backup is shipped, decide and document:

- Which tables are included and excluded, and why.
- Whether audit and stock movement history are included.
- Consistent-snapshot strategy and pagination/size limits.
- Private Storage bucket and path layout.
- Server-side secret handling, authorization and rate limits.
- Download authorization and short-lived signed URL policy, if applicable.
- Restore owner verification, preflight checks, transaction rollback, referential integrity and duplicate policy.
- Retention, deletion and customer responsibility for independent copies.

The existing restore proposal is a hardening reference, not a verified migration. In particular, test product-to-sale-item tenant references, historical staff references, same-business duplicate behavior and rollback before adopting it.

## 9. Seed and configuration separation

Provide two separate artifacts:

**Core install:** schema, policies, grants, functions and triggers only. No real shop data and no production identifiers.

**Optional demo seed:** clearly labelled fictitious products and settings, designed for a fresh test installation. It must be safe to omit and must not create Auth users or credentials. Demo sales should be excluded by default or unmistakably marked as sample data.

Customer configuration must contain only the customer's Supabase project URL and publishable/anon key in public frontend configuration. Service-role keys, database passwords and backup secrets remain server-side and are never committed.

## 10. Proposed repository layout

Once the schema is fully reconstructed and reviewed, package it in a versioned structure such as:

```text
supabase/
  config.toml
  migrations/
    0001_extensions_and_private_schema.sql
    0002_profiles.sql
    0003_tenant_core.sql
    0004_business_settings.sql
    0005_operational_tables.sql
    0006_constraints_and_indexes.sql
    0007_rls_policies.sql
    0008_least_privilege_grants.sql
    0009_authorization_helpers.sql
    0010_transactional_rpcs.sql
    0011_owner_bootstrap.sql
    0012_backup_restore.sql        # only after approval and tests
  seed.sql                         # optional fictitious demo data
docs/
  INSTALLATION.md
  DATABASE-REFERENCE.md
  SECURITY-AND-ROLES.md
  BACKUP-RESTORE.md
  RELEASE-CHECKLIST.md
```

These filenames are proposed packaging boundaries, not existing migrations and not an assertion that each phase is independently deployable.

## 11. Required clean-install verification gates

A release candidate must pass in a disposable Supabase project with at least two businesses and two independent users:

1. A clean database builds from migrations in order with no manual production-specific edits.
2. A second clean build produces the same schema and security state.
3. Owner bootstrap creates exactly one new business and owner membership; replay and unauthorized claim attempts fail safely.
4. Owner, manager and cashier can perform only their documented operations.
5. Anonymous users cannot access application tables or client RPCs.
6. Tenant A cannot SELECT, INSERT, UPDATE, DELETE, reference or restore Tenant B data.
7. Revoked members lose access; a forged or stale browser business ID grants nothing.
8. No browser role has TRUNCATE, REFERENCES or TRIGGER on application tables.
9. Future objects created by each migration role receive safe default ACLs.
10. SECURITY DEFINER functions have reviewed ownership, fixed search_path, narrow EXECUTE grants and explicit authorization.
11. Checkout, void, product save and restore pass success, failure, concurrency and rollback tests.
12. Invalid foreign references and cross-tenant product/sale IDs are rejected.
13. Backup coverage, privacy, download authorization and restore are tested end-to-end if included.
14. Demo seed is optional, fictitious, repeatable and does not create login credentials.
15. Frontend configuration contains no service-role key, secret or production project/business ID.

## 12. Open items before writing executable migrations

- Obtain an authoritative schema export from an isolated disposable copy or another approved safe source, including all columns, types, defaults, constraints, indexes, policies, grants, triggers, functions and dependencies.
- Reconcile that export against the frontend's actual queries and writes.
- Verify exact foreign-key delete/update actions and unique constraints.
- Inventory all sequences, views, storage objects/policies and extensions.
- Resolve the required first-owner bootstrap design for a customer-owned project.
- Decide the scope and packaging of backup/restore for the one-time kit.
- Confirm which Supabase-managed roles can set creator-specific default privileges in a fresh customer project.
- Execute migrations and the full acceptance suite only in a disposable environment.

## 13. Release decision

**Not ready for customer installation or sale as a self-service database package.** The product branch is a design and implementation workspace. This specification does not certify the current app or production database. Do not apply proposed migrations to the live project. The next technical prerequisite is a complete schema/function/policy export and disposable-project validation; only then should executable clean-install migrations be authored.
