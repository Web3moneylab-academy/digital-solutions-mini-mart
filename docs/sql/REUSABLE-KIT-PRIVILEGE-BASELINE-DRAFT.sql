-- DIGITAL SOLUTIONS Mini-Mart Reusable Kit
-- PROPOSED PRIVILEGE BASELINE ONLY — NOT APPROVED FOR EXECUTION.
-- Do not run against production. Reconcile frontend dependencies and validate
-- in a disposable Supabase project under the actual migration owner first.
--
-- This is a grant-matrix scaffold, not a complete security migration.
-- RLS policies, atomic onboarding RPC, helper functions, and RPC ACLs are
-- separate reviewed migration units. Do not treat grants as a substitute for RLS.

begin;

-- The application objects should be created by the documented migration owner.
-- These default-privilege statements are role-specific and MUST be reviewed
-- for the actual creator before use. They do not change supabase_admin defaults.
-- Example only; replace <migration_owner> after confirming the real role:
-- ALTER DEFAULT PRIVILEGES FOR ROLE <migration_owner> IN SCHEMA public
--   REVOKE ALL ON TABLES FROM PUBLIC, anon, authenticated;
-- ALTER DEFAULT PRIVILEGES FOR ROLE <migration_owner> IN SCHEMA public
--   REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC, anon, authenticated;
-- ALTER DEFAULT PRIVILEGES FOR ROLE <migration_owner> IN SCHEMA public
--   REVOKE ALL ON SEQUENCES FROM PUBLIC, anon, authenticated;

-- No browser-facing role should have any privilege on the application tables
-- by default. Explicit grants below reintroduce only the intended operations.
revoke all privileges on table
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
from public, anon, authenticated;

-- Profiles: users can read/update only their own row under RLS.
grant select, update on public.profiles to authenticated;

-- Businesses: creation is via an atomic create_business_with_owner RPC.
grant select, update on public.businesses to authenticated;

-- Membership: read own/tenant membership; staff-management writes are owner
-- controlled by RLS and a separately reviewed membership policy.
grant select, insert, update, delete on public.business_members to authenticated;

-- Settings: tenant-scoped reads and owner/manager writes, owner-only delete.
grant select, insert, update, delete on public.business_settings to authenticated;

-- Products: tenant-scoped CRUD, owner/manager policies.
grant select, insert, update, delete on public.products to authenticated;

-- Sales and sale_items are read-only through the Data API. All writes are
-- exclusively through the checked transactional RPCs.
grant select on public.sales, public.sale_items to authenticated;

-- Expenses: member inserts and role-scoped manager/owner maintenance.
grant select, insert, update, delete on public.expenses to authenticated;

-- Stock movements: read and controlled append-only inserts.
grant select, insert on public.stock_movements to authenticated;

-- Audit logs: read and append only; never edit/delete from the browser.
grant select, insert on public.audit_logs to authenticated;

-- Explicitly assert the dangerous privileges are absent from browser roles.
revoke truncate, references, trigger on table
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
from public, anon, authenticated;

-- Do not grant schema USAGE on private to anon/authenticated just to expose
-- helper functions. Stored policy expressions and wrapper calls must be tested
-- on a fresh project with the intended private-schema grants.
--
-- Do not grant EXECUTE on all functions. Each public wrapper must explicitly
-- revoke PUBLIC/anon and grant authenticated; private functions must have
-- explicit narrow EXECUTE ACLs and caller authorization.

-- Verification queries to run after applying in a disposable project:
-- select c.relname, r.rolname, has_table_privilege(r.rolname,c.oid,'TRUNCATE') as can_truncate,
--        has_table_privilege(r.rolname,c.oid,'REFERENCES') as can_reference,
--        has_table_privilege(r.rolname,c.oid,'TRIGGER') as can_create_trigger
-- from pg_class c join pg_namespace n on n.oid=c.relnamespace
-- cross join pg_roles r
-- where n.nspname='public' and c.relname in
-- ('profiles','businesses','business_members','business_settings','products',
--  'sales','sale_items','expenses','stock_movements','audit_logs')
-- and r.rolname in ('anon','authenticated');

-- ROLLBACK is the safe default while this file remains a proposal.
rollback;
