# RPC Body-to-Authorization Reconciliation and Implementation Gap Register

**Status:** Static design reconciliation only; not executable SQL or release approval.  
**Date:** 2026-12-30  
**Branch:** product-kit-foundation  
**Scope:** Customer-hosted Mini-Mart Kit v1. Production remains out of scope.

## 1. Executive decision

The current RPC implementation specification describes business rules, but it is not yet a complete function-body specification. Dependency documents identify intended tables and policies, yet several earlier documents still contain superseded authorization and browser-write assumptions.

**Current release status: NOT INSTALL-READY.** No database was queried or changed for this review. No SQL was executed. No merge, deployment or customer publication is authorized.

## 2. Normative decision precedence

Where older drafts conflict, use this precedence:
1. User-approved product decisions (2026-12-30).
2. Latest trusted-function authorization model and authorization dependency reconciliation.
3. Latest function/trigger/FK/policy adjacency document.
4. This gap register.
5. Older policy/grant matrix and early RPC notes, only where not contradicted above.

Older documents still describe direct browser product archive UPDATE and SECURITY INVOKER public wrappers. These are not the current target.

## 3. Required corrections to older documents

| ID | Earlier statement | Current target | Required action |
|---|---|---|---|
| DOC-01 | Public checkout/save/void wrappers are SECURITY INVOKER. | Public SECURITY DEFINER gateways owned by dedicated trusted non-login role; private implementations are not browser-executable. | Update RPC spec and policy/grant matrix. Prove nested auth.uid() context through real PostgREST JWT requests. |
| DOC-02 | Authenticated has products UPDATE(is_active) and archive is a direct browser write. | No browser UPDATE on products. Archive exclusively through archive_product gateway. | Remove column UPDATE grant and direct update route. |
| DOC-03 | Older matrix includes browser audit INSERT and future settings/stock policies. | Business writes to audit_logs, stock_movements and business_settings are trusted/server-only in v1 unless a shipped UI concretely requires otherwise. | Narrow v1 policies; mark dormant policies or omit them. |
| DOC-04 | Legacy production helper and wrapper ACL assumptions remain. | Clean Kit ACLs are defined from scratch for trusted-role gateway model. | Do not copy production ACLs. |
| DOC-05 | SECURITY DEFINER ownership is not consistently assigned. | Every SECURITY DEFINER owner is explicit, least-privileged and verified. | Assign dedicated role only after hosted disposable feasibility proof. |
| DOC-06 | Draft grants authenticated private schema USAGE/helper EXECUTE without final proof. | Only minimum privileges needed for policy evaluation; private is not PostgREST-exposed. | Prove schema/function privilege semantics and deny unintended private routine access. |

## 4. Function-by-function body checklist

This is a statement-level implementation checklist. A final body must satisfy every relevant item and be re-reviewed against actual SQL before migration authoring.

### 4.1 create_business_with_owner

**Gateway contract**
- Authenticated only; no anon/PUBLIC EXECUTE.
- Caller identity derived from auth.uid(); never accept user ID, owner ID, role or business ID from caller.
- Normalize inputs once; persist and compare canonical payload.
- Validate request key and business profile fields before writing.

**Required body sequence**
1. Capture and validate auth.uid().
2. Validate request key and normalized shop fields.
3. Build canonical JSON payload.
4. Insert (user_id, request_key, payload) into ledger with conflict-safe behavior.
5. Lock the matching ledger row.
6. Reject payload mismatch.
7. Return existing business ID for completed same-key replay.
8. Create business with created_by = auth.uid().
9. Create exactly one owner membership for that user and new business.
10. Create one business_settings row.
11. Create one audit event with actor from auth.uid().
12. Complete ledger row with business ID and timestamp.
13. Return business ID.

**Authorization dependencies**
- Ledger operations use trusted-role path scoped to authenticated subject and request key; no browser ledger grants.
- Initial business INSERT cannot require membership, because membership does not yet exist.
- Bootstrap member/settings/audit writes are allowed only to trusted role through reviewed function path.
- Bootstrap policies must not call membership helper before membership creation.

**Open issues**
- Concurrent same-key calls serialize and return same business ID.
- Injected failure at each write boundary rolls back ledger and all business rows.
- Dedicated role must not gain a general route to create arbitrary businesses or owner memberships.
- Define account deletion/ledger retention; self-service business deletion remains excluded.

### 4.2 checkout_sale

**Gateway contract**
- Authenticated owner, manager or cashier for supplied business.
- Payment methods exactly cash, pos, transfer, other.
- No direct browser writes to sales, sale_items, product stock, stock_movements or audit_logs.

