# Reusable Kit Business RPC Source Reconstruction and Review

**Status:** Read-only source reconstruction completed; clean-Kit implementation not yet written.  
**Captured:** 2026-12-30.  
**Branch:** `product-kit-foundation`.  
**Production boundary:** The definitions below were inspected read-only. No live function, grant, trigger, table, or application resource was changed.

## 1. Authoritative production definitions inspected

The production catalog query returned the complete definitions of these functions:

| Schema | Function | Signature | Security mode | Owner | search_path |
|---|---|---|---|---|---|
| private | has_business_role | (uuid, text[]) -> boolean | DEFINER | postgres | empty |
| private | can_bootstrap_owner | (uuid) -> boolean | DEFINER | postgres | empty |
| private | checkout_sale | (uuid, jsonb, text, numeric) -> uuid | DEFINER | postgres | empty |
| private | save_product | (uuid, text, numeric, numeric, numeric, numeric, uuid) -> uuid | DEFINER | postgres | empty |
| private | void_sale | (uuid, uuid, text) -> boolean | DEFINER | postgres | empty |
| public | checkout_sale | same as private | INVOKER SQL wrapper | postgres | empty |
| public | save_product | same as private | INVOKER SQL wrapper | postgres | empty |
| public | void_sale | same as private | INVOKER SQL wrapper | postgres | empty |
| public | handle_new_user | () -> trigger | DEFINER | postgres | empty |
| public | set_updated_at | () -> trigger | INVOKER | postgres | empty |

The production catalog also contains `public.restore_business_backup(uuid,jsonb)`; it is SECURITY DEFINER. It is explicitly excluded from the first customer-hosted Kit release by the approved product decision.

### Existing function ACLs observed

- The inspected private helpers and business implementations had EXECUTE for `postgres` and `authenticated`.
- Public checkout/save/void wrappers had EXECUTE for `postgres` and `authenticated`.
- No explicit PUBLIC or anon EXECUTE entry appeared in these function ACLs.
- The restore function is outside the v1 Kit scope and must not be copied or exposed.

This is a snapshot of production ACLs, not a grant template for a clean customer project. The clean Kit must establish and verify its own function and schema privileges.

## 2. Existing business function behavior

### `private.has_business_role(p_business_id, p_roles)`

- Returns whether `auth.uid()` has a membership row for the requested business and one of the supplied roles.
- SECURITY DEFINER, STABLE, empty search_path.
- Reads `public.business_members` using fully qualified names.
- The Kit implementation must reject a null caller and should treat null/empty role arrays as no authorization.

### `private.can_bootstrap_owner(p_business_id)`

- Returns true only when the requested business exists and `businesses.created_by = auth.uid()`.
- SECURITY DEFINER, STABLE, empty search_path.
- It is a helper, not a complete onboarding transaction. The Kit must use the approved atomic `create_business_with_owner` flow instead of recreating an exposed self-claim sequence.

### `private.checkout_sale(p_business_id, p_items, p_payment_method, p_amount_paid)`

Existing behavior:
1. Requires an authenticated caller with owner, manager or cashier membership in the requested business.
2. Checks for a nonempty JSON array of sale items.
3. Accepts cash, POS and transfer only.
4. Locks each selected active product in the requested business and checks positive quantity and available stock.
5. Computes the total from database selling prices, not client-supplied prices.
6. Defaults amount paid to the total and rejects underpayment.
7. Creates a receipt, sale, sale-item snapshots, stock deductions, stock movements and an audit row in one transaction.

### `private.save_product(...)`

Existing behavior:
- Owner/manager only.
- Requires a nonblank name, nonnegative cost/stock/threshold and selling price greater than zero.
- Creates or updates a tenant-scoped product.
- Records opening or adjustment stock movement when stock changes.
- Writes a product-created or product-updated audit event.
- The existing UI uses this RPC for create/edit and has no fields for SKU, barcode, category or unit.

### `private.void_sale(p_business_id, p_sale_id, p_reason)`

Existing behavior:
- Owner/manager only; requires a reason of at least three characters.
- Locks the sale by both sale ID and business ID.
- Only completed sales can be voided.
- Marks the sale voided, restores stock for product references that still exist, records stock movements and writes an audit event.
- The sale row lock and one-transaction behavior must be preserved.

## 3. Source-level frontend reconciliation

The current `index.html` on `product-kit-foundation` was fetched and inspected. Relevant observed calls:

- Checkout invokes `checkout_sale` with `activeBusinessId`, item IDs/quantities, selected payment method and null amount paid.
- Product create/edit invokes `save_product`.
- Sale void invokes `void_sale`.
- Product archive currently performs direct `products.update({is_active:false})`, filtered by both product ID and active business ID.
- The checkout payment selector currently offers cash, POS and transfer only.
- The expense payment selector already offers cash, POS, transfer and other.
- The restore UI and `restore_business_backup` call are still present in this branch's current frontend and must be removed/disabled for v1.
- Shop selection and tenant revalidation use the authenticated user's membership list; the onboarding creation UI/RPC is not yet present in the inspected page.

The archive path must be replaced by a dedicated RPC before browser UPDATE on products is revoked. The payment selector must add `other` to match the approved policy and schema.

## 4. Findings that require correction in the clean Kit

### Checkout: approved behavior changes and robustness

