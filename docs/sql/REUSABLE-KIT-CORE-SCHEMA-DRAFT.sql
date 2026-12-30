-- DIGITAL SOLUTIONS Mini-Mart Reusable Kit
-- CORE SCHEMA DRAFT — NOT APPROVED FOR INSTALLATION
-- Reconstructed from read-only production catalog metadata on 2026-12-30.
-- This file has NOT been executed or validated in a disposable Supabase project.
-- Do not run against production. Review dependencies, grants, RLS, RPCs and frontend compatibility first.
--
-- Deliberately excluded:
--   * production business/user IDs or any customer data
--   * production backup tables, cron jobs, Vault secrets, Edge Functions and Storage buckets
--   * production grants/default ACLs and all RLS policies (separate reviewed migration required)
--   * RPC functions (separate security-reviewed migration required)
--
-- Assumptions to validate in a clean Supabase project:
--   * Supabase Auth schema and auth.users(id) exist.
--   * gen_random_uuid() is available in the PostgreSQL version.
--   * Numeric columns intentionally retain unconstrained numeric precision/scale as observed.
--
-- Important: RLS alone does not prevent TRUNCATE. Table/schema/function privileges must
-- be designed and verified separately before this schema is exposed to authenticated clients.

BEGIN;

CREATE TABLE public.profiles (
  id uuid NOT NULL,
  full_name text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT profiles_pkey PRIMARY KEY (id),
  CONSTRAINT profiles_id_fkey FOREIGN KEY (id)
    REFERENCES auth.users(id) ON DELETE CASCADE
);

CREATE TABLE public.businesses (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  name text NOT NULL,
  currency_code text NOT NULL DEFAULT 'NGN',
  currency_symbol text NOT NULL DEFAULT '₦',
  timezone text NOT NULL DEFAULT 'Africa/Lagos',
  created_by uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  phone text,
  address text,
  CONSTRAINT businesses_pkey PRIMARY KEY (id),
  CONSTRAINT businesses_created_by_fkey FOREIGN KEY (created_by)
    REFERENCES auth.users(id)
);

CREATE TABLE public.business_members (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  business_id uuid NOT NULL,
  user_id uuid NOT NULL,
  role text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  display_name text,
  CONSTRAINT business_members_pkey PRIMARY KEY (id),
  CONSTRAINT business_members_business_id_user_id_key UNIQUE (business_id, user_id),
  CONSTRAINT business_members_role_check CHECK (role IN ('owner', 'manager', 'cashier')),
  CONSTRAINT business_members_business_id_fkey FOREIGN KEY (business_id)
    REFERENCES public.businesses(id) ON DELETE CASCADE,
  CONSTRAINT business_members_user_id_fkey FOREIGN KEY (user_id)
    REFERENCES auth.users(id) ON DELETE CASCADE
);

CREATE TABLE public.business_settings (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  business_id uuid NOT NULL,
  low_stock_default numeric NOT NULL DEFAULT 5,
  receipt_footer text,
  whatsapp_number text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT business_settings_pkey PRIMARY KEY (id),
  CONSTRAINT business_settings_business_id_key UNIQUE (business_id),
  CONSTRAINT business_settings_low_stock_default_check CHECK (low_stock_default >= 0),
  CONSTRAINT business_settings_business_id_fkey FOREIGN KEY (business_id)
    REFERENCES public.businesses(id) ON DELETE CASCADE
);

