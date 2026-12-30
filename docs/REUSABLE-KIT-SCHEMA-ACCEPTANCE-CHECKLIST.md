# Reusable Kit Schema Acceptance Checklist

**Status:** Documentation-only acceptance contract; not migration SQL and not installation approval.  
**Date:** 2026-12-30  
**Branch:** `product-kit-foundation`  
**Release status:** BLOCKED — schema decisions and hosted validation remain open.  
**Safety:** No SQL was executed. No Supabase project, production resource, migration, application, or customer data was changed.

## 1. Purpose and pass rule

This checklist turns the current ten-table schema draft into explicit, reviewable acceptance checks. A schema build passes only when every **required** row is verified against a fresh customer-like Supabase project and the final schema contract. A documentation checkbox is not evidence of a database pass.

Allowed outcomes:

- **PASS:** exact catalog/runtime evidence is attached.
- **FAIL:** observed behavior differs from the approved contract.
- **BLOCKED:** product/security decision or required evidence is missing.
- **N/A:** only where the row explicitly permits it and the reason is recorded.

No `CREATE TABLE IF NOT EXISTS`, silent constraint replacement, cascade cleanup, or automatic repair is accepted as a substitute for drift detection.

## 2. Authoritative source and scope

Primary draft: `docs/sql/REUSABLE-KIT-CORE-SCHEMA-DRAFT.sql`. It defines ten application tables and six secondary indexes, but is explicitly unapproved and unvalidated. The final contract must also reconcile:

- `REUSABLE-KIT-MIGRATION-BY-MIGRATION-RECONCILIATION.md`
- `REUSABLE-KIT-CLEAN-INSTALL-MIGRATION-MANIFEST.md`
- `REUSABLE-KIT-TRUSTED-FUNCTION-AUTHORIZATION-MODEL.md`
- `REUSABLE-KIT-RPC-BODY-AUTHORIZATION-GAP-REGISTER.md`
- `REUSABLE-KIT-FIRST-SHOP-ONBOARDING-CONTRACT-AND-RLS-RECONCILIATION.md`

Scope is the standalone customer-hosted Mini-Mart Kit. Exclude production tenant records, backup/restore infrastructure, Cloud provisioning/billing, production secrets, production IDs and platform-managed schemas.

## 3. Table inventory acceptance

Verify exact column name, ordinal position, PostgreSQL type, typmod/precision, nullability, default expression, generated/identity status, collation where relevant, and ownership. The following is the draft inventory, not permission to preserve unresolved types unchanged.

| Table | Required column inventory |
|---|---|
| `profiles` | `id, full_name, created_at, updated_at` |
| `businesses` | `id, name, currency_code, currency_symbol, timezone, created_by, created_at, updated_at, phone, address` |
| `business_members` | `id, business_id, user_id, role, created_at, display_name` |
| `business_settings` | `id, business_id, low_stock_default, receipt_footer, whatsapp_number, created_at, updated_at` |
| `products` | `id, business_id, sku, barcode, name, category, unit, cost_price, selling_price, stock_qty, low_stock_threshold, is_active, created_at, updated_at` |
| `sales` | `id, business_id, receipt_number, cashier_id, subtotal, discount, total, payment_method, amount_paid, change_due, status, notes, sold_at, voided_at, voided_by, void_reason, created_at` |
| `sale_items` | `id, business_id, sale_id, product_id, product_name, quantity, unit_price, unit_cost, line_total, created_at` |
| `expenses` | `id, business_id, category, description, amount, payment_method, recorded_by, incurred_at, created_at` |
| `stock_movements` | `id, business_id, product_id, movement_type, quantity_change, reference_id, note, created_by, created_at` |
| `audit_logs` | `id, business_id, actor_id, action, entity_type, entity_id, details, created_at` |

Acceptance query/evidence must compare the actual catalog against a checked-in expected manifest. Do not infer success from table existence alone.

## 4. Constraints, keys and relationship acceptance

For each table, verify exact primary key, unique constraints, check constraints, foreign-key target, column order, match type, update/delete action, validation state, and deferrability. Constraint names must be stable and unique within PostgreSQL's naming scope.