1. **Payment method mismatch:** existing RPC rejects `other`, while the sales and expenses constraints allow it and the product owner approved it. V1 must accept exactly cash, pos, transfer and other.
2. **Null JSON edge case:** the existing condition uses `jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0`. When `p_items` is SQL NULL, the condition can evaluate to NULL and not enter the rejection branch. V1 must explicitly reject NULL before calling JSON array functions.
3. **Duplicate product lines:** validation checks each line separately rather than aggregating requested quantity per product. V1 should aggregate duplicate product IDs before availability validation and lock products in deterministic ID order to reduce deadlock risk.
4. **Quantity parsing:** malformed, missing, null, non-finite or non-positive quantities must fail with a controlled validation error, not an uncontrolled cast or constraint error.
5. **Price authority:** continue to ignore client-provided prices and calculate prices/cost snapshots from locked database product rows.
6. **Transaction atomicity:** sale, sale items, stock deductions, stock movements and audit record must commit or roll back together.
7. **Concurrency:** lock all affected products before stock validation and decrement; test two concurrent checkouts competing for the last units.

### Product save: approved constraints

1. Add a clean-install table constraint requiring `selling_price > 0`, matching the approved rule and existing RPC behavior.
2. RPC validation must explicitly reject null/invalid values and enforce the same price rule.
3. Keep all product lookups and writes scoped by both product ID and business ID.
4. Preserve server-derived stock deltas and movement/audit creation.
5. Match current frontend stock input behavior: whole-number stock and threshold values, unless a later product requirement explicitly introduces fractional stock units.

### Product archive: new trusted operation

Add `public.archive_product(p_business_id uuid, p_product_id uuid) RETURNS boolean` as a SECURITY INVOKER wrapper around a private SECURITY DEFINER implementation.

The private implementation must:
- Require non-null `auth.uid()`.
- Require owner or manager membership in the supplied business.
- Lock and find the product using both `p_product_id` and `p_business_id`.
- Set `is_active=false` without deleting the row or changing historical sale-item snapshots.
- Write a tenant-scoped `product_archived` audit event with the actor and product identifier.
- Be safe when the product is already inactive (choose and test a documented idempotent result).
- Have narrow EXECUTE grants; no browser UPDATE grant on `products` is needed.

### Sale void: preserve and test

- Keep owner/manager restriction, minimum reason length, sale row lock and completed-only transition.
- Ensure all updates use the supplied tenant ID.
- Ensure stock restoration and movement insertion are part of the same transaction as the status change and audit event.
- Test products deleted before void (product_id becomes NULL), duplicate lines, repeated void attempts and concurrent void attempts.

## 5. Trigger source and wiring observed

Exact trigger inventory:
- `auth.users`: AFTER INSERT `on_auth_user_created` calls `public.handle_new_user()`.
- `public.profiles`: BEFORE UPDATE `profiles_set_updated_at` calls `public.set_updated_at()`.
- `public.businesses`: BEFORE UPDATE `businesses_set_updated_at` calls `public.set_updated_at()`.
- `public.business_settings`: BEFORE UPDATE `business_settings_set_updated_at` calls `public.set_updated_at()`.
- `public.products`: BEFORE UPDATE `products_set_updated_at` calls `public.set_updated_at()`.

The profile trigger inserts `profiles(id, full_name)` from the new Auth user ID and display-name metadata, falling back from `full_name` to `name`, and ignores a duplicate profile ID. Metadata is display-only and must never be used for authorization.

The clean Kit needs to include and test these trigger functions and trigger definitions. Trigger functions should not be exposed as callable application RPCs.

## 6. Required disposable-project acceptance tests

### Authorization and tenancy
1. Anonymous callers cannot execute any business RPC.
2. Cashier can checkout but cannot save, archive or void products/sales.
3. Manager/owner can save, archive and void only within their own business.
4. A valid product or sale UUID from another tenant is rejected.
5. Removed members lose access after membership revalidation and session refresh.
6. No direct browser UPDATE is granted on products after archive RPC is wired.

### Checkout correctness
7. All four approved payment methods work.
8. NULL, non-array, empty array, malformed JSON fields, missing IDs, invalid UUIDs, null/zero/negative quantities and underpayment are rejected.
9. Duplicate product IDs are aggregated before stock validation.
10. Concurrent checkouts cannot oversell stock or produce partial records.
11. Sale price and unit cost snapshots come only from the locked product row.
12. Any injected failure rolls back sale, lines, stock, movements and audit event.

### Product, archive and void
13. Zero/negative selling price is rejected by both table constraint and RPC.
14. Invalid/null cost, stock and threshold values are rejected.
15. Archive changes only the matching tenant product, preserves historical lines, and writes one audit event.
16. Repeated archive has documented idempotent behavior.
17. Sale void restores stock once; repeated or concurrent void cannot restore twice.
18. Deleted product references do not cause cross-tenant stock restoration.

### Triggers and grants
19. Auth signup creates exactly one profile with the expected display-name fallback.
20. Updated-at triggers update only the intended timestamp.
21. Trigger functions are not executable as public application RPCs.
22. Effective table, schema and function privileges match the approved least-privilege matrix, including no browser TRUNCATE/REFERENCES/TRIGGER.

## 7. Remaining gate

The source reconstruction is now sufficiently complete to design the clean Kit implementations of checkout, product save, sale void and product archive. It is **not** sufficient to certify a release. The next work is to write a separately reviewed function/RPC design and then draft SQL only after the clean-install schema, grants, RLS, onboarding and actual migration-owner strategy have been reconciled. All execution and acceptance testing must happen in a disposable customer-like project, never in the live Mini-Mart project.

**No production SQL was executed. No production database or application resources were changed.**
