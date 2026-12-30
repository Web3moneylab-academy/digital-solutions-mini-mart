-- DIGITAL SOLUTIONS Mini-Mart Reusable Kit
-- READ-ONLY INSTALLATION PREFLIGHT — DIAGNOSTIC ONLY
-- Do not treat this file as an installation migration.
-- Safe intent: SELECT/catalog inspection only. No DDL, DML, GRANT, REVOKE,
-- role changes, or function execution that mutates state.
-- Run first in a disposable customer-like Supabase project.
-- Review against that project's PostgreSQL version before packaging.

begin read only;

-- ---------------------------------------------------------------------------
-- 1. Current migration connection identity
-- ---------------------------------------------------------------------------
select
  current_database() as database_name,
  session_user as session_role,
  current_user as effective_role,
  current_setting('server_version') as postgres_version,
  current_setting('search_path') as configured_search_path,
  current_schemas(true) as effective_search_path_schemas;

-- ---------------------------------------------------------------------------
-- 2. Role attributes for relevant Supabase roles and the current identity
-- ---------------------------------------------------------------------------
select
  r.rolname,
  r.rolsuper,
  r.rolinherit,
  r.rolcreaterole,
  r.rolcreatedb,
  r.rolcanlogin,
  r.rolreplication,
  r.rolbypassrls,
  r.rolconnlimit
from pg_catalog.pg_roles r
where r.rolname in (
  session_user, current_user, 'postgres', 'supabase_admin',
  'anon', 'authenticated', 'service_role'
)
order by r.rolname;

-- ---------------------------------------------------------------------------
-- 3. Direct and inherited role memberships of the current session/effective
--    role. This reports role graph edges; it does not modify membership.
-- ---------------------------------------------------------------------------
with recursive membership_chain(member_oid, role_oid, depth, path) as (
  select
    m.member,
    m.roleid,
    1,
    array[m.member, m.roleid]::oid[]
  from pg_catalog.pg_auth_members m
  join pg_catalog.pg_roles member_role on member_role.oid = m.member
  where member_role.rolname in (session_user, current_user)

  union all

  select
    m.member,
    m.roleid,
    mc.depth + 1,
    mc.path || m.roleid
  from membership_chain mc
  join pg_catalog.pg_auth_members m on m.member = mc.role_oid
  where not m.roleid = any(mc.path)
)
select
  member_role.rolname as member_role,
  granted_role.rolname as granted_role,
  mc.depth,
  m.admin_option,
  m.inherit_option,
  m.set_option
from membership_chain mc
join pg_catalog.pg_roles member_role on member_role.oid = mc.member_oid
join pg_catalog.pg_roles granted_role on granted_role.oid = mc.role_oid
join pg_catalog.pg_auth_members m
  on m.member = mc.member_oid and m.roleid = mc.role_oid
order by mc.depth, member_role.rolname, granted_role.rolname;

-- ---------------------------------------------------------------------------
-- 4. Schema owners and effective schema privileges
-- ---------------------------------------------------------------------------
select
  n.nspname as schema_name,
  owner_role.rolname as schema_owner,
  target_role.rolname as checked_role,
  has_schema_privilege(target_role.rolname, n.oid, 'USAGE') as can_use,
  has_schema_privilege(target_role.rolname, n.oid, 'CREATE') as can_create
from pg_catalog.pg_namespace n
join pg_catalog.pg_roles owner_role on owner_role.oid = n.nspowner
cross join pg_catalog.pg_roles target_role
where n.nspname in ('public', 'private', 'auth', 'storage', 'extensions')
  and target_role.rolname in (
    session_user, current_user, 'anon', 'authenticated', 'service_role'
  )
order by n.nspname, target_role.rolname;