| Table | Draft constraints to verify |
|---|---|
| `profiles` | PK `id`; FK `id -> auth.users(id)`, ON DELETE CASCADE |
| `businesses` | PK `id`; FK `created_by -> auth.users(id)` (draft delete action is NO ACTION) |
| `business_members` | PK `id`; UNIQUE `(business_id,user_id)`; role in owner/manager/cashier; business FK CASCADE; Auth user FK CASCADE |
| `business_settings` | PK `id`; UNIQUE `business_id`; `low_stock_default >= 0`; business FK CASCADE |
| `products` | PK `id`; UNIQUE `(business_id,sku)`; UNIQUE `(business_id,barcode)`; cost/selling price and stock/threshold nonnegative; business FK CASCADE |
| `sales` | PK `id`; UNIQUE `(id,business_id)`; UNIQUE `(business_id,receipt_number)`; nonnegative monetary checks; payment method cash/pos/transfer/other; status completed/voided; business FK CASCADE; cashier/voider Auth FKs NO ACTION |
| `sale_items` | PK `id`; quantity positive; unit price/cost/line total nonnegative; business FK CASCADE; sale composite FK `(sale_id,business_id) -> sales(id,business_id)` CASCADE; product FK SET NULL |
| `expenses` | PK `id`; amount positive; payment method cash/pos/transfer/other; business FK CASCADE; recorder Auth FK NO ACTION |
| `stock_movements` | PK `id`; movement type allowlist; business FK CASCADE; product FK SET NULL; creator Auth FK NO ACTION |
| `audit_logs` | PK `id`; business FK CASCADE; actor Auth FK NO ACTION |

**Mandatory relationship blocker:** current `sale_items.product_id` and `stock_movements.product_id` are single-column references to `products(id)`. They do not independently prove that a referenced product belongs to the same business. Before approval, choose and test either:
1. tenant-aware composite references using a matching unique key on `products(id,business_id)`; or
2. explicit trusted-write validation that checks product and business together for every create/update path, with tests proving no bypass path exists.

The sale-to-item composite relationship is already represented in the draft and must remain intact.

## 5. Product and numeric semantics — release blockers

| Decision | Draft observation | Acceptance requirement | Status |
|---|---|---|---|
| Selling price | `numeric NOT NULL DEFAULT 0`; check `>= 0` | Enforce the approved business rule `selling_price > 0` consistently in table constraint, trusted RPC and UI | BLOCKED |
| Cost price | unconstrained `numeric`; check `>= 0` | Define supported precision/scale and rounding; verify RPC and UI use the same contract | BLOCKED |
| Stock quantity | unconstrained `numeric`; check `>= 0` | Decide whole-number vs fractional inventory; enforce exact precision and validation consistently | BLOCKED |
| Low-stock threshold | unconstrained `numeric`; check `>= 0` | Decide whole-number vs fractional threshold and supported precision | BLOCKED |
| Sale quantity | unconstrained `numeric`; check `> 0` | Decide whether fractional units are supported; ensure checkout aggregation and stock deduction use identical arithmetic | BLOCKED |
| Monetary totals | unconstrained `numeric` | Specify currency precision, rounding mode, discount semantics, tax treatment (if any), and recomputation rules | BLOCKED |
| Expense amount | unconstrained `numeric`; check `> 0` | Specify monetary precision and rounding; reject NaN/infinity where applicable | BLOCKED |
| Payment methods | table allows `other`; checkout draft has narrower accepted values | Decide whether `other` is a supported checkout method; align enum/check, RPC and UI | BLOCKED |
| Receipt number | nullable text, unique per business when non-null | Define generation, format, concurrency and collision behavior | BLOCKED |

Do not silently add a numeric typmod or convert numeric columns to integers. Such changes can round, reject, or reinterpret existing values and must be explicit product decisions.

## 6. Defaults and generated values

Verify the exact server-side defaults, including expressions and behavior:

- UUID identifiers use the supported UUID generator and are generated server-side.
- Currency defaults to NGN and symbol ₦; timezone defaults to Africa/Lagos, subject to an explicit supported-value allowlist in onboarding.
- Timestamps use server time and the agreed timezone semantics.
- `business_settings.low_stock_default` defaults to 5.
- `products.unit` defaults to piece; `cost_price`, `stock_qty` default to 0; `low_stock_threshold` defaults to 5; `is_active` defaults true.
- Sales monetary defaults and status are consistent with the checkout RPC contract.
- `audit_logs.details` defaults to an empty JSON object.
- Defaults must not make an invalid business state valid (e.g. zero selling price if selling price must be positive).

## 7. Index acceptance

Verify these six non-constraint indexes exactly, including access method, key order, sort direction, predicate, expressions, included columns and validity:

1. `idx_audit_logs_business_created`: `(business_id, created_at DESC)`
2. `idx_expenses_business_incurred`: `(business_id, incurred_at DESC)`
3. `idx_products_business_active`: `(business_id, is_active)`
4. `idx_sale_items_sale_business`: `(sale_id, business_id)`
5. `idx_sales_business_sold_at`: `(business_id, sold_at DESC)`
6. `idx_stock_movements_business_created`: `(business_id, created_at DESC)`