CREATE TABLE public.products (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  business_id uuid NOT NULL,
  sku text,
  barcode text,
  name text NOT NULL,
  category text,
  unit text NOT NULL DEFAULT 'piece',
  cost_price numeric NOT NULL DEFAULT 0,
  selling_price numeric NOT NULL DEFAULT 0,
  stock_qty numeric NOT NULL DEFAULT 0,
  low_stock_threshold numeric NOT NULL DEFAULT 5,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT products_pkey PRIMARY KEY (id),
  CONSTRAINT products_business_id_sku_key UNIQUE (business_id, sku),
  CONSTRAINT products_business_id_barcode_key UNIQUE (business_id, barcode),
  CONSTRAINT products_cost_price_check CHECK (cost_price >= 0),
  CONSTRAINT products_selling_price_check CHECK (selling_price >= 0),
  CONSTRAINT products_stock_qty_check CHECK (stock_qty >= 0),
  CONSTRAINT products_low_stock_threshold_check CHECK (low_stock_threshold >= 0),
  CONSTRAINT products_business_id_fkey FOREIGN KEY (business_id)
    REFERENCES public.businesses(id) ON DELETE CASCADE
);

CREATE TABLE public.sales (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  business_id uuid NOT NULL,
  receipt_number text,
  cashier_id uuid NOT NULL,
  subtotal numeric NOT NULL DEFAULT 0,
  discount numeric NOT NULL DEFAULT 0,
  total numeric NOT NULL DEFAULT 0,
  payment_method text NOT NULL,
  amount_paid numeric NOT NULL DEFAULT 0,
  change_due numeric NOT NULL DEFAULT 0,
  status text NOT NULL DEFAULT 'completed',
  notes text,
  sold_at timestamptz NOT NULL DEFAULT now(),
  voided_at timestamptz,
  voided_by uuid,
  void_reason text,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT sales_pkey PRIMARY KEY (id),
  CONSTRAINT sales_id_business_id_key UNIQUE (id, business_id),
  CONSTRAINT sales_business_id_receipt_number_key UNIQUE (business_id, receipt_number),
  CONSTRAINT sales_subtotal_check CHECK (subtotal >= 0),
  CONSTRAINT sales_discount_check CHECK (discount >= 0),
  CONSTRAINT sales_total_check CHECK (total >= 0),
  CONSTRAINT sales_amount_paid_check CHECK (amount_paid >= 0),
  CONSTRAINT sales_change_due_check CHECK (change_due >= 0),
  CONSTRAINT sales_payment_method_check CHECK (payment_method IN ('cash', 'pos', 'transfer', 'other')),
  CONSTRAINT sales_status_check CHECK (status IN ('completed', 'voided')),
  CONSTRAINT sales_business_id_fkey FOREIGN KEY (business_id)
    REFERENCES public.businesses(id) ON DELETE CASCADE,
  CONSTRAINT sales_cashier_id_fkey FOREIGN KEY (cashier_id)
    REFERENCES auth.users(id),
  CONSTRAINT sales_voided_by_fkey FOREIGN KEY (voided_by)
    REFERENCES auth.users(id)
);

CREATE TABLE public.sale_items (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  business_id uuid NOT NULL,
  sale_id uuid NOT NULL,
  product_id uuid,
  product_name text NOT NULL,
  quantity numeric NOT NULL,
  unit_price numeric NOT NULL,
  unit_cost numeric NOT NULL DEFAULT 0,
  line_total numeric NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT sale_items_pkey PRIMARY KEY (id),
  CONSTRAINT sale_items_quantity_check CHECK (quantity > 0),
  CONSTRAINT sale_items_unit_price_check CHECK (unit_price >= 0),
  CONSTRAINT sale_items_unit_cost_check CHECK (unit_cost >= 0),
  CONSTRAINT sale_items_line_total_check CHECK (line_total >= 0),
  CONSTRAINT sale_items_business_id_fkey FOREIGN KEY (business_id)
    REFERENCES public.businesses(id) ON DELETE CASCADE,
  CONSTRAINT sale_items_product_id_fkey FOREIGN KEY (product_id)
    REFERENCES public.products(id) ON DELETE SET NULL,
  CONSTRAINT sale_items_sale_business_fk FOREIGN KEY (sale_id, business_id)
    REFERENCES public.sales(id, business_id) ON DELETE CASCADE
);

