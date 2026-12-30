# Reusable Kit Catalog Details — Constraints, RLS and Triggers

**Status:** Read-only production catalog evidence, for clean-install reconstruction only.  
**Captured:** 2026-12-30.  
**Target branch:** `product-kit-foundation`.  
**Not executable migration SQL. Do not apply to production.**

This addendum records the exact catalog definitions recovered after the initial clean-install specification. It contains structural metadata only; no customer records, credentials, secrets or backup payloads.

## 1. Foreign keys and delete behavior

| Table | Constraint | Definition |
|---|---|---|
| audit_logs | audit_logs_actor_id_fkey | FOREIGN KEY (actor_id) REFERENCES auth.users(id) |
| audit_logs | audit_logs_business_id_fkey | FOREIGN KEY (business_id) REFERENCES businesses(id) ON DELETE CASCADE |
| business_members | business_members_business_id_fkey | FOREIGN KEY (business_id) REFERENCES businesses(id) ON DELETE CASCADE |
| business_members | business_members_user_id_fkey | FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE |
| business_settings | business_settings_business_id_fkey | FOREIGN KEY (business_id) REFERENCES businesses(id) ON DELETE CASCADE |
| businesses | businesses_created_by_fkey | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| expenses | expenses_business_id_fkey | FOREIGN KEY (business_id) REFERENCES businesses(id) ON DELETE CASCADE |
| expenses | expenses_recorded_by_fkey | FOREIGN KEY (recorded_by) REFERENCES auth.users(id) |
| products | products_business_id_fkey | FOREIGN KEY (business_id) REFERENCES businesses(id) ON DELETE CASCADE |
| profiles | profiles_id_fkey | FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE |
| sale_items | sale_items_business_id_fkey | FOREIGN KEY (business_id) REFERENCES businesses(id) ON DELETE CASCADE |
| sale_items | sale_items_product_id_fkey | FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE SET NULL |
| sale_items | sale_items_sale_business_fk | FOREIGN KEY (sale_id, business_id) REFERENCES sales(id, business_id) ON DELETE CASCADE |
| sales | sales_business_id_fkey | FOREIGN KEY (business_id) REFERENCES businesses(id) ON DELETE CASCADE |
| sales | sales_cashier_id_fkey | FOREIGN KEY (cashier_id) REFERENCES auth.users(id) |
| sales | sales_voided_by_fkey | FOREIGN KEY (voided_by) REFERENCES auth.users(id) |
| stock_movements | stock_movements_business_id_fkey | FOREIGN KEY (business_id) REFERENCES businesses(id) ON DELETE CASCADE |
| stock_movements | stock_movements_created_by_fkey | FOREIGN KEY (created_by) REFERENCES auth.users(id) |
| stock_movements | stock_movements_product_id_fkey | FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE SET NULL |

No explicit ON UPDATE action appeared in these definitions; PostgreSQL default NO ACTION applies. Actor references on historical records do not cascade on Auth-user deletion. Product deletion sets optional product references to NULL. Business deletion cascades through business-owned data; this destructive lifecycle must be reviewed and explicitly documented for the customer-hosted kit.

## 2. Unique, primary-key and check constraints

