# Reusable Kit Business RPC Implementation Specification

**Status:** Design specification — not executable SQL.  
**Approved product decisions:** 2026-12-30.  
**Source evidence:** `REUSABLE-KIT-BUSINESS-RPC-SOURCE-RECONSTRUCTION-REVIEW.md`.  
**Branch:** `product-kit-foundation`.

## 1. Public API surface for v1

| Public RPC | Parameters | Return | Allowed caller |
|---|---|---|---|
| `checkout_sale` | `p_business_id uuid, p_items jsonb, p_payment_method text, p_amount_paid numeric DEFAULT NULL` | uuid | owner, manager, cashier |
| `save_product` | `p_business_id uuid, p_name text, p_cost_price numeric, p_selling_price numeric, p_stock_qty numeric, p_low_stock_threshold numeric, p_product_id uuid DEFAULT NULL` | uuid | owner, manager |
| `archive_product` | `p_business_id uuid, p_product_id uuid` | boolean | owner, manager |
| `void_sale` | `p_business_id uuid, p_sale_id uuid, p_reason text` | boolean | owner, manager |
| `create_business_with_owner` | approved onboarding request key + normalized shop profile fields | uuid | authenticated user creating own shop |

Public wrappers should be SECURITY INVOKER SQL functions with fixed empty search_path and fully qualified references. Internal implementations should live in non-exposed `private`, use SECURITY DEFINER only where required, set an empty search_path, fully qualify all objects, derive identity from `auth.uid()`, enforce role and tenant checks in the function body, and have narrow EXECUTE grants. Do not expose private implementation functions as PostgREST RPCs.

## 2. Checkout implementation contract

### Input validation
- Require authenticated caller and owner/manager/cashier membership for `p_business_id`.
- Require `p_items IS NOT NULL`, JSON type array, and at least one element.
- Require each element to be an object with a valid UUID `product_id` and a valid positive quantity.
- Reject null, missing, malformed, non-finite and non-positive quantities.
- Accept only `cash`, `pos`, `transfer`, `other`.
- Validate amount paid; default NULL to computed total; reject underpayment and invalid numeric values.

### Transaction algorithm
1. Parse input into a validated temporary/CTE representation.
2. Aggregate quantities by product ID so duplicate lines cannot bypass stock checks.
3. Lock all referenced active products for the supplied business in deterministic product-ID order.
4. Confirm every requested product exists, is active, and has sufficient aggregate stock.
5. Compute each line's unit price and unit cost from the locked database product row; never accept price/cost from the browser.
6. Compute totals from validated quantities and database prices.
7. Insert one completed sale with receipt number and approved payment method.
8. Insert sale-item snapshots. Preserve separate input lines only if the UI intentionally supports them; otherwise use the aggregated product lines consistently.
9. Decrement stock, add sale stock movements and insert one audit event.
10. Return sale UUID. Any error rolls back every write.

### Required invariants
- No negative stock.
- No sale without at least one valid line.
- No cross-tenant product reference.
- No client-authored price or cost.
- No partial sale/stock/audit state.
- Concurrent checkout cannot oversell.

## 3. Product save contract

- Require owner/manager membership for the supplied business.
- Require nonblank name and non-null numeric fields.
- Require cost >= 0, selling price > 0, stock >= 0, threshold >= 0.
- Align stock and threshold validation with the current UI's whole-number input behavior.
- On create, insert product for the supplied business and record opening movement when initial stock is positive.
- On update, lock the product by both product ID and business ID, compute stock delta server-side, update editable fields, and record adjustment movement only when stock changes.
- Insert audit event for create/update.
- Never trust a client-supplied business ID without membership validation.

## 4. Product archive contract

- Require owner/manager membership.
- Lock product by both product ID and business ID.
- Change only `is_active` from true to false.
- Never delete product or mutate historical sale-item snapshots.
- Insert audit event for successful transition.
- Choose idempotent behavior: if already inactive, return true without adding duplicate audit events; if product does not exist in that tenant, reject.
- Remove direct browser UPDATE on `products` after frontend calls this RPC.

## 5. Sale void contract

- Require owner/manager membership.
- Require a nonblank reason of at least three characters.
- Lock sale by both sale ID and business ID.
- Require status completed; a second/concurrent attempt must not restore stock again.
- Mark sale voided with timestamp, actor and reason.
- For each sale line whose product reference remains non-null, restore stock only where product belongs to the same business and insert matching stock movement.
- Insert audit event.
- Keep status change, stock restoration, movement and audit in one transaction.

## 6. Onboarding contract

- Use the previously reviewed `business_onboarding_requests` ledger with unique `(user_id, request_key)`.
- Derive user ID exclusively from `auth.uid()`.
- Normalize and validate shop profile fields before recording canonical payload.
- Same user/key/same payload returns the original business ID.
- Same user/key/different payload fails closed.
- Distinct request keys may create distinct shops, as approved.
- Create business, owner membership, settings, audit event and completed ledger row in one transaction.
- Browser cannot read or write the onboarding ledger directly.
- Do not add a cleanup/expiry job until replay-protection retention is separately designed.

