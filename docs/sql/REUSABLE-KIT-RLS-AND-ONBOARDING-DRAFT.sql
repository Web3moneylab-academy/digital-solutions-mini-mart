-- DIGITAL SOLUTIONS Mini-Mart Reusable Kit
-- RLS + first-owner onboarding review draft.
-- STATUS: REVIEW ONLY. NOT APPROVED FOR EXECUTION.
-- NEVER run against production. Disposable Supabase validation is mandatory.
--
-- This is a deliberately rolled-back review script, not a customer migration.
-- It assumes the ten core application tables and their columns already exist.
-- The companion permission reconciliation and migration-owner decision docs
-- are normative. Grants/default ACLs are separate and must be audited.
--
-- IMPORTANT: The onboarding function is SECURITY DEFINER. Its owner, ACL,
-- search_path, references, and RLS-bypass behavior must be proven on a
-- disposable project before any executable migration is prepared.

begin;

create schema if not exists private;
revoke all on schema private from public, anon;
-- RLS policy expressions call this narrow helper. Do not expose private via
-- PostgREST. Verify this schema USAGE + function EXECUTE arrangement on staging.
grant usage on schema private to authenticated;

-- The helper returns only a membership boolean. It must be owned by a trusted
-- migration owner and must never accept a caller-supplied user ID.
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
      from public.business_members as bm
      where bm.business_id = p_business_id
        and bm.user_id = (select auth.uid())
        and bm.role = any(coalesce(p_roles, array[]::text[]))
    ),
    false
  );
$function$;

revoke all on function private.has_business_role(uuid, text[]) from public, anon;
grant execute on function private.has_business_role(uuid, text[]) to authenticated;

-- Private idempotency ledger: no browser table grants and no browser policies.
create table if not exists public.business_onboarding_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  request_key uuid not null,
  request_payload jsonb not null,
  business_id uuid references public.businesses(id) on delete restrict,
  created_at timestamptz not null default now(),
  completed_at timestamptz,
  constraint business_onboarding_requests_user_key_uniq
    unique (user_id, request_key),
  constraint business_onboarding_requests_payload_object
    check (jsonb_typeof(request_payload) = 'object'),
  constraint business_onboarding_requests_completion_consistent
    check (
      (business_id is null and completed_at is null)
      or (business_id is not null and completed_at is not null)
    )
);

alter table public.business_onboarding_requests enable row level security;
revoke all on public.business_onboarding_requests from public, anon, authenticated;

-- Atomic first-shop onboarding. User identity is always derived from auth.uid().
-- The request key is scoped to that user and cannot authorize another account.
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
  if v_currency_code !~ '^[A-Z]{3}$' then
    raise exception 'Currency code must be a three-letter ISO-style code.';
  end if;
  if v_currency_symbol is null or char_length(v_currency_symbol) > 8 then
    raise exception 'A valid currency symbol is required.';
  end if;
  if not exists (
    select 1 from pg_catalog.pg_timezone_names as z where z.name = v_timezone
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

  insert into public.business_onboarding_requests (
    user_id, request_key, request_payload
  )
  values (v_user_id, p_request_key, v_request_payload)
  on conflict (user_id, request_key) do nothing;

  select r.request_payload, r.business_id
    into v_existing_payload, v_existing_business_id
  from public.business_onboarding_requests as r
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

revoke all on function public.create_business_with_owner(
  uuid, text, text, text, text, text, text
) from public, anon;
grant execute on function public.create_business_with_owner(
  uuid, text, text, text, text, text, text
) to authenticated;

-- RLS applies to all public application tables. This draft does not FORCE RLS:
-- SECURITY DEFINER function owner/bypass behavior must be tested separately.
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
alter table public.business_onboarding_requests enable row level security;

-- Remove the known legacy policies from the disposable review target.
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

-- Businesses: all current members may read their tenant. Only owners/managers
-- may update; the separate GRANT must restrict UPDATE to phone/address columns.
create policy businesses_read_members on public.businesses
  for select to authenticated
  using (private.has_business_role(id, array['owner','manager','cashier']));

create policy businesses_update_managers on public.businesses
  for update to authenticated
  using (private.has_business_role(id, array['owner','manager']))
  with check (private.has_business_role(id, array['owner','manager']));

-- Membership: user sees own membership; managers/owners see their tenant staff.
-- No browser INSERT, UPDATE, or DELETE policy exists in Kit v1.
create policy members_read_self_or_managers on public.business_members
  for select to authenticated
  using (
    user_id = (select auth.uid())
    or private.has_business_role(business_id, array['owner','manager'])
  );

-- Products are browser SELECT-only. save_product and archive_product are the
-- only approved product mutation paths; there is no products UPDATE policy.
create policy products_read_members on public.products
  for select to authenticated
  using (private.has_business_role(business_id, array['owner','manager','cashier']));

-- Sales and sale items are browser SELECT-only. All writes use trusted RPCs.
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
        from public.sales as s
        where s.id = sale_items.sale_id
          and s.business_id = sale_items.business_id
          and s.cashier_id = (select auth.uid())
      )
    )
  );

-- Expenses: owners/managers see all tenant entries; cashiers see only their own.
-- Any member may insert an expense only as themselves in their current tenant.
create policy expenses_read_members on public.expenses
  for select to authenticated
  using (
    private.has_business_role(business_id, array['owner','manager'])
    or (
      private.has_business_role(business_id, array['cashier'])
      and recorded_by = (select auth.uid())
    )
  );

create policy expenses_create_members on public.expenses
  for insert to authenticated
  with check (
    recorded_by = (select auth.uid())
    and private.has_business_role(business_id, array['owner','manager','cashier'])
  );

-- Deliberately no browser policies for profiles, business_settings,
-- stock_movements, audit_logs, or the onboarding request ledger in Kit v1.
-- Their current writes are trigger/RPC/server-only or not used by the shipped UI.

-- Required disposable-project tests:
-- 1. Effective anon/authenticated grants exactly match the migration-owner ACL
--    decision; neither role has TRUNCATE, REFERENCES, or TRIGGER.
-- 2. Browser has no direct profile/settings/member/product/sales/sale_items/
--    stock/audit/onboarding-ledger writes; products are SELECT-only.
-- 3. Business UPDATE is column-limited to phone/address and owner/manager only.
-- 4. Expenses INSERT requires auth.uid() as recorder and same-tenant membership.
-- 5. Cashier sees only own sales, sale items, and expenses; owner/manager sees
--    only their own tenant. Test a second tenant and cross-tenant identifiers.
-- 6. Onboarding anonymous call fails; authenticated caller cannot nominate a
--    different user, role, or business ID; failures roll back all bootstrap rows.
-- 7. Same user/key/payload replays the original business; changed payload fails;
--    distinct keys create distinct shops; concurrent duplicate calls are safe.
-- 8. private is not exposed through PostgREST. Policy evaluation succeeds, while
--    direct private implementation calls remain unavailable through the API.
-- 9. Inspect SECURITY DEFINER owners, search_path, fully qualified references,
--    and effective EXECUTE ACLs; no unintended PUBLIC/anon execution.
-- 10. Verify no restore/backup surface and no direct product archive UPDATE in
--     the shipped frontend before release.

rollback;