Also verify that required PK/UNIQUE constraints have their expected backing indexes and that no duplicate index is introduced. Additional indexes require a query-plan/performance rationale and tenant-leading key review.

## 8. Triggers and Auth integration

The core schema draft does not create triggers. Acceptance requires separate reviewed artifacts and tests for:

- Auth user insertion creates exactly one `profiles` row keyed by `NEW.id`; metadata is display-only and cannot assign business roles or membership.
- The profile trigger's owner, security mode, fixed search_path, function ACL, trigger attachment and failure behavior are explicit.
- `updated_at` behavior is attached only to the approved tables: profiles, businesses, business_settings and products, unless a reviewed change says otherwise.
- Trigger functions are not callable as public browser RPCs.
- Signup failure behavior is understood and tested; no partial/duplicate profile state is possible.

## 9. Schema security and tenant-isolation acceptance

This section records required adjacent evidence; passing structural checks does not imply security approval.

- [ ] All ten application tables have RLS enabled and the final intended policies only.
- [ ] No unintended permissive policy remains; permissive policies combine with OR.
- [ ] Tenant membership root policy does not call the membership helper recursively.
- [ ] Trusted function owner is NOLOGIN, NOBYPASSRLS, not a table/schema owner and not assumable by browser roles.
- [ ] Trusted role policies are table- and command-specific, with no blanket access.
- [ ] Every trusted operation derives the human actor from `auth.uid()`, validates tenant membership/role, and checks all cross-tenant references.
- [ ] Browser table grants match the shipped UI exactly; no direct browser product mutation if save/archive RPCs own that behavior.
- [ ] Effective ACL checks include PUBLIC and inherited memberships, column-level grants, sequences, schemas and function EXECUTE.
- [ ] No browser role has TRUNCATE, REFERENCES or TRIGGER on application tables.
- [ ] `private` is not exposed through PostgREST; schema USAGE and helper EXECUTE are minimized and tested.
- [ ] SECURITY DEFINER functions use fixed safe search paths, fully qualified references and exact owner/EXECUTE grants.

## 10. Required catalog evidence and automated comparison

The migration test harness must export machine-readable expected and actual records for:

1. Tables and columns: `pg_class`, `pg_attribute`, `format_type`, `pg_attrdef`, `information_schema.columns`.
2. Constraints: `pg_constraint`, `pg_get_constraintdef`, validation and deferrability fields.
3. Indexes: `pg_index`, `pg_class`, `pg_get_indexdef`, validity/readiness.
4. Sequences/identity: ownership dependency and effective USAGE/SELECT/UPDATE privileges.
5. Triggers: `pg_trigger`, trigger function OID/owner, enabled state and definition.
6. RLS: `relrowsecurity`, `relforcerowsecurity`, `pg_policy`, exact roles/commands/USING/WITH CHECK expressions.
7. ACLs: object ACL plus effective `has_*_privilege` checks for anon, authenticated, trusted role and migration executor.
8. Functions: identity arguments, return type, owner, `prosecdef`, volatility, `proconfig`, definition hash and effective EXECUTE rights.

The comparator must fail closed:
- missing or unexpected application object => FAIL;
- type/default/nullability/constraint/index/policy/owner/ACL mismatch => FAIL;
- unrecognized existing object or migration history => BLOCKED for manual review;
- invalid or not-ready index => FAIL;
- any schema drift not explicitly covered by a reviewed forward migration => BLOCKED;
- never auto-drop or cascade unknown objects.

## 11. Required behavioral tests

A clean-install test is incomplete until it also proves:

- Auth signup and profile creation; timestamp update behavior.
- Owner, manager, cashier, removed member, unauthenticated user and second-tenant isolation.
- Cross-business product ID rejection in sale and stock movement writes.
- Checkout with duplicate product lines, insufficient stock, concurrent checkout and idempotent retry.
- Product save/archive constraints and exact field allowlist.
- Sale void stock restoration and audit consistency.
- Expense insertion and tenant isolation.
- Onboarding atomicity, same-key replay, changed-payload conflict, concurrent duplicate requests and injected rollback.
- No direct browser access to private ledger or implementation functions.
- No restore/backup capability unless a separate full release gate has passed.

## 12. Current disposition

**NOT READY.** This checklist is a documentation artifact, not a migration and not proof of a passing schema. Known blockers include selling-price rule mismatch, unresolved numeric semantics, same-tenant product references, payment-method alignment, trigger reconstruction, final RLS/ACL closure, and hosted clean-install validation.

Next implementation step: resolve the product/numeric/relationship decisions in the schema contract, then generate a read-only expected-catalog manifest and comparator before writing versioned migrations.

No database test, migration, production change, merge, deployment, or release was performed.