## 7. ACL and schema requirements

- Revoke EXECUTE from PUBLIC and anon on every public wrapper before granting to authenticated.
- Revoke direct browser EXECUTE on private implementations unless a policy path explicitly requires it; prefer wrappers as the only client entry points.
- Grant schema USAGE on `private` only if the chosen policy/function execution model requires it; do not expose the schema through PostgREST.
- No browser direct INSERT/UPDATE/DELETE on sales or sale_items.
- No browser direct UPDATE on products after archive RPC integration.
- No browser DELETE on businesses.
- No browser writes to stock_movements or audit_logs; these are trusted RPC side effects.
- No backup/restore functions, objects, grants or UI in v1.

## 8. Frontend integration changes

1. Add `other` to the checkout payment selector.
2. Replace direct product archive UPDATE with `archive_product` RPC.
3. Remove restore button, restore file input/handler and restore RPC invocation from v1 frontend.
4. Add the approved first-shop onboarding UI and idempotent RPC client behavior.
5. Reconcile every remaining Supabase call against the final table grant/RLS matrix.

## 9. Required tests

Use the test matrix in `REUSABLE-KIT-BUSINESS-RPC-SOURCE-RECONSTRUCTION-REVIEW.md` and add:
- Archive audit event exactly once under repeated requests.
- Checkout duplicate-line aggregate stock validation.
- Deterministic lock order under multi-product concurrent checkouts.
- All approved payment methods from actual frontend.
- Onboarding same-key concurrency and distinct-key multi-shop behavior.
- Public wrapper execution denied to anon; private implementation direct execution denied to anon and authenticated unless an explicit internal call model requires otherwise.
- No restore UI or RPC string remains in the v1 browser bundle.

## 10. Release gate

This spec does not authorize SQL execution. Before writing versioned SQL migrations, reconcile the complete schema and triggers, RLS policies, effective grants, function ownership/default ACLs, and onboarding implementation. Then draft the migration files, perform static review, and execute only in a disposable customer-like Supabase project. No production migration, merge or deployment is authorized by this document.


---

## 11. Binding security and API-contract reconciliation — 2026-12-30

This section supersedes conflicting assumptions in earlier sections and must be read with the trusted-function authorization model, dependency-graph reconciliation, adjacency map and RPC-body authorization gap register.

### Gateway and implementation ownership

- Each public business RPC is a SECURITY DEFINER gateway owned explicitly by the dedicated trusted role, provided that exact role model passes hosted disposable-project feasibility tests.
- The trusted role must be NOLOGIN, not own tenant tables, and have NOBYPASSRLS. No BYPASSRLS or supabase_admin workaround is acceptable.
- Private implementation functions are callable only through the intended trusted call path; browser roles must not receive direct EXECUTE.
- The membership helper uses auth.uid() and a structurally non-recursive root policy on business_members. The root policy must not call the helper.
- Every trusted-role write must have a specific RLS policy; no assumed RLS bypass. Every function must have explicit owner, empty search_path, qualified object references and a documented EXECUTE ACL.
- The actual call chain must prove that auth.uid() remains the authenticated caller at each layer.

### Checkout request idempotency — release blocker

The current checkout API contract is incomplete until it accepts a caller-scoped request/idempotency key and persists the outcome atomically with the sale.

Required behavior:
1. The key is scoped to the authenticated actor and business; it is never treated as proof of authorization.
2. A unique constraint prevents two committed checkout operations for the same actor/business/key.
3. Same key + same normalized payload returns the original committed result without creating another sale, stock movement or audit event.
4. Same key + different payload is rejected as a conflict.
5. Concurrent same-key requests serialize safely and resolve to one logical sale.
6. The idempotency record and sale transaction commit or roll back together; failed attempts must not leave a false completed record.
7. A retry after a client timeout must not duplicate a sale even if the original response was lost.
8. Retention/cleanup must not reopen a duplicate-sale window; no cleanup policy is assumed until specified.

Do not freeze the public function signature or frontend contract until request-key behavior, normalized payload definition, response replay shape and storage retention are specified.

### Additional acceptance requirements

- Test archive_product racing with checkout: once archive commits, no new checkout may sell that product; if checkout obtains the product lock first, archive must serialize and produce a deterministic outcome.
- Test same-tenant product references for sale_items and stock_movements, either through composite constraints or explicit trusted-function checks.
- Test Auth signup trigger independently from browser RPC ACLs, including profile insert authorization and failure/rollback behavior.
- Test onboarding gateway ownership and bootstrap writes under the final NOBYPASSRLS policies.
- No backup/restore function, browser UI, grants or storage resources belong in Kit v1.

**Status: design only; not SQL-ready and not install-ready.**
