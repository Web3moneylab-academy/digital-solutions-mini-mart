-- DIGITAL SOLUTIONS Mini-Mart Reusable Kit
-- RLS + first-owner onboarding proposal.
-- STATUS: NOT APPROVED FOR EXECUTION. Do not run against production.
-- Validate in a disposable Supabase project under the intended migration owner.
--
-- This file is a review draft, not a complete install migration. It assumes the
-- ten core tables and columns described in REUSABLE-KIT-CLEAN-INSTALL-SCHEMA-SPEC.md.
-- It deliberately leaves business_members client writes disabled: implement
-- separate owner-authorized staff-management RPCs before granting those writes.
--
-- This migration is intentionally rolled back at the end.

begin;

create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated;

-- Membership predicate: reveals only whether the current caller has one of the
-- supplied roles in the specified business. It never returns membership rows.
create or replace function private.has_business_role(
  p_business_id uuid,
  p_roles text[]
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select coalesce(
    (select auth.uid()) is not null
    and exists (
      select 1
      from public.business_members bm
      where bm.business_id = p_business_id
        and bm.user_id = (select auth.uid())
        and bm.role = any(coalesce(p_roles, array[]::text[]))
    ),
    false
  );
$function$;

revoke all on function private.has_business_role(uuid, text[]) from public, anon;
grant execute on function private.has_business_role(uuid, text[]) to authenticated;

-- Durable caller-scoped idempotency ledger for first-shop creation.
-- The request row and business are committed in the same transaction. A failed
-- call rolls both back; a repeated key with the same normalized payload returns
-- the original business. A repeated key with different data is rejected.
create table if not exists public.business_onboarding_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  request_key uuid not null,
  request_payload jsonb not null,
  business_id uuid references public.businesses(id) on delete restrict,
  created_at timestamptz not null default now(),
  completed_at timestamptz,
  constraint business_onboarding_requests_user_key_uniq unique (user_id, request_key),
  constraint business_onboarding_requests_payload_object check (
    jsonb_typeof(request_payload) = 'object'
  ),
  constraint business_onboarding_requests_completion_consistent check (
    (business_id is null and completed_at is null)
    or (business_id is not null and completed_at is not null)
  )
);

alter table public.business_onboarding_requests enable row level security;
revoke all on public.business_onboarding_requests from public, anon, authenticated;
-- No browser policies or table grants: only the SECURITY DEFINER RPC accesses it.

-- Fresh-install draft: explicitly remove the earlier six-argument prototype
-- if this review script is tested against a database that already has it.
drop function if exists public.create_business_with_owner(text, text, text, text, text, text);

