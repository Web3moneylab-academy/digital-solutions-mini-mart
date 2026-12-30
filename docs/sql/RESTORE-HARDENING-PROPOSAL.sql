-- PROPOSAL ONLY — DO NOT APPLY TO PRODUCTION.
-- Hardened restore_business_backup implementation for disposable-project testing.
-- Review schema and constraints against the target installation before use.
--
-- Preserves historical cashier/voider/expense recorder UUIDs. The existing
-- foreign keys validate that those auth.users identities still exist; active
-- business membership is intentionally NOT required because former staff may
-- appear in legitimate historical records.
--
-- Idempotency policy retained: rows that already exist in this same business
-- are skipped via ON CONFLICT DO NOTHING. Child sale_items may be added to an
-- already-existing same-business sale if missing. This behaviour requires
-- explicit acceptance testing before release.

create or replace function public.restore_business_backup(
  p_business_id uuid,
  p_backup jsonb
)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_role text;
  v_products integer := 0;
  v_sales integer := 0;
  v_items integer := 0;
  v_expenses integer := 0;
  v_added integer := 0;
  v_sale jsonb;
begin
  if auth.uid() is null then
    raise exception 'Sign in is required.';
  end if;

  select bm.role
    into v_role
    from public.business_members bm
   where bm.business_id = p_business_id
     and bm.user_id = auth.uid();

  if v_role is distinct from 'owner' then
    raise exception 'Only the business owner can restore a backup.';
  end if;

  if jsonb_typeof(p_backup) is distinct from 'object'
     or p_backup->>'business_id' is distinct from p_business_id::text then
    raise exception 'This backup does not belong to the signed-in business.';
  end if;

  if jsonb_typeof(p_backup->'products') is distinct from 'array'
     or jsonb_typeof(p_backup->'sales') is distinct from 'array'
     or jsonb_typeof(p_backup->'expenses') is distinct from 'array' then
    raise exception 'Backup file is missing required data sections.';
  end if;

  if jsonb_array_length(p_backup->'products') > 5000
     or jsonb_array_length(p_backup->'sales') > 10000
     or jsonb_array_length(p_backup->'expenses') > 10000 then
    raise exception 'Backup is larger than the supported restore limit.';
  end if;

  -- Reject malformed sale objects and malformed optional child arrays early.
  if exists (
    select 1
      from jsonb_array_elements(p_backup->'sales') as s(value)
     where jsonb_typeof(s.value) is distinct from 'object'
        or (
          s.value ? 'sale_items'
          and jsonb_typeof(s.value->'sale_items') is distinct from 'array'
        )
  ) then
    raise exception 'Backup contains an invalid sale or sale-items section.';
  end if;

  -- IDs are globally unique. Never silently treat an ID owned by another
  -- tenant as an idempotent conflict in this tenant.
  if exists (
    select 1
      from jsonb_to_recordset(p_backup->'products')
        as x(id uuid)
      join public.products p on p.id = x.id
     where p.business_id <> p_business_id
  ) then
    raise exception 'A backup product ID already belongs to another business.';
  end if;

  if exists (
    select 1
      from jsonb_to_recordset(p_backup->'sales')
        as x(id uuid)
      join public.sales s on s.id = x.id
     where s.business_id <> p_business_id
  ) then
    raise exception 'A backup sale ID already belongs to another business.';
  end if;

  if exists (
    select 1
      from jsonb_to_recordset(p_backup->'expenses')
        as x(id uuid)
      join public.expenses e on e.id = x.id
     where e.business_id <> p_business_id
  ) then
    raise exception 'A backup expense ID already belongs to another business.';
  end if;

  -- Restore products first. Same-business conflicts remain idempotent.
  insert into public.products (
    id, business_id, sku, barcode, name, category, unit,
    cost_price, selling_price, stock_qty, low_stock_threshold,
    is_active, created_at, updated_at
  )
  select
    x.id, p_business_id, x.sku, x.barcode, x.name, x.category, x.unit,
    x.cost_price, x.selling_price, x.stock_qty, x.low_stock_threshold,
    x.is_active, x.created_at, x.updated_at
  from jsonb_to_recordset(p_backup->'products') as x(
    id uuid, sku text, barcode text, name text, category text, unit text,
    cost_price numeric, selling_price numeric, stock_qty numeric,
    low_stock_threshold numeric, is_active boolean,
    created_at timestamptz, updated_at timestamptz
  )
  on conflict do nothing;

  get diagnostics v_products = row_count;

  -- Critical tenant relationship check: every non-null product reference in
  -- every restored sale item must resolve to a product in this same business.
  -- This also catches product IDs skipped by an unrelated unique-key conflict.
  for v_sale in
    select value from jsonb_array_elements(p_backup->'sales')
  loop
    if jsonb_typeof(v_sale->'sale_items') = 'array' then
      if exists (
        select 1
          from jsonb_array_elements(v_sale->'sale_items') as si(value)
         where jsonb_typeof(si.value) is distinct from 'object'
      ) then
        raise exception 'Backup contains an invalid sale item.';
      end if;

      if exists (
        select 1
          from jsonb_array_elements(v_sale->'sale_items') as si(value)
         where nullif(si.value->>'product_id', '') is not null
           and not exists (
             select 1
               from public.products p
              where p.id = (si.value->>'product_id')::uuid
                and p.business_id = p_business_id
           )
      ) then
        raise exception 'A sale item references a product that is not in this business.';
      end if;
    end if;
  end loop;

  -- Restore sales and their line items. Parent-sale existence is scoped to
  -- the target tenant; same-business duplicate sale IDs are idempotent.
  for v_sale in
    select value from jsonb_array_elements(p_backup->'sales')
  loop
    insert into public.sales (
      id, business_id, receipt_number, cashier_id, subtotal, discount, total,
      payment_method, amount_paid, change_due, status, notes, sold_at,
      voided_at, voided_by, void_reason, created_at
    )
    values (
      (v_sale->>'id')::uuid, p_business_id, v_sale->>'receipt_number',
      (v_sale->>'cashier_id')::uuid, (v_sale->>'subtotal')::numeric,
      (v_sale->>'discount')::numeric, (v_sale->>'total')::numeric,
      v_sale->>'payment_method', (v_sale->>'amount_paid')::numeric,
      (v_sale->>'change_due')::numeric, v_sale->>'status', v_sale->>'notes',
      (v_sale->>'sold_at')::timestamptz,
      nullif(v_sale->>'voided_at','')::timestamptz,
      nullif(v_sale->>'voided_by','')::uuid, v_sale->>'void_reason',
      (v_sale->>'created_at')::timestamptz
    )
    on conflict do nothing;

    get diagnostics v_added = row_count;
    v_sales := v_sales + v_added;

    if jsonb_typeof(v_sale->'sale_items') = 'array' then
      insert into public.sale_items (
        id, business_id, sale_id, product_id, product_name, quantity,
        unit_price, unit_cost, line_total, created_at
      )
      select
        x.id, p_business_id, (v_sale->>'id')::uuid, x.product_id,
        x.product_name, x.quantity, x.unit_price, x.unit_cost,
        x.line_total, x.created_at
      from jsonb_to_recordset(v_sale->'sale_items') as x(
        id uuid, product_id uuid, product_name text, quantity numeric,
        unit_price numeric, unit_cost numeric, line_total numeric,
        created_at timestamptz
      )
      where exists (
        select 1
          from public.sales s
         where s.id = (v_sale->>'id')::uuid
           and s.business_id = p_business_id
      )
      on conflict do nothing;

      get diagnostics v_added = row_count;
      v_items := v_items + v_added;
    end if;
  end loop;

  -- Foreign keys validate historical recorded_by identity existence. Do not
  -- require current membership: removed staff can remain in valid old records.
  insert into public.expenses (
    id, business_id, category, description, amount, payment_method,
    recorded_by, incurred_at, created_at
  )
  select
    x.id, p_business_id, x.category, x.description, x.amount,
    x.payment_method, x.recorded_by, x.incurred_at, x.created_at
  from jsonb_to_recordset(p_backup->'expenses') as x(
    id uuid, category text, description text, amount numeric,
    payment_method text, recorded_by uuid, incurred_at timestamptz,
    created_at timestamptz
  )
  on conflict do nothing;

  get diagnostics v_expenses = row_count;

  return jsonb_build_object(
    'products_added', v_products,
    'sales_added', v_sales,
    'sale_items_added', v_items,
    'expenses_added', v_expenses
  );
end;
$function$;

-- Do not alter EXECUTE grants as part of this proposal without first comparing
-- the target project's current function ACL and confirming the intended roles.
-- Expected production posture from the audit: authenticated only; no anon/PUBLIC.
-- Verify owner, SECURITY DEFINER, empty search_path and EXECUTE ACL after testing.