**Required body sequence**
1. Capture auth.uid() and reject null.
2. Validate business ID and membership roles.
3. Reject SQL NULL, non-array and empty items JSON.
4. Validate each element is an object with valid product UUID and positive finite quantity.
5. Enforce whole/fractional quantity rule consistently with schema/UI.
6. Aggregate duplicate product IDs before stock validation.
7. Lock all matching active products in deterministic product-ID order, tenant-scoped.
8. Confirm every requested product was found, active and belongs to requested business.
9. Confirm aggregate quantity does not exceed stock.
10. Derive unit selling price and cost from locked DB rows; ignore client prices/costs.
11. Calculate totals and validate amount_paid, underpayment and rounding.
12. Generate tenant-unique receipt number safely under concurrency.
13. Insert sale, sale-item snapshots, stock deductions, stock movements and audit in one transaction.
14. Return sale ID.

**Side-effect invariants**
- Product stock update invokes products_set_updated_at.
- Sale item product references must be same-tenant; current single-column product FK does not guarantee this.
- Any failure in sale, item, stock, movement or audit writes rolls back all writes.
- Archived products cannot be checked out.
- No negative stock and no partial sale.

**Open issues**
- Decide whether checkout has a client request/idempotency key. A timeout after commit can otherwise lead to duplicate sale on retry. Treat as release blocker until API contract adds a key or explicitly accepts/documents this risk.
- Decide whether duplicate product lines are stored aggregated or preserved as separate display lines after aggregate validation.
- Freeze numeric precision, rounding, discounts and amount-paid semantics.
- Test overlapping multi-product checkouts in opposite input order and last-unit contention.

### 4.3 save_product

**Gateway contract**
- Owner/manager only.
- No direct browser product INSERT/UPDATE/DELETE.
- Selling price strictly greater than zero.
- Current UI supports only visible product fields; do not silently add unimplemented editable fields.

**Required body sequence**
1. Capture auth.uid(); validate owner/manager membership for business.
2. Validate name and numeric values; reject null, NaN/infinite and negative values.
3. Enforce selling_price > 0 at DB constraint and function.
4. Enforce whole-number stock and low-stock threshold if that remains v1 UI contract.
5. For create: insert product for supplied business.
6. For update: lock by (product_id,business_id) and reject missing/cross-tenant row.
7. Derive stock delta from old and requested stock on server.
8. Update only allowed product columns; never reassign business_id or protected identity fields.
9. Insert opening/adjustment stock movement only when required by documented stock transition.
10. Insert one audit event for create/update.
11. Return product ID.

**Open issues**
- Decide what happens when stock is unchanged (no movement).
- Decide whether SKU, barcode, category and unit remain defaults/null because current UI does not edit them.
- Product deletion must not be introduced; archive is separate.
- Product tenant integrity must be enforced in stock movements.

### 4.4 archive_product

**Gateway contract**
- Owner/manager only.
- Replaces direct browser products.update({is_active:false}).
- No browser UPDATE grant on products.

**Required body sequence**
1. Capture auth.uid(); validate owner/manager membership.
2. Lock product by (product_id,business_id).
3. Reject unknown/cross-tenant product.
4. If active, set only is_active=false.
5. Write one product_archived audit event for the transition.
6. If already inactive, return true without another audit event.
7. Return documented boolean result.

**Open issues**
- Verify it cannot archive another tenant's product by changing business argument.
- Verify archive/checkout race: checkout must not sell a product after archive has committed; locking and active-state validation define the outcome.
- Remove products UPDATE(is_active) column grants and browser update route.

### 4.5 void_sale

**Gateway contract**
- Owner/manager only.
- Sale belongs to supplied business and is completed.
- Cashier cannot void.
- Reason must be nonblank and at least three characters after trimming.

**Required body sequence**
1. Capture auth.uid(); validate owner/manager membership.
2. Lock sale by (sale_id,business_id).
3. Verify completed status and reason.
4. Read sale_items scoped to sale and business.
5. For each non-null product reference, lock and validate product belongs to same business before restoring stock.
6. Mark sale voided with database timestamp, actor auth.uid() and normalized reason.
7. Restore product stock once per applicable line/aggregated product.
8. Insert matching sale_void stock movements.
9. Insert one audit event.
10. Return true.