-- ---------------------------------------------------------------------------
-- 5. Application table owners, RLS flags, and effective privileges
-- ---------------------------------------------------------------------------
select
  n.nspname as schema_name,
  c.relname as object_name,
  owner_role.rolname as object_owner,
  c.relrowsecurity as rls_enabled,
  c.relforcerowsecurity as rls_forced,
  target_role.rolname as checked_role,
  has_table_privilege(target_role.rolname, c.oid, 'SELECT') as can_select,
  has_table_privilege(target_role.rolname, c.oid, 'INSERT') as can_insert,
  has_table_privilege(target_role.rolname, c.oid, 'UPDATE') as can_update,
  has_table_privilege(target_role.rolname, c.oid, 'DELETE') as can_delete,
  has_table_privilege(target_role.rolname, c.oid, 'TRUNCATE') as can_truncate,
  has_table_privilege(target_role.rolname, c.oid, 'REFERENCES') as can_references,
  has_table_privilege(target_role.rolname, c.oid, 'TRIGGER') as can_trigger
from pg_catalog.pg_class c
join pg_catalog.pg_namespace n on n.oid = c.relnamespace
join pg_catalog.pg_roles owner_role on owner_role.oid = c.relowner
cross join pg_catalog.pg_roles target_role
where n.nspname = 'public'
  and c.relkind in ('r', 'p', 'v', 'm', 'f')
  and c.relname in (
    'profiles', 'businesses', 'business_members', 'business_settings',
    'products', 'sales', 'sale_items', 'expenses', 'stock_movements',
    'audit_logs', 'business_onboarding_requests'
  )
  and target_role.rolname in ('anon', 'authenticated', 'service_role')
order by c.relname, target_role.rolname;

-- ---------------------------------------------------------------------------
-- 6. Sequence owners and effective privileges
-- ---------------------------------------------------------------------------
select
  n.nspname as schema_name,
  c.relname as sequence_name,
  owner_role.rolname as object_owner,
  target_role.rolname as checked_role,
  has_sequence_privilege(target_role.rolname, c.oid, 'USAGE') as can_use,
  has_sequence_privilege(target_role.rolname, c.oid, 'SELECT') as can_select,
  has_sequence_privilege(target_role.rolname, c.oid, 'UPDATE') as can_update
from pg_catalog.pg_class c
join pg_catalog.pg_namespace n on n.oid = c.relnamespace
join pg_catalog.pg_roles owner_role on owner_role.oid = c.relowner
cross join pg_catalog.pg_roles target_role
where n.nspname in ('public', 'private')
  and c.relkind = 'S'
  and target_role.rolname in ('anon', 'authenticated', 'service_role')
order by n.nspname, c.relname, target_role.rolname;

-- ---------------------------------------------------------------------------
-- 7. Function ownership, security mode, search_path config, and effective
--    EXECUTE privileges. Includes trigger functions and app RPC candidates.
-- ---------------------------------------------------------------------------
select
  n.nspname as schema_name,
  p.oid::regprocedure as function_signature,
  owner_role.rolname as function_owner,
  p.prosecdef as security_definer,
  p.proconfig as function_settings,
  l.lanname as language,
  target_role.rolname as checked_role,
  has_function_privilege(target_role.rolname, p.oid, 'EXECUTE') as can_execute
from pg_catalog.pg_proc p
join pg_catalog.pg_namespace n on n.oid = p.pronamespace
join pg_catalog.pg_roles owner_role on owner_role.oid = p.proowner
join pg_catalog.pg_language l on l.oid = p.prolang
cross join pg_catalog.pg_roles target_role
where n.nspname in ('public', 'private')
  and (
    p.proname in (
      'handle_new_user', 'set_updated_at', 'has_business_role',
      'create_business_with_owner', 'checkout_sale', 'save_product',
      'archive_product', 'void_sale', 'restore_business_backup'
    )
    or p.prorettype = 'trigger'::regtype
  )
  and target_role.rolname in ('anon', 'authenticated', 'service_role')
order by n.nspname, p.proname, p.oid::regprocedure::text, target_role.rolname;

