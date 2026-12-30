# Initial Production Security Review — Productization Findings

Review type: read-only inspection of the existing production database and the product branch frontend.
Date: 2026-12-30.
Scope: public table RLS flags, visible policies, selected RPC/function definitions and grants, triggers, and frontend configuration.
This is an initial engineering review, not a penetration test or security certification.

## Findings requiring product-kit work

### 1. Fixed tenant configuration in the frontend — release blocker
The current `index.html` contains a fixed Supabase project URL and the original Mini-Mart business UUID. A customer copy must not inherit either value. Replace them with customer-specific public configuration and authenticated business membership discovery. Do not treat a configurable UUID as authorization.

### 2. Scheduled database backup function is tenant-specific — release blocker for reusable/cloud edition
The production function `private.create_mini_mart_daily_backup()` embeds the original business UUID and writes to the private archive table. It is a production-specific backup workflow, not a reusable multi-tenant backup implementation. Do not copy this function unchanged into a customer kit or shared cloud platform. Design a separate, explicitly scoped backup implementation for each customer/business, with server-side authorization and isolated secrets/storage.

### 3. Security-definer functions need explicit review — release blocker
The following functions were observed as SECURITY DEFINER:
- `private.can_bootstrap_owner(uuid)`
- `private.has_business_role(uuid,text[])`
- `private.checkout_sale(uuid,jsonb,text,numeric)`
- `private.save_product(...)`
- `private.void_sale(uuid,uuid,text)`
- `public.restore_business_backup(uuid,jsonb)`
- `public.handle_new_user()`
- `private.create_mini_mart_daily_backup()`

The checkout, save-product and void-sale private implementations check authenticated membership/role and constrain row lookups/writes by the supplied business ID. This is a useful pattern, but every privileged function, wrapper, grant and future function still needs review. Confirm function EXECUTE grants are restricted to intended roles and ensure no unintended public/anon execution.

### 4. Restore coverage and integrity need review
The observed `public.restore_business_backup` checks the signed-in user is the business owner and checks the backup's business ID. It restores products, sales, sale items and expenses. The observed function does not restore business settings, stock movement history or audit logs. The final kit must document exactly what is backed up/restored and test referential integrity, duplicate handling and restore behavior in an isolated project.

### 5. RLS policies are role-aware, but RLS-enabled is not a complete proof
All 10 inspected public tables reported RLS enabled. Policies use `private.has_business_role` for business-scoped access. Cashier access is narrower for sales, sale items and expenses; owner/manager permissions cover management actions. These are positive signs, but this read-only catalog review does not prove all attack paths are safe. Add automated cross-tenant negative tests for SELECT/INSERT/UPDATE/DELETE and RPC calls with another business ID.

### 6. Storage policy inventory needs a separate verification
The catalog query did not return custom storage policies. Verify the private backup bucket's actual policy set, ownership, object path conventions, and access through Edge Functions. Do not infer that bucket privacy alone proves correct tenant isolation.

## Existing production protections to preserve

- Do not change the current production project, its users, business records, scheduled jobs, private bucket, Vault secrets or Edge Functions during productization.
- Keep the live app on `main` unchanged.
- Treat the current daily archive function and cloud backup workflow as production-specific until replaced through a separately reviewed migration.
- Never put service-role credentials, backup secrets or privileged tokens in browser code or Git.

## Next engineering sequence

1. Obtain a complete schema/function/policy export from a clean, isolated staging database when an isolated environment is available.
2. Build repeatable migrations and seed scripts for the reusable kit, excluding production IDs, records, secrets and scheduled-job configuration.
3. Design safe first-owner onboarding: create the business and owner membership atomically through a server-side flow; prevent claiming an existing business.
4. Replace frontend fixed business configuration with authenticated membership discovery and active-business selection.
5. Review all function definitions, EXECUTE grants, triggers, views, storage policies and Edge Functions.
6. Add automated two-business/two-user tests proving cross-tenant access is denied.
7. Test customer-scoped backup and restore independently.
8. Only then prepare a release candidate.

## Important limitation

The production catalog and function definitions were inspected read-only. No production SQL, migrations, data changes, or settings changes were made as part of this review.


## Additional finding from privilege inspection — critical review item

A read-only inspection of `information_schema.role_table_grants` found that the `authenticated` role has `TRUNCATE` privileges on at least `businesses`, `business_members`, `business_settings`, and `profiles`. The `anon` role also has `TRUNCATE` listed on these tables. The same inspection showed broad table privileges for authenticated users, including operations that should be constrained by RLS.