| Table | Constraint | Definition |
|---|---|---|
| audit_logs | audit_logs_pkey | PRIMARY KEY (id) |
| business_members | business_members_pkey | PRIMARY KEY (id) |
| business_members | business_members_business_id_user_id_key | UNIQUE (business_id, user_id) |
| business_members | business_members_role_check | CHECK (role IN ('owner','manager','cashier')) |
| business_settings | business_settings_pkey | PRIMARY KEY (id) |
| business_settings | business_settings_business_id_key | UNIQUE (business_id) |
| business_settings | business_settings_low_stock_default_check | CHECK (low_stock_default >= 0) |
| businesses | businesses_pkey | PRIMARY KEY (id) |
| expenses | expenses_pkey | PRIMARY KEY (id) |
| expenses | expenses_amount_check | CHECK (amount > 0) |
| expenses | expenses_payment_method_check | CHECK (payment_method IN ('cash','pos','transfer','other')) |
| products | products_pkey | PRIMARY KEY (id) |
| products | products_business_id_sku_key | UNIQUE (business_id, sku) |
| products | products_business_id_barcode_key | UNIQUE (business_id, barcode) |
| products | products_cost_price_check | CHECK (cost_price >= 0) |
| products | products_selling_price_check | CHECK (selling_price >= 0) |
| products | products_stock_qty_check | CHECK (stock_qty >= 0) |
| products | products_low_stock_threshold_check | CHECK (low_stock_threshold >= 0) |
| profiles | profiles_pkey | PRIMARY KEY (id) |
| sale_items | sale_items_pkey | PRIMARY KEY (id) |
| sale_items | sale_items_quantity_check | CHECK (quantity > 0) |
| sale_items | sale_items_unit_price_check | CHECK (unit_price >= 0) |
| sale_items | sale_items_unit_cost_check | CHECK (unit_cost >= 0) |
| sale_items | sale_items_line_total_check | CHECK (line_total >= 0) |
| sales | sales_pkey | PRIMARY KEY (id) |
| sales | sales_id_business_id_key | UNIQUE (id, business_id) |
| sales | sales_business_id_receipt_number_key | UNIQUE (business_id, receipt_number) |
| sales | sales_subtotal_check | CHECK (subtotal >= 0) |
| sales | sales_discount_check | CHECK (discount >= 0) |
| sales | sales_total_check | CHECK (total >= 0) |
| sales | sales_amount_paid_check | CHECK (amount_paid >= 0) |
| sales | sales_change_due_check | CHECK (change_due >= 0) |
| sales | sales_payment_method_check | CHECK (payment_method IN ('cash','pos','transfer','other')) |
| sales | sales_status_check | CHECK (status IN ('completed','voided')) |
| stock_movements | stock_movements_pkey | PRIMARY KEY (id) |
| stock_movements | stock_movements_movement_type_check | CHECK (movement_type IN ('opening','purchase','sale','sale_void','adjustment','return')) |

All listed constraints were validated in the inspected database. Nullable unique columns retain PostgreSQL's multiple-NULL behavior unless a future migration deliberately changes it.

## 3. Exact RLS policies

All policies below target `authenticated`. The expressions are transcribed from `pg_policies`; they are evidence, not an endorsement that current table grants are safe. `private.has_business_role` and `private.can_bootstrap_owner` must be recreated and secured before policies that call them.

| Table | Policy | Command | USING | WITH CHECK |
|---|---|---|---|---|
| audit_logs | audit_create_members | INSERT | — | actor_id = auth.uid() AND has role owner/manager/cashier |
| audit_logs | audit_read_managers | SELECT | has role owner/manager | — |
| business_members | members_bootstrap_owner_or_owner_add | INSERT | — | (user_id = auth.uid() AND role='owner' AND can_bootstrap_owner(business_id)) OR has role owner |
| business_members | members_owner_delete | DELETE | has role owner | — |
| business_members | members_owner_update | UPDATE | has role owner | has role owner |
| business_members | members_read_self_or_managers | SELECT | user_id = auth.uid() OR has role owner/manager | — |
| business_settings | settings_delete_managers | DELETE | has role owner | — |
| business_settings | settings_insert_managers | INSERT | — | has role owner/manager |
| business_settings | settings_read_members | SELECT | has role owner/manager/cashier | — |
| business_settings | settings_update_managers | UPDATE | has role owner/manager | has role owner/manager |
| businesses | businesses_create_self | INSERT | — | created_by = auth.uid() |
| businesses | businesses_read_members | SELECT | has role owner/manager/cashier for id | — |
| businesses | businesses_update_managers | UPDATE | has role owner/manager for id | has role owner/manager for id |
| expenses | expenses_create_members | INSERT | — | recorded_by = auth.uid() AND has role owner/manager/cashier |
| expenses | expenses_delete_managers | DELETE | has role owner | — |
| expenses | expenses_manage_managers | UPDATE | has role owner/manager | has role owner/manager |
| expenses | expenses_read_members | SELECT | owner/manager OR (cashier AND recorded_by = auth.uid()) | — |
| products | products_delete_managers | DELETE | has role owner/manager | — |
| products | products_insert_managers | INSERT | — | has role owner/manager |
| products | products_read_members | SELECT | has role owner/manager/cashier | — |
| products | products_update_managers | UPDATE | has role owner/manager | has role owner/manager |
| profiles | profiles_read_self | SELECT | id = auth.uid() | — |
| profiles | profiles_update_self | UPDATE | id = auth.uid() | id = auth.uid() |
| sale_items | sale_items_read_members | SELECT | owner/manager OR (cashier AND EXISTS matching sales row with same sale_id/business_id and cashier_id=auth.uid()) | — |
| sales | sales_read_members | SELECT | owner/manager OR (cashier AND cashier_id=auth.uid()) | — |
| stock_movements | stock_create_managers | INSERT | — | has role owner/manager |
| stock_movements | stock_read_members | SELECT | has role owner/manager/cashier | — |