**Open issues**
- If product was deleted, sale_items.product_id is NULL. Define whether void skips restoration for that line and records this in audit detail.
- Validate same-tenant product reference despite single-column FK.
- Repeated/concurrent void attempts must never restore twice.
- Decide deterministic product lock order for multi-product restoration.
- Injected movement/audit failure must roll back sale status and all stock changes.

## 5. Trigger body and execution dependencies

### Auth profile trigger
- handle_new_user() is trigger-only, not an application RPC.
- Profile ID must be NEW.id, never metadata.
- Display name is display-only and uses safe fallback order.
- Duplicate profile insertion is harmless.
- Owner, security mode, RLS path and EXECUTE ACL must be explicitly decided.
- Test actual Auth signup and direct function invocation separately.
- Test whether profile insertion failure aborts Auth signup in supported environment.

### updated_at trigger
- set_updated_at() sets only NEW.updated_at using database time.
- Invoker mode preferred unless tested otherwise.
- Only profiles, businesses, business_settings and products are initial targets.
- Test it during trusted-role product updates and permitted business contact updates.
- Do not grant user-facing EXECUTE just to attach a trigger.

## 6. Consolidated authorization dependency contract

| Entry point | Role check | Required table operations | Trigger/FK dependencies |
|---|---|---|---|
| create_business_with_owner | Authenticated identity; no pre-existing membership | Ledger I/S-for-update/U; business I; member I; settings I; audit I | Auth FK, tenant cascades, ledger RESTRICT FK |
| checkout_sale | owner/manager/cashier | Products S/lock/U; sales I; sale_items I; movements I; audit I | products updated_at; sale/business composite FK; product tenant validation |
| save_product | owner/manager | Products S/lock/I/U; movements I; audit I | products updated_at; product/business FK |
| archive_product | owner/manager | Products S/lock/U; audit I | products updated_at; checkout/archive lock interaction |
| void_sale | owner/manager | Sales S/lock/U; sale_items S; products S/lock/U; movements I; audit I | products updated_at; nullable product refs; same-tenant product validation |

Legend: S=SELECT, I=INSERT, U=UPDATE. Locks are explicit row-locking SELECT operations.

For all five operations:
- Caller identity is auth.uid(), not current_user and not a caller parameter.
- Trusted function owner is not the human actor.
- Every business/table lookup is tenant-scoped.
- All multi-table writes are atomic.
- Function owner is non-login, non-table-owner and NOBYPASSRLS if hosted disposable proof validates this model.
- Trusted-role policies authorize only exact operations required; bootstrap policies are separate.
- Public gateway is the only client-executable function; private implementation is not directly executable by authenticated/anon.
- No direct browser write bypasses these operations.

## 7. Required document updates

1. Update RPC implementation spec: replace SECURITY INVOKER wrapper recommendation with trusted SECURITY DEFINER gateway design, subject to disposable proof.
2. Update policy/grant matrix: remove products UPDATE(is_active) browser grant and direct archive exception; add archive gateway; remove stale browser audit INSERT and distinguish trusted writes.
3. Update clean-install manifest: gateway/implementation migration follows proven role creation, RLS root and grants.
4. Update trusted RPC test matrix: add gateway-to-implementation auth.uid() preservation, archive/checkout race, checkout idempotency, FK tenant mismatch and Auth trigger separation.
5. Update Auth trigger spec: align owner/RLS path with selected role model; keep separate security domain.
6. Update frontend permission map after removing direct product UPDATE and restore paths and integrating archive/onboarding calls.

## 8. Proof required before SQL drafting

- Exact final SQL body for each five business RPCs reviewed against the sequence above.
- Hosted migration identity can create/assign dedicated function owner without managed-role privilege escalation.
- Dedicated owner has NOLOGIN, NOBYPASSRLS, does not own tenant tables, and has only required table/sequence/function privileges.
- RLS root membership policy is non-recursive; decide whether its visibility scope is acceptable.
- Public gateway -> private implementation -> helper preserves auth.uid() under real JWT request context.
- Function EXECUTE and schema USAGE are minimum and effective, including PUBLIC and inherited grants.
- Trusted role has every required table command and no extra command; bootstrap path is isolated.
- Auth profile trigger works with chosen owner/RLS/ACL and is not browser-callable.
- Foreign-key product tenant integrity is enforced or guarded in every write path.
- Numeric, stock, receipt and idempotency semantics are frozen.
- All acceptance cases pass in disposable customer-like Supabase project.

## 9. Safety boundary

This register is a design artifact only. It does not authorize SQL execution, Supabase role/grant/policy changes, migration creation, production tests, merge to main, deployment or customer distribution.

**Release gate: NOT INSTALL-READY.**