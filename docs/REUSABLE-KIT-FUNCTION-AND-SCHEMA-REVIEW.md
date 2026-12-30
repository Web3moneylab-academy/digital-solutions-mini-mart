# Reusable Kit Function and Physical Schema Reconstruction Review

**Status:** Read-only production evidence and design review.  
**Captured:** 2026-12-30.  
**Branch:** `product-kit-foundation`.  
**No SQL in this document has been applied. Production remains unchanged.**

## 1. Exact column inventory and defaults

All ten public application tables were read through `information_schema.columns`. UUID IDs use `gen_random_uuid()` except `profiles.id`, which is the Auth user ID and has no default. All timestamps below are `timestamptz NOT NULL DEFAULT now()` unless marked nullable.

| Table | Column | Type | Null? | Default |
|---|---|---|---|---|
| profiles | id | uuid | no | — |
| profiles | full_name | text | yes | — |
| profiles | created_at, updated_at | timestamptz | no | now() |
| businesses | id | uuid | no | gen_random_uuid() |
| businesses | name | text | no | — |
| businesses | currency_code | text | no | 'NGN' |
| businesses | currency_symbol | text | no | '₦' |
| businesses | timezone | text | no | 'Africa/Lagos' |
| businesses | created_by | uuid | no | — |
| businesses | created_at, updated_at | timestamptz | no | now() |
| businesses | phone, address | text | yes | — |
| business_members | id | uuid | no | gen_random_uuid() |
| business_members | business_id, user_id | uuid | no | — |
| business_members | role | text | no | — |
| business_members | created_at | timestamptz | no | now() |
| business_members | display_name | text | yes | — |
| business_settings | id | uuid | no | gen_random_uuid() |
| business_settings | business_id | uuid | no | — |
| business_settings | low_stock_default | numeric | no | 5 |
| business_settings | receipt_footer, whatsapp_number | text | yes | — |
| business_settings | created_at, updated_at | timestamptz | no | now() |
| products | id | uuid | no | gen_random_uuid() |
| products | business_id | uuid | no | — |
| products | sku, barcode | text | yes | — |
| products | name | text | no | — |
| products | category | text | yes | — |
| products | unit | text | no | 'piece' |
| products | cost_price, selling_price, stock_qty | numeric | no | 0 |
| products | low_stock_threshold | numeric | no | 5 |
| products | is_active | boolean | no | true |
| products | created_at, updated_at | timestamptz | no | now() |
| sales | id | uuid | no | gen_random_uuid() |
| sales | business_id | uuid | no | — |
| sales | receipt_number | text | yes | — |
| sales | cashier_id | uuid | no | — |
| sales | subtotal, discount, total | numeric | no | 0 |
| sales | payment_method | text | no | — |
| sales | amount_paid, change_due | numeric | no | 0 |
| sales | status | text | no | 'completed' |
| sales | notes | text | yes | — |
| sales | sold_at, created_at | timestamptz | no | now() |
| sales | voided_at, voided_by, void_reason | timestamptz, uuid, text | yes | — |
| sale_items | id | uuid | no | gen_random_uuid() |
| sale_items | business_id, sale_id | uuid | no | — |
| sale_items | product_id | uuid | yes | — |
| sale_items | product_name | text | no | — |
| sale_items | quantity, unit_price | numeric | no | — |
| sale_items | unit_cost | numeric | no | 0 |
| sale_items | line_total | numeric | no | — |
| sale_items | created_at | timestamptz | no | now() |
| expenses | id | uuid | no | gen_random_uuid() |
| expenses | business_id | uuid | no | — |
| expenses | category, description | text | no | — |
| expenses | amount | numeric | no | — |
| expenses | payment_method | text | no | 'cash' |
| expenses | recorded_by | uuid | no | — |
| expenses | incurred_at, created_at | timestamptz | no | now() |
| stock_movements | id | uuid | no | gen_random_uuid() |
| stock_movements | business_id | uuid | no | — |
| stock_movements | product_id | uuid | yes | — |
| stock_movements | movement_type | text | no | — |
| stock_movements | quantity_change | numeric | no | — |
| stock_movements | reference_id | uuid | yes | — |
| stock_movements | note | text | yes | — |
| stock_movements | created_by | uuid | yes | — |
| stock_movements | created_at | timestamptz | no | now() |
| audit_logs | id | uuid | no | gen_random_uuid() |
| audit_logs | business_id | uuid | no | — |
| audit_logs | actor_id | uuid | yes | — |
| audit_logs | action, entity_type | text | no | — |
| audit_logs | entity_id | uuid | yes | — |
| audit_logs | details | jsonb | no | '{}' |
| audit_logs | created_at | timestamptz | no | now() |