There are no direct browser INSERT/UPDATE/DELETE policies for sales or sale_items in this policy inventory; those operations are intended to pass through transactional RPCs. Preserve that separation in the clean kit.

### Policy reconstruction requirements

- Use `TO authenticated`, not a JWT role string check.
- Use `(select auth.uid())` where appropriate for stable planner evaluation.
- Keep both `USING` and `WITH CHECK` on UPDATE policies.
- Validate that the helper functions cannot be called or abused to disclose membership information.
- Explicitly set and verify table grants separately; RLS policies do not remove dangerous table privileges such as TRUNCATE.
- Test every policy as anonymous, owner, manager, cashier, removed member, and a user belonging only to a second tenant.

## 4. Trigger inventory

| Table | Trigger | Timing | Event | Function | Enabled |
|---|---|---|---|---|---|
| public.business_settings | business_settings_set_updated_at | BEFORE | UPDATE | public.set_updated_at() | O (enabled) |
| public.businesses | businesses_set_updated_at | BEFORE | UPDATE | public.set_updated_at() | O (enabled) |
| public.products | products_set_updated_at | BEFORE | UPDATE | public.set_updated_at() | O (enabled) |
| public.profiles | profiles_set_updated_at | BEFORE | UPDATE | public.set_updated_at() | O (enabled) |
| auth.users | on_auth_user_created | AFTER | INSERT | public.handle_new_user() | O (enabled) |

Observed `handle_new_user()` is SECURITY DEFINER with an empty search_path. It inserts `profiles(id, full_name)` using the new Auth user's ID and `raw_user_meta_data.full_name`, falling back to `raw_user_meta_data.name`, and ignores duplicate profile IDs. The Auth trigger is an intentional Auth-schema integration; verify it is supported in a fresh customer project before shipping.

## 5. Security and packaging implications

1. **Tenant-aware product references:** sale_items and stock_movements product foreign keys are single-column product IDs. Checkout, stock operations, and restore must independently verify the product belongs to the same business as the parent record. Consider a future composite product key only after app query compatibility review.
2. **Deletion behavior:** business deletion cascades across tenant-owned operational records. Auth user deletion cascades membership/profile but does not automatically erase historical actor references; FK restrictions may prevent deletion when the user is referenced in business/sales/expenses/audit rows. Decide and document an account offboarding process rather than silently changing referential actions.
3. **Cashier history:** cashier SELECT policies are intentionally narrower than owner/manager. The sale_items policy must retain its join back to sales and match both sale ID and business ID.
4. **RPC-only sales writes:** direct table writes are not policy-authorized for sales and sale_items. Do not add broad insert/update grants as a shortcut.
5. **Bootstrap:** the member INSERT policy permits self-owner creation only while `can_bootstrap_owner(business_id)` confirms the business creator is the caller. The full bootstrap transaction and helper body must be reconstructed and tested before clean-install migrations are released.
6. **Grant audit remains open:** exact effective table, sequence, schema and function privileges/default ACLs still require a dedicated fresh-project review. Production grants must not be copied.

## 6. Evidence gaps still open

- Full index definitions and all column-level NOT NULL/default/type metadata should be preserved in the authoritative schema export.
- Full source bodies for private checkout/save/void functions and `private.can_bootstrap_owner` still require extraction and design review.
- Exact EXECUTE ACLs and creator-specific default privileges require fresh-project validation.
- Frontend query/write reconciliation remains a separate gate.
- Storage object and policy decisions belong to the optional customer-managed backup design, not the core schema.

**Release status:** Not install-ready. This addendum advances catalog reconstruction only. No SQL was executed and no production resource was modified.