This is a release-blocking privilege issue: PostgreSQL `TRUNCATE` is not governed by row-level security. A table's RLS policies do not protect it from a role that has TRUNCATE privilege. The anon listing must also be investigated; actual effective privileges and role inheritance should be confirmed before deciding the minimum safe grants.

**No privileges were changed.** This review was read-only, and the live Mini-Mart must not be modified without explicit approval and a reviewed remediation plan.

Before any customer kit release:
- Revoke unnecessary `TRUNCATE`, `REFERENCES`, and `TRIGGER` privileges from `anon` and `authenticated` on application tables.
- Grant only the required table-level operations to `authenticated`; rely on RLS for row authorization.
- Keep privileged maintenance and backup access server-side.
- Inspect default privileges so newly created tables do not reintroduce broad grants.
- Verify effective privileges with `has_table_privilege` and run cross-tenant negative tests after changes.

This finding also warrants a separate review of the live production project. Do not apply a blanket revoke without first checking application dependencies and testing a precise remediation in an isolated environment.


## Confirmed effective privileges and default privileges (follow-up audit)

A second read-only check used PostgreSQL's `has_table_privilege` against all 10 public application tables. It confirms:
- `anon` has effective `TRUNCATE` privilege on all 10 tables, despite having no effective SELECT/INSERT/UPDATE/DELETE on those tables.
- `authenticated` has effective SELECT, INSERT, UPDATE, DELETE and TRUNCATE privileges on all 10 tables.
- RLS is enabled on all 10 tables, but RLS does not filter or block TRUNCATE.

The default-privilege inspection also found broad defaults for objects created by `supabase_admin` in `public`: new tables default to broad privileges for anon, authenticated and service_role; new functions default to EXECUTE for anon, authenticated and service_role. A separate default ACL for objects created by `postgres` in `public` gives anon and authenticated table-level `TRUNCATE`, `REFERENCES` and `TRIGGER`, and default function EXECUTE only to postgres. These are creator-specific defaults and both must be considered when preparing a customer installation baseline.

### Proposed least-privilege baseline (not applied)

For the reusable kit, the migration should:
1. Revoke all table privileges on application tables from `anon`.
2. Revoke `TRUNCATE`, `REFERENCES`, and `TRIGGER` from `authenticated` on application tables; retain only the CRUD operations needed by the browser, with RLS policies determining which rows and operations are allowed.
3. Set explicit default privileges for every role that creates application objects so future public tables do not grant broad privileges to anon, and authenticated receives only the approved minimum. Also set function defaults so new privileged functions are not executable by PUBLIC/anon by default.
4. Explicitly grant EXECUTE on each intended client-callable RPC to `authenticated` only; keep internal and maintenance functions inaccessible to browser roles.
5. Re-check effective privileges with `has_table_privilege`, inspect function EXECUTE grants, and run positive and negative RLS tests as separate test users.

The exact SQL must be tested against a disposable customer-like Supabase project first. Because the current live app is functional and some operations depend on RPCs, do not apply the proposed baseline to production without a reviewed dependency map, rollback plan, and explicit approval.


## Object ownership and sequence-default follow-up

A further read-only catalog check confirmed that all ten audited public application tables are owned by `postgres`. The inspected core public RPCs — `checkout_sale`, `void_sale`, `save_product`, and `restore_business_backup` — are also owned by `postgres`.

The public-schema default ACL catalog contains entries for both `postgres` and `supabase_admin`:
- `postgres` table defaults include `TRUNCATE`, `REFERENCES`, and `TRIGGER` for anon, authenticated and service_role; its sequence and function defaults in the catalog grant only to postgres.
- `supabase_admin` table defaults include broad table privileges for anon, authenticated and service_role; sequence defaults grant sequence privileges to those roles; function defaults grant EXECUTE to anon, authenticated and service_role.

This confirms that the proposed customer baseline must account for both creators and include sequence defaults. It does **not** prove that the current deployment process always creates objects under either role. Before applying default-privilege changes, verify the actual migration executor role and its membership/authority to alter each creator's defaults. PostgreSQL default privileges are creator-specific; changing one creator's defaults does not change objects created by another.

The proposed SQL file at `docs/sql/PRIVILEGE-REMEDIATION-PROPOSAL.sql` was updated to include the sequence-default review and these observed ownership facts. It remains a proposal only. No live database privileges, ACLs, schema objects, or data were modified.