-- Atomic, retry-safe first-owner onboarding. The caller cannot nominate another
-- creator, owner, business ID, role, or settings row. The request key is scoped
-- to auth.uid(); it is not an authorization credential.
create or replace function public.create_business_with_owner(
  p_request_key uuid,
  p_name text,
  p_currency_code text default 'NGN',
  p_currency_symbol text default '₦',
  p_timezone text default 'Africa/Lagos',
  p_phone text default null,
  p_address text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := (select auth.uid());
  v_business_id uuid;
  v_existing_payload jsonb;
  v_existing_business_id uuid;
  v_name text := nullif(btrim(p_name), '');
  v_currency_code text := upper(btrim(coalesce(p_currency_code, 'NGN')));
  v_currency_symbol text := nullif(btrim(coalesce(p_currency_symbol, '₦')), '');
  v_timezone text := btrim(coalesce(p_timezone, 'Africa/Lagos'));
  v_phone text := nullif(btrim(p_phone), '');
  v_address text := nullif(btrim(p_address), '');
  v_request_payload jsonb;
begin
  if v_user_id is null then
    raise exception 'Sign in is required.';
  end if;

  if p_request_key is null then
    raise exception 'A request key is required.';
  end if;

  if v_name is null or char_length(v_name) < 2 or char_length(v_name) > 120 then
    raise exception 'Shop name must contain between 2 and 120 characters.';
  end if;

  if v_currency_code !~ '^[A-Z]{3}

-- RLS is enabled on every application table. Do not FORCE RLS in this draft:
-- reviewed SECURITY DEFINER RPCs are expected to execute as their controlled
-- function owner. Verify owner/bypass behavior in a disposable project.
alter table public.profiles enable row level security;
alter table public.businesses enable row level security;
alter table public.business_members enable row level security;
alter table public.business_settings enable row level security;
alter table public.products enable row level security;
alter table public.sales enable row level security;
alter table public.sale_items enable row level security;
alter table public.expenses enable row level security;
alter table public.stock_movements enable row level security;
alter table public.audit_logs enable row level security;

-- Drop known production policy names so this script can be reviewed as a
-- replacement policy set in a disposable copy. No policy is applied here.
drop policy if exists profiles_read_self on public.profiles;
drop policy if exists profiles_update_self on public.profiles;
drop policy if exists businesses_create_self on public.businesses;
drop policy if exists businesses_read_members on public.businesses;
drop policy if exists businesses_update_managers on public.businesses;
drop policy if exists members_bootstrap_owner_or_owner_add on public.business_members;
drop policy if exists members_owner_delete on public.business_members;
drop policy if exists members_owner_update on public.business_members;
drop policy if exists members_read_self_or_managers on public.business_members;
drop policy if exists settings_delete_managers on public.business_settings;
drop policy if exists settings_insert_managers on public.business_settings;
drop policy if exists settings_read_members on public.business_settings;
drop policy if exists settings_update_managers on public.business_settings;
drop policy if exists products_delete_managers on public.products;
drop policy if exists products_insert_managers on public.products;
drop policy if exists products_read_members on public.products;
drop policy if exists products_update_managers on public.products;
drop policy if exists sales_read_members on public.sales;
drop policy if exists sale_items_read_members on public.sale_items;
drop policy if exists expenses_create_members on public.expenses;
drop policy if exists expenses_delete_managers on public.expenses;
drop policy if exists expenses_manage_managers on public.expenses;
drop policy if exists expenses_read_members on public.expenses;
drop policy if exists stock_create_managers on public.stock_movements;
drop policy if exists stock_read_members on public.stock_movements;
drop policy if exists audit_create_members on public.audit_logs;
drop policy if exists audit_read_managers on public.audit_logs;

-- Profiles: users may see/update only their own profile. Creation is by the
-- trusted Auth trigger, not direct browser INSERT.
create policy profiles_read_self on public.profiles
  for select to authenticated
  using (id = (select auth.uid()));

create policy profiles_update_self on public.profiles
  for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

-- Businesses: no direct INSERT policy. First shop creation is RPC-only.
create policy businesses_read_members on public.businesses
  for select to authenticated
  using (private.has_business_role(id, array['owner','manager','cashier']));

create policy businesses_update_managers on public.businesses
  for update to authenticated
  using (private.has_business_role(id, array['owner','manager']))
  with check (private.has_business_role(id, array['owner','manager']));

-- Membership: self and management visibility only. No direct browser INSERT,
-- UPDATE or DELETE. Add staff-management RPCs in a later, separately tested
-- migration; this prevents role escalation and accidental last-owner removal.
create policy members_read_self_or_managers on public.business_members
  for select to authenticated
  using (
    user_id = (select auth.uid())
    or private.has_business_role(business_id, array['owner','manager'])
  );

-- Settings policies are defined for the future settings UI, but no direct
-- browser table grant is proposed for the current frontend.
create policy settings_read_members on public.business_settings
  for select to authenticated
  using (private.has_business_role(business_id, array['owner','manager','cashier']));

create policy settings_insert_managers on public.business_settings
  for insert to authenticated
  with check (private.has_business_role(business_id, array['owner','manager']));

create policy settings_update_managers on public.business_settings
  for update to authenticated
  using (private.has_business_role(business_id, array['owner','manager']))
  with check (private.has_business_role(business_id, array['owner','manager']));

create policy settings_delete_managers on public.business_settings
  for delete to authenticated
  using (private.has_business_role(business_id, array['owner']));

-- Products: members read; managers/owners may archive/update. Product creation
-- and stock changes remain behind the checked save_product RPC.
create policy products_read_members on public.products
  for select to authenticated
  using (private.has_business_role(business_id, array['owner','manager','cashier']));

create policy products_update_managers on public.products
  for update to authenticated
  using (private.has_business_role(business_id, array['owner','manager']))
  with check (private.has_business_role(business_id, array['owner','manager']));

-- Sales and receipt lines: read-only table policies. Writes stay inside the
-- transactional checkout_sale/void_sale RPCs.
create policy sales_read_members on public.sales
  for select to authenticated
  using (
    private.has_business_role(business_id, array['owner','manager'])
    or (
      private.has_business_role(business_id, array['cashier'])
      and cashier_id = (select auth.uid())
    )
  );

create policy sale_items_read_members on public.sale_items
  for select to authenticated
  using (
    private.has_business_role(business_id, array['owner','manager'])
    or (
      private.has_business_role(business_id, array['cashier'])
      and exists (
        select 1
        from public.sales s
        where s.id = sale_items.sale_id
          and s.business_id = sale_items.business_id
          and s.cashier_id = (select auth.uid())
      )
    )
  );

-- Expenses: members may insert only for themselves. Managers/owners can read
-- all tenant expenses; cashiers can read only their own entries.
create policy expenses_create_members on public.expenses
  for insert to authenticated
  with check (
    recorded_by = (select auth.uid())
    and private.has_business_role(business_id, array['owner','manager','cashier'])
  );

create policy expenses_read_members on public.expenses
  for select to authenticated
  using (
    private.has_business_role(business_id, array['owner','manager'])
    or (
      private.has_business_role(business_id, array['cashier'])
      and recorded_by = (select auth.uid())
    )
  );

create policy expenses_manage_managers on public.expenses
  for update to authenticated
  using (private.has_business_role(business_id, array['owner','manager']))
  with check (private.has_business_role(business_id, array['owner','manager']));

create policy expenses_delete_managers on public.expenses
  for delete to authenticated
  using (private.has_business_role(business_id, array['owner']));

-- Stock movements: tenant reads; controlled manager inserts. The current
-- frontend has no direct grant for these operations; trusted RPCs own writes.
create policy stock_read_members on public.stock_movements
  for select to authenticated
  using (private.has_business_role(business_id, array['owner','manager','cashier']));

create policy stock_create_managers on public.stock_movements
  for insert to authenticated
  with check (private.has_business_role(business_id, array['owner','manager']));

-- Audit log: tenant members may append only their own actor ID; only managers
-- may read. No update/delete policies.
create policy audit_create_members on public.audit_logs
  for insert to authenticated
  with check (
    actor_id = (select auth.uid())
    and private.has_business_role(business_id, array['owner','manager','cashier'])
  );

create policy audit_read_managers on public.audit_logs
  for select to authenticated
  using (private.has_business_role(business_id, array['owner','manager']));

-- The separate privilege baseline must be reconciled and applied before this
-- policy set is considered usable. RLS does not remove table-level privileges.
-- Verify all SECURITY DEFINER functions have empty search_path, fully qualified
-- references, trusted ownership, and explicit EXECUTE ACLs.
--
-- Mandatory verification in a disposable project:
-- 1. anon and authenticated cannot TRUNCATE/REFERENCES/TRIGGER any app table.
-- 2. business creation RPC commits business + owner membership + settings +
--    audit row together; force failures at each insert to prove rollback.
-- 3. anonymous call denied; authenticated caller cannot create on behalf of
--    another user or supply another role/business ID.
-- 4. direct INSERT into businesses/business_members denied.
-- 5. owner/manager/cashier cross-tenant and cashier-history reads tested.
-- 6. direct sales/sale_items writes denied; checkout/void RPCs still work.
-- 7. every policy and function grant tested under actual Supabase API roles.

rollback;
 then
    raise exception 'Currency code must be a three-letter ISO-style code.';
  end if;

  if v_currency_symbol is null or char_length(v_currency_symbol) > 8 then
    raise exception 'A valid currency symbol is required.';
  end if;

  if not exists (
    select 1 from pg_catalog.pg_timezone_names z where z.name = v_timezone
  ) then
    raise exception 'Select a valid time zone.';
  end if;

  if v_phone is not null and char_length(v_phone) > 40 then
    raise exception 'Phone number is too long.';
  end if;

  if v_address is not null and char_length(v_address) > 300 then
    raise exception 'Shop address is too long.';
  end if;

  v_request_payload := jsonb_build_object(
    'name', v_name,
    'currency_code', v_currency_code,
    'currency_symbol', v_currency_symbol,
    'timezone', v_timezone,
    'phone', v_phone,
    'address', v_address
  );

  -- The unique key serializes concurrent calls for this user/request pair.
  -- A competing INSERT waits for the first transaction to commit or roll back.
  insert into public.business_onboarding_requests (
    user_id, request_key, request_payload
  )
  values (v_user_id, p_request_key, v_request_payload)
  on conflict (user_id, request_key) do nothing;

  select r.request_payload, r.business_id
    into v_existing_payload, v_existing_business_id
  from public.business_onboarding_requests r
  where r.user_id = v_user_id and r.request_key = p_request_key
  for update;

  if v_existing_payload is distinct from v_request_payload then
    raise exception 'This request key was already used with different shop details.';
  end if;

  if v_existing_business_id is not null then
    return v_existing_business_id;
  end if;

  insert into public.businesses (
    name, currency_code, currency_symbol, timezone, created_by, phone, address
  )
  values (
    v_name, v_currency_code, v_currency_symbol, v_timezone, v_user_id,
    v_phone, v_address
  )
  returning id into v_business_id;

  insert into public.business_members (business_id, user_id, role)
  values (v_business_id, v_user_id, 'owner');

  insert into public.business_settings (business_id)
  values (v_business_id);

  insert into public.audit_logs (
    business_id, actor_id, action, entity_type, entity_id, details
  )
  values (
    v_business_id, v_user_id, 'business.created', 'business', v_business_id,
    jsonb_build_object(
      'source', 'self_service_onboarding',
      'request_key', p_request_key
    )
  );

  update public.business_onboarding_requests
  set business_id = v_business_id, completed_at = pg_catalog.now()
  where user_id = v_user_id and request_key = p_request_key;

  return v_business_id;
end;
$function$;

revoke all on function public.create_business_with_owner(uuid, text, text, text, text, text, text)
  from public, anon;
grant execute on function public.create_business_with_owner(uuid, text, text, text, text, text, text)
  to authenticated;

-- RLS is enabled on every application table. Do not FORCE RLS in this draft:
-- reviewed SECURITY DEFINER RPCs are expected to execute as their controlled
-- function owner. Verify owner/bypass behavior in a disposable project.
alter table public.profiles enable row level security;
alter table public.businesses enable row level security;
alter table public.business_members enable row level security;
alter table public.business_settings enable row level security;
alter table public.products enable row level security;
alter table public.sales enable row level security;
alter table public.sale_items enable row level security;
alter table public.expenses enable row level security;
alter table public.stock_movements enable row level security;
alter table public.audit_logs enable row level security;

-- Drop known production policy names so this script can be reviewed as a
-- replacement policy set in a disposable copy. No policy is applied here.
drop policy if exists profiles_read_self on public.profiles;
drop policy if exists profiles_update_self on public.profiles;
drop policy if exists businesses_create_self on public.businesses;
drop policy if exists businesses_read_members on public.businesses;
drop policy if exists businesses_update_managers on public.businesses;
drop policy if exists members_bootstrap_owner_or_owner_add on public.business_members;
drop policy if exists members_owner_delete on public.business_members;
drop policy if exists members_owner_update on public.business_members;
drop policy if exists members_read_self_or_managers on public.business_members;
drop policy if exists settings_delete_managers on public.business_settings;
drop policy if exists settings_insert_managers on public.business_settings;
drop policy if exists settings_read_members on public.business_settings;
drop policy if exists settings_update_managers on public.business_settings;
drop policy if exists products_delete_managers on public.products;
drop policy if exists products_insert_managers on public.products;
drop policy if exists products_read_members on public.products;
drop policy if exists products_update_managers on public.products;
drop policy if exists sales_read_members on public.sales;
drop policy if exists sale_items_read_members on public.sale_items;
drop policy if exists expenses_create_members on public.expenses;
drop policy if exists expenses_delete_managers on public.expenses;
drop policy if exists expenses_manage_managers on public.expenses;
drop policy if exists expenses_read_members on public.expenses;
drop policy if exists stock_create_managers on public.stock_movements;
drop policy if exists stock_read_members on public.stock_movements;
drop policy if exists audit_create_members on public.audit_logs;
drop policy if exists audit_read_managers on public.audit_logs;

-- Profiles: users may see/update only their own profile. Creation is by the
-- trusted Auth trigger, not direct browser INSERT.
create policy profiles_read_self on public.profiles
  for select to authenticated
  using (id = (select auth.uid()));

create policy profiles_update_self on public.profiles
  for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

-- Businesses: no direct INSERT policy. First shop creation is RPC-only.
create policy businesses_read_members on public.businesses
  for select to authenticated
  using (private.has_business_role(id, array['owner','manager','cashier']));

create policy businesses_update_managers on public.businesses
  for update to authenticated
  using (private.has_business_role(id, array['owner','manager']))
  with check (private.has_business_role(id, array['owner','manager']));

-- Membership: self and management visibility only. No direct browser INSERT,
-- UPDATE or DELETE. Add staff-management RPCs in a later, separately tested
-- migration; this prevents role escalation and accidental last-owner removal.
create policy members_read_self_or_managers on public.business_members
  for select to authenticated
  using (
    user_id = (select auth.uid())
    or private.has_business_role(business_id, array['owner','manager'])
  );

-- Settings policies are defined for the future settings UI, but no direct
-- browser table grant is proposed for the current frontend.
create policy settings_read_members on public.business_settings
  for select to authenticated
  using (private.has_business_role(business_id, array['owner','manager','cashier']));

create policy settings_insert_managers on public.business_settings
  for insert to authenticated
  with check (private.has_business_role(business_id, array['owner','manager']));

create policy settings_update_managers on public.business_settings
  for update to authenticated
  using (private.has_business_role(business_id, array['owner','manager']))
  with check (private.has_business_role(business_id, array['owner','manager']));

create policy settings_delete_managers on public.business_settings
  for delete to authenticated
  using (private.has_business_role(business_id, array['owner']));

-- Products: members read; managers/owners may archive/update. Product creation
-- and stock changes remain behind the checked save_product RPC.
create policy products_read_members on public.products
  for select to authenticated
  using (private.has_business_role(business_id, array['owner','manager','cashier']));

create policy products_update_managers on public.products
  for update to authenticated
  using (private.has_business_role(business_id, array['owner','manager']))
  with check (private.has_business_role(business_id, array['owner','manager']));

-- Sales and receipt lines: read-only table policies. Writes stay inside the
-- transactional checkout_sale/void_sale RPCs.
create policy sales_read_members on public.sales
  for select to authenticated
  using (
    private.has_business_role(business_id, array['owner','manager'])
    or (
      private.has_business_role(business_id, array['cashier'])
      and cashier_id = (select auth.uid())
    )
  );

create policy sale_items_read_members on public.sale_items
  for select to authenticated
  using (
    private.has_business_role(business_id, array['owner','manager'])
    or (
      private.has_business_role(business_id, array['cashier'])
      and exists (
        select 1
        from public.sales s
        where s.id = sale_items.sale_id
          and s.business_id = sale_items.business_id
          and s.cashier_id = (select auth.uid())
      )
    )
  );

-- Expenses: members may insert only for themselves. Managers/owners can read
-- all tenant expenses; cashiers can read only their own entries.
create policy expenses_create_members on public.expenses
  for insert to authenticated
  with check (
    recorded_by = (select auth.uid())
    and private.has_business_role(business_id, array['owner','manager','cashier'])
  );

create policy expenses_read_members on public.expenses
  for select to authenticated
  using (
    private.has_business_role(business_id, array['owner','manager'])
    or (
      private.has_business_role(business_id, array['cashier'])
      and recorded_by = (select auth.uid())
    )
  );

create policy expenses_manage_managers on public.expenses
  for update to authenticated
  using (private.has_business_role(business_id, array['owner','manager']))
  with check (private.has_business_role(business_id, array['owner','manager']));

create policy expenses_delete_managers on public.expenses
  for delete to authenticated
  using (private.has_business_role(business_id, array['owner']));

-- Stock movements: tenant reads; controlled manager inserts. The current
-- frontend has no direct grant for these operations; trusted RPCs own writes.
create policy stock_read_members on public.stock_movements
  for select to authenticated
  using (private.has_business_role(business_id, array['owner','manager','cashier']));

create policy stock_create_managers on public.stock_movements
  for insert to authenticated
  with check (private.has_business_role(business_id, array['owner','manager']));

-- Audit log: tenant members may append only their own actor ID; only managers
-- may read. No update/delete policies.
create policy audit_create_members on public.audit_logs
  for insert to authenticated
  with check (
    actor_id = (select auth.uid())
    and private.has_business_role(business_id, array['owner','manager','cashier'])
  );

create policy audit_read_managers on public.audit_logs
  for select to authenticated
  using (private.has_business_role(business_id, array['owner','manager']));

-- The separate privilege baseline must be reconciled and applied before this
-- policy set is considered usable. RLS does not remove table-level privileges.
-- Verify all SECURITY DEFINER functions have empty search_path, fully qualified
-- references, trusted ownership, and explicit EXECUTE ACLs.
--
-- Mandatory verification in a disposable project:
-- 1. anon and authenticated cannot TRUNCATE/REFERENCES/TRIGGER any app table.
-- 2. business creation RPC commits business + owner membership + settings +
--    audit row together; force failures at each insert to prove rollback.
-- 3. anonymous call denied; authenticated caller cannot create on behalf of
--    another user or supply another role/business ID.
-- 4. direct INSERT into businesses/business_members denied.
-- 5. owner/manager/cashier cross-tenant and cashier-history reads tested.
-- 6. direct sales/sale_items writes denied; checkout/void RPCs still work.
-- 7. every policy and function grant tested under actual Supabase API roles.

rollback;
