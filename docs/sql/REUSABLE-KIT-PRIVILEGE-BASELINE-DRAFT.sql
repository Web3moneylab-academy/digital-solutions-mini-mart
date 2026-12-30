-- DIGITAL SOLUTIONS Mini-Mart Reusable Kit
-- PROPOSED PRIVILEGE BASELINE ONLY — NOT APPROVED FOR EXECUTION.
-- Do not run against production. Reconcile the full repository and validate
-- in a disposable Supabase project under the actual migration owner first.
--
-- This draft is grounded in the current index.html source scan documented in
-- docs/REUSABLE-KIT-FRONTEND-PERMISSION-MAP.md. It is not a complete security
-- migration: RLS policies, atomic onboarding RPC, helper functions, and RPC
-- ACLs are separate reviewed migration units.

begin;

-- Default ACL strategy is intentionally unresolved until the actual object-
-- creating role is verified in a disposable Supabase project.
-- IMPORTANT: PostgreSQL global default privileges and per-schema defaults
-- compose additively. A per-schema REVOKE cannot cancel a privilege granted
-- globally. In particular, default PUBLIC EXECUTE on new functions must be
-- addressed at the global default-privilege level for the actual creator,
-- then any schema-specific grants must be reviewed separately.
-- Do not paste example ALTER DEFAULT PRIVILEGES statements until the creator,
-- global defaults, schema defaults, and role inheritance are inspected.
-- These statements cannot alter supabase_admin defaults unless executed with
-- the required authority; do not grant extra role membership as a workaround.

-- Remove inherited/direct browser access first; explicit grants follow.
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

-- Current page: membership discovery embeds businesses; shop details update.
grant select on public.businesses to authenticated;
grant update (phone, address) on public.businesses to authenticated;

-- Current page: discover memberships and display staff list; no staff writes yet.
grant select on public.business_members to authenticated;

-- Current approved Kit design: all product mutations use trusted RPCs.
-- save_product handles create/edit; archive_product handles soft archive.
-- No direct browser UPDATE grant is required.
grant select on public.products to authenticated;

-- Current page: load completed/voided sales and nested receipt lines only.
grant select on public.sales, public.sale_items to authenticated;

-- Current page: load expenses and insert a new expense.
grant select, insert on public.expenses to authenticated;

-- No direct browser table grants for these tables in the current page:
-- profiles (Auth trigger), business_settings (not queried),
-- stock_movements and audit_logs (trusted RPC internals).
-- Staff-management writes are not granted until the feature is implemented.
-- Business INSERT is reserved for atomic create_business_with_owner RPC.
-- RPC EXECUTE grants are defined separately by exact function signature:
-- authenticated may execute only the approved public wrappers and
-- create_business_with_owner; private implementations remain inaccessible.

-- Explicitly deny dangerous table-level privileges, including those inherited
-- from PUBLIC. RLS does not protect TRUNCATE.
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

-- After this migration is implemented in a disposable project, verify
-- effective privileges (not merely grants shown in information_schema):
-- select c.relname, r.rolname,
--   has_table_privilege(r.rolname,c.oid,'SELECT') as can_select,
--   has_table_privilege(r.rolname,c.oid,'INSERT') as can_insert,
--   has_table_privilege(r.rolname,c.oid,'UPDATE') as can_update,
--   has_table_privilege(r.rolname,c.oid,'DELETE') as can_delete,
--   has_table_privilege(r.rolname,c.oid,'TRUNCATE') as can_truncate,
--   has_table_privilege(r.rolname,c.oid,'REFERENCES') as can_reference,
--   has_table_privilege(r.rolname,c.oid,'TRIGGER') as can_create_trigger
-- from pg_class c join pg_namespace n on n.oid=c.relnamespace
-- cross join pg_roles r
-- where n.nspname='public' and c.relname in
-- ('profiles','businesses','business_members','business_settings','products',
--  'sales','sale_items','expenses','stock_movements','audit_logs')
-- and r.rolname in ('anon','authenticated');

-- Proposal remains inert by default.
rollback;