-- ---------------------------------------------------------------------------
-- 8. Default ACL entries, distinguishing global (schema_name is NULL) from
--    per-schema defaults. acldefault() supplies built-in defaults when the
--    catalog has no explicit entry; this query lists explicit pg_default_acl
--    entries only. It is not a complete effective-default privilege report.
-- ---------------------------------------------------------------------------
select
  creator.rolname as object_creator,
  case when d.defaclnamespace = 0 then null else n.nspname end as schema_name,
  case d.defaclobjtype
    when 'r' then 'tables/views'
    when 'S' then 'sequences'
    when 'f' then 'functions'
    when 'T' then 'types'
    when 'n' then 'schemas'
    else d.defaclobjtype::text
  end as object_type,
  case when x.grantee = 0 then 'PUBLIC' else grantee_role.rolname end as grantee,
  x.privilege_type,
  x.is_grantable
from pg_catalog.pg_default_acl d
join pg_catalog.pg_roles creator on creator.oid = d.defaclrole
left join pg_catalog.pg_namespace n on n.oid = d.defaclnamespace
cross join lateral pg_catalog.aclexplode(d.defaclacl) x
left join pg_catalog.pg_roles grantee_role on grantee_role.oid = x.grantee
where creator.rolname in (
  session_user, current_user, 'postgres', 'supabase_admin'
)
order by creator.rolname, schema_name nulls first, object_type, grantee, x.privilege_type;

-- ---------------------------------------------------------------------------
-- 9. Existing policies on application tables. A clean install should not
--    inherit unknown permissive policies from an earlier app installation.
-- ---------------------------------------------------------------------------
select
  schemaname,
  tablename,
  policyname,
  permissive,
  roles,
  cmd,
  qual,
  with_check
from pg_catalog.pg_policies
where schemaname in ('public', 'private')
order by schemaname, tablename, policyname;

-- ---------------------------------------------------------------------------
-- 10. Auth trigger inventory relevant to the Kit
-- ---------------------------------------------------------------------------
select
  event_trigger_schema.nspname as table_schema,
  event_table.relname as table_name,
  trigger_row.tgname as trigger_name,
  pg_catalog.pg_get_triggerdef(trigger_row.oid, true) as trigger_definition,
  function_schema.nspname as function_schema,
  trigger_function.oid::regprocedure as trigger_function,
  function_owner.rolname as function_owner,
  trigger_function.prosecdef as function_security_definer,
  trigger_function.proconfig as function_settings
from pg_catalog.pg_trigger trigger_row
join pg_catalog.pg_class event_table on event_table.oid = trigger_row.tgrelid
join pg_catalog.pg_namespace event_trigger_schema
  on event_trigger_schema.oid = event_table.relnamespace
join pg_catalog.pg_proc trigger_function on trigger_function.oid = trigger_row.tgfoid
join pg_catalog.pg_namespace function_schema
  on function_schema.oid = trigger_function.pronamespace
join pg_catalog.pg_roles function_owner on function_owner.oid = trigger_function.proowner
where not trigger_row.tgisinternal
  and (
    (event_trigger_schema.nspname = 'auth' and event_table.relname = 'users')
    or
    (event_trigger_schema.nspname = 'public' and event_table.relname in (
      'profiles', 'businesses', 'business_settings', 'products'
    ))
  )
order by event_trigger_schema.nspname, event_table.relname, trigger_row.tgname;

-- ---------------------------------------------------------------------------
-- 11. PostgREST exposed-schema setting, if present in this database config.
--     This reads the current database setting only; deployment-level API
--     configuration may also need dashboard/config review.
-- ---------------------------------------------------------------------------
select
  name,
  setting
from pg_catalog.pg_settings
where name in ('pgrst.db_schemas', 'pgrst.db_extra_search_path')
order by name;

commit;

-- Interpretation notes:
-- * Empty result sets can mean an object/role/config entry does not exist.
-- * Effective privilege functions account for inherited grants; inspect role
--   membership and object ownership alongside them.
-- * Owners and superusers can have implicit powers not represented by a
--   narrow GRANT list. Never infer safety from ACL text alone.
-- * pg_default_acl contains explicit default ACL entries only. Compare with
--   PostgreSQL built-in defaults for the object creator and test sentinel
--   table/sequence/function creation in a disposable project.
-- * PostgREST exposure is also controlled by project API configuration;
--   absence of a database setting here is not proof that a schema is hidden.
-- * This diagnostic does not prove tenant isolation or RPC correctness. Those
--   require authenticated integration tests with separate tenant identities.
