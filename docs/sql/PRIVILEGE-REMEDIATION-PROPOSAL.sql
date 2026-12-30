-- DIGITAL SOLUTIONS Mini-Mart
-- PROPOSED privilege hardening only — NOT APPLIED.
-- Target branch: product-kit-foundation
-- Target schema: public
--
-- IMPORTANT:
-- 1. This is a review template, not a production-ready migration.
-- 2. Do not run against the live Mini-Mart project.
-- 3. Test in a disposable customer-like Supabase project first.
-- 4. Confirm object ownership and default-privilege creators before execution.
-- 5. Review all browser-called RPCs and generated Supabase objects before changing
--    function/default privileges.
--
-- Finding addressed:
-- PostgreSQL TRUNCATE is not governed by RLS. The current audit found effective
-- TRUNCATE privilege on the ten application tables for anon and authenticated.
--
-- Existing application tables audited:
-- profiles, businesses, business_members, business_settings, products, sales,
-- sale_items, expenses, stock_movements, audit_logs.
--
-- SECTION A — existing application tables
-- Revoke from PUBLIC as well as anon: effective privileges may be inherited
-- through PUBLIC, and revoking only from anon would not remove those grants.
-- RLS remains the row-level authorization layer for authenticated users.
REVOKE ALL PRIVILEGES ON TABLE
  public.profiles,
  public.businesses,
  public.business_members,
  public.business_settings,
  public.products,
  public.sales,
  public.sale_items,
  public.expenses,
  public.stock_movements,
  public.audit_logs
FROM PUBLIC, anon;

-- Preserve the CRUD privileges currently used by the browser application,
-- while removing privileges that bypass/undermine the intended RLS boundary.
REVOKE TRUNCATE, REFERENCES, TRIGGER ON TABLE
  public.profiles,
  public.businesses,
  public.business_members,
  public.business_settings,
  public.products,
  public.sales,
  public.sale_items,
  public.expenses,
  public.stock_movements,
  public.audit_logs
FROM PUBLIC, authenticated;

-- Read-only ownership/default-ACL inspection on the current project found:
--   - all ten audited application tables are owned by postgres;
--   - checkout_sale, void_sale, save_product, and restore_business_backup
--     are owned by postgres;
--   - public default ACL entries exist for both postgres and supabase_admin.
-- The supabase_admin defaults include broad table and sequence grants to
-- anon/authenticated/service_role, and function EXECUTE to anon/authenticated/
-- service_role. The postgres table defaults include DML-adjacent elevated
-- privileges (TRUNCATE, REFERENCES, TRIGGER) for anon/authenticated/service_role.
--
-- SECTION B — future tables created by supabase_admin (ADMINISTRATOR ONLY)
-- Default privileges are creator-specific. These statements only affect
-- future objects created by this role in public, not existing objects.
-- Read-only role inspection found the current migration session is postgres,
-- postgres is NOT a member of supabase_admin, and postgres is not a superuser.
-- Therefore this section is expected to fail when run by the normal postgres
-- migration role. Do not include it in an ordinary migration transaction.
-- It requires a separately authorized administrator procedure executed with
-- sufficient authority, or an approved change to role membership. Do not grant
-- role membership merely to make this draft run; review the security impact.
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public
  REVOKE ALL PRIVILEGES ON TABLES FROM PUBLIC, anon, authenticated;

-- New tables should receive explicit grants only after their RLS policies
-- and required browser operations have been reviewed. Sequence defaults must
-- also be tightened because generated IDs may rely on sequence privileges.
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public
  REVOKE ALL PRIVILEGES ON SEQUENCES FROM anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public
  REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC, anon, authenticated;

-- SECTION C — future objects created by postgres (NORMAL MIGRATION ROLE)
-- The audit observed default TRUNCATE/REFERENCES/TRIGGER grants for browser
-- roles from this creator. Remove only those elevated defaults here.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE TRUNCATE, REFERENCES, TRIGGER ON TABLES FROM PUBLIC, anon, authenticated;

-- The current postgres sequence default ACL grants only to postgres, so no
-- sequence revocation is included for that creator at this time.
--
-- SECTION D — explicit grants after review
-- Do not add blanket GRANT statements here. For each new table:
--   1. enable RLS;
--   2. create and test least-privilege policies;
--   3. grant only the table operations actually needed by authenticated users;
--   4. grant EXECUTE only on intentionally browser-callable RPCs;
--   5. keep maintenance/backup functions inaccessible to anon/authenticated.
--
-- SECTION E — required verification (run in a disposable test project)
-- Check each application table:
--   SELECT
--     has_table_privilege('anon', 'public.products', 'SELECT') AS anon_select,
--     has_table_privilege('anon', 'public.products', 'TRUNCATE') AS anon_truncate,
--     has_table_privilege('authenticated', 'public.products', 'TRUNCATE') AS auth_truncate,
--     has_table_privilege('authenticated', 'public.products', 'SELECT') AS auth_select;
--
-- Expected:
--   anon_* = false
--   auth_truncate = false
--   auth_select = true where the UI needs reads (RLS still filters rows).
--
-- Repeat for all ten tables and inspect function EXECUTE privileges, sequence
-- privileges, schema USAGE, and effective privileges inherited through role
-- membership. Then run positive and negative RLS tests:
--   - authenticated owner can perform intended owner operations;
--   - cashier can perform only intended cashier operations;
--   - one tenant cannot read or mutate another tenant's rows;
--   - anonymous users cannot access application tables or RPCs;
--   - revoked members lose access;
--   - backup/restore and checkout/void RPCs still work for authorized roles.
--
-- Rollback planning:
-- Record the exact pre-change grants/default ACLs first. Rollback must restore
-- only those recorded grants; do not use broad GRANT ALL as a shortcut.