CREATE TABLE public.expenses (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  business_id uuid NOT NULL,
  category text NOT NULL,
  description text NOT NULL,
  amount numeric NOT NULL,
  payment_method text NOT NULL DEFAULT 'cash',
  recorded_by uuid NOT NULL,
  incurred_at timestamptz NOT NULL DEFAULT now(),
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT expenses_pkey PRIMARY KEY (id),
  CONSTRAINT expenses_amount_check CHECK (amount > 0),
  CONSTRAINT expenses_payment_method_check CHECK (payment_method IN ('cash', 'pos', 'transfer', 'other')),
  CONSTRAINT expenses_business_id_fkey FOREIGN KEY (business_id)
    REFERENCES public.businesses(id) ON DELETE CASCADE,
  CONSTRAINT expenses_recorded_by_fkey FOREIGN KEY (recorded_by)
    REFERENCES auth.users(id)
);

CREATE TABLE public.stock_movements (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  business_id uuid NOT NULL,
  product_id uuid,
  movement_type text NOT NULL,
  quantity_change numeric NOT NULL,
  reference_id uuid,
  note text,
  created_by uuid,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT stock_movements_pkey PRIMARY KEY (id),
  CONSTRAINT stock_movements_movement_type_check
    CHECK (movement_type IN ('opening', 'purchase', 'sale', 'sale_void', 'adjustment', 'return')),
  CONSTRAINT stock_movements_business_id_fkey FOREIGN KEY (business_id)
    REFERENCES public.businesses(id) ON DELETE CASCADE,
  CONSTRAINT stock_movements_product_id_fkey FOREIGN KEY (product_id)
    REFERENCES public.products(id) ON DELETE SET NULL,
  CONSTRAINT stock_movements_created_by_fkey FOREIGN KEY (created_by)
    REFERENCES auth.users(id)
);

CREATE TABLE public.audit_logs (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  business_id uuid NOT NULL,
  actor_id uuid,
  action text NOT NULL,
  entity_type text NOT NULL,
  entity_id uuid,
  details jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT audit_logs_pkey PRIMARY KEY (id),
  CONSTRAINT audit_logs_business_id_fkey FOREIGN KEY (business_id)
    REFERENCES public.businesses(id) ON DELETE CASCADE,
  CONSTRAINT audit_logs_actor_id_fkey FOREIGN KEY (actor_id)
    REFERENCES auth.users(id)
);

-- Non-constraint indexes recovered from pg_catalog.
CREATE INDEX idx_audit_logs_business_created
  ON public.audit_logs USING btree (business_id, created_at DESC);

CREATE INDEX idx_expenses_business_incurred
  ON public.expenses USING btree (business_id, incurred_at DESC);

CREATE INDEX idx_products_business_active
  ON public.products USING btree (business_id, is_active);

CREATE INDEX idx_sale_items_sale_business
  ON public.sale_items USING btree (sale_id, business_id);

CREATE INDEX idx_sales_business_sold_at
  ON public.sales USING btree (business_id, sold_at DESC);

CREATE INDEX idx_stock_movements_business_created
  ON public.stock_movements USING btree (business_id, created_at DESC);

COMMIT;

-- REVIEW CHECKLIST BEFORE PROMOTION TO A VERSIONED MIGRATION:
-- [ ] Compare every column's exact information_schema type/default/nullability against fresh Supabase.
-- [ ] Verify all constraints, names, FK actions and indexes in a disposable project.
-- [ ] Decide if product references should become tenant-scoped composite FKs.
-- [ ] Review business deletion cascade and Auth-user historical-reference behavior.
-- [ ] Reconcile payment-method and selling-price rules with the RPC/API.
-- [ ] Add reviewed updated_at triggers and Auth profile trigger in a separate migration.
-- [ ] Add helper functions, RLS policies, GRANT/REVOKE and default ACL hardening separately.
-- [ ] Test with anon, owner, manager, cashier, removed member and a second tenant.