## 2. Confirmed non-constraint indexes

| Index | Table | Definition |
|---|---|---|
| idx_audit_logs_business_created | audit_logs | (business_id, created_at DESC) |
| idx_expenses_business_incurred | expenses | (business_id, incurred_at DESC) |
| idx_products_business_active | products | (business_id, is_active) |
| idx_sale_items_sale_business | sale_items | (sale_id, business_id) |
| idx_sales_business_sold_at | sales | (business_id, sold_at DESC) |
| idx_stock_movements_business_created | stock_movements | (business_id, created_at DESC) |

Primary-key and unique indexes are documented in `REUSABLE-KIT-CATALOG-DETAILS.md`. Do not duplicate indexes already created by primary-key/unique constraints.

## 3. Required private function definitions observed

The following functions were extracted from `pg_get_functiondef`; all are SECURITY DEFINER, SQL or PL/pgSQL as shown, and have an empty search_path. The functions must be independently reviewed before any clean-install port:

- `private.can_bootstrap_owner(uuid) RETURNS boolean`: returns true when the target business exists and its `created_by` equals `auth.uid()`.
- `private.checkout_sale(uuid,jsonb,text,numeric) RETURNS uuid`: requires signed-in owner/manager/cashier membership; validates a nonempty item array and cash/POS/transfer method; locks active tenant products; checks positive quantities and available stock; computes totals server-side; creates sale and line items; deducts stock; writes stock movement and audit rows.
- `private.save_product(uuid,text,numeric,numeric,numeric,numeric,uuid) RETURNS uuid`: requires signed-in owner/manager; validates product name and numeric inputs; inserts or updates a tenant-scoped product; records opening/adjustment stock movement and audit row.
- `private.void_sale(uuid,uuid,text) RETURNS boolean`: requires signed-in owner/manager; locks a tenant-scoped completed sale; requires a reason; marks sale voided; restores stock for still-existing products; records movements and audit row.

The exact observed function source is available in the read-only catalog query result from the 2026-12-30 reconstruction session. It should not be copied directly into a release migration without the review below.

## 4. Function review findings and clean-kit changes to consider

### Checkout

- The function validates each requested line independently before inserting. If the same product appears on multiple lines, the combined quantity is ultimately protected by the nonnegative stock constraint/transaction rollback, but the user-facing failure can be improved by aggregating quantities per product before validation.
- Table constraint permits payment method `other`, but checkout RPC currently permits only `cash`, `pos`, `transfer`. Decide whether this is intentional and align UI, RPC and schema.
- Checkout calculates price and cost from the database, not client-supplied prices; preserve this server-authoritative behavior.
- Product lookup and update both scope by business ID. Preserve this tenant predicate.

### Product save

- The RPC permits owner/manager only and derives stock movement delta on the server.
- It accepts only a subset of product fields (name, cost, selling, stock, threshold, optional product ID); SKU, barcode, category, unit and active status are not handled by this RPC. Reconcile other frontend paths and decide whether this is intentional.
- It requires selling price greater than zero while the table check allows zero. Document the business rule or align constraints after product-owner approval.

### Sale void

- The function is idempotency-protected by refusing a sale whose status is not completed.
- Stock restoration is tenant-scoped and only occurs if product_id is still non-null.
- The product FK uses ON DELETE SET NULL; deleted products therefore do not regain stock on a later void, which is expected but should be stated in the audit/report behavior.
- Preserve the row lock and single transaction for sale status, stock changes, movements and audit.

### Owner bootstrap

- The helper only verifies that the signed-in user created the business. The actual one-time bootstrap transaction/policy must be tested for race conditions and prevention of a second owner claim.
- This helper is SECURITY DEFINER. Keep it in a non-exposed schema, with fixed search_path, explicit EXECUTE ACLs and only the intended policy call path.

## 5. Migration drafting gates

Before writing executable migration files:

1. Reconcile the complete column inventory and index definitions with frontend queries, writes and reports.
2. Decide whether to redesign the product reference model with composite tenant-aware FKs or keep single-column FKs plus trusted tenant checks.
3. Decide and document payment method support consistently.
4. Review RPC input validation, numeric precision, duplicate product lines, concurrent checkout, stock constraints and error messages.
5. Rebuild owner bootstrap as a transaction and test simultaneous/replayed claims.
6. Extract exact effective grants, sequence privileges, schema usage, function EXECUTE grants, PUBLIC inheritance and default ACLs in a disposable customer-like project.
7. Only then author versioned migrations and execute them in a disposable project. Do not run them against production.

**Release status:** Not ready for customer installation. This document records structural evidence and review gates, not a tested or approved schema.
