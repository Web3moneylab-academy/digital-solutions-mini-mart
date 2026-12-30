# Reusable Kit Frontend-to-API Implementation Gap Audit

**Status:** Static source audit and implementation plan; no frontend code changed.  
**Reviewed:** 2026-12-30  
**Source:** `index.html` on `product-kit-foundation`, blob SHA `e952a655d6103d15e47bfe3b4c5a6347d9dfe3d7` (47,769 characters).  
**Scope:** Customer-hosted Mini-Mart Reusable Kit v1.  
**Safety:** No Supabase SQL, production resource, deployment, or merge operation was performed.

## 1. Executive decision

The current page is a useful production-derived UI baseline, but it is **not a customer-installable Kit frontend**. It remains hardwired to the production Supabase project, contains excluded backup/restore UI and calls, has no first-shop onboarding state, uses the obsolete direct product-archive mutation, omits the approved checkout payment method `other`, and does not send a checkout idempotency key.

Do not publish or hand this source to customers as the Kit. Keep the production `main` branch and live application unchanged. The next implementation should be a dedicated Kit frontend/configuration change on `product-kit-foundation`, only after the database API contract and migration proof are ready.

## 2. Exact observed Supabase surface

### Direct table operations

| Table | Observed call | Current purpose | Kit v1 target |
|---|---|---|---|
| `business_members` | SELECT by authenticated user; SELECT staff rows for managers/owners | Discover shop memberships and populate staff performance | Keep SELECT only; tenant membership RLS and non-recursive root path must be proven |
| `businesses` | Embedded SELECT; UPDATE `phone,address` | Shop discovery and receipt contact details | Keep SELECT; allow only explicitly approved contact-column UPDATE with row policy |
| `products` | SELECT active rows; UPDATE `is_active=false` | Sale/inventory display and archive | SELECT only; replace UPDATE with `archive_product` RPC |
| `sales` | SELECT tenant sales, ordered newest-first, limit 500 | Audit, reports, dashboard | SELECT only; tenant/role-scoped policy |
| `sale_items` | Nested SELECT through sales | Receipt and reporting lines | SELECT only; parent sale and tenant policy must be verified |
| `expenses` | SELECT latest 500; INSERT | Expense history and recording | SELECT + INSERT only; database must enforce authenticated actor equals `recorded_by` and membership in active tenant |

No direct frontend calls were found for `profiles`, `business_settings`, `stock_movements`, or `audit_logs`. Do not add browser grants or dormant browser policies for them in v1.

### RPC operations

| RPC | Current frontend behavior | Required Kit contract |
|---|---|---|
| `checkout_sale` | Sends business ID, product/quantity array, selected payment method and null amount_paid | Add required caller/business-scoped idempotency key; server derives product prices/costs and caller; support cash/pos/transfer/other |
| `save_product` | Sends business ID, name, cost, selling price, stock, threshold and optional product ID | Retain trusted owner/manager gateway; enforce positive selling price and whole-number stock/threshold consistently |
| `void_sale` | Sends business ID, sale ID and trimmed reason | Retain trusted owner/manager gateway and atomic one-time stock restoration |
| `restore_business_backup` | Called by restore file workflow | Remove entirely from v1 source and package |

The current page does not call `create_business_with_owner` or `archive_product`.

## 3. Required frontend changes — release blockers

### FE-01 — Remove production Supabase coupling

Current source embeds the production Supabase URL and publishable key directly in `index.html`. The URL identifies the live project; the publishable key is a browser key, not a secret, but it is still the production project's key.

Required change:
- Read URL and publishable key from a documented customer-owned install configuration (for example, a separately supplied `config.js` or generated config file).
- Ship a clearly named non-secret placeholder/example configuration, not the live production URL/key.
- Validate configuration before creating the Supabase client and show a clear setup error if absent/invalid.
- Never include service-role keys, database passwords, backup secrets or other privileged credentials in browser assets.
- No silent fallback to DIGITAL SOLUTIONS production.
- Document customer project URL/key retrieval and the exact file they must edit.

Acceptance: repository-wide Kit asset scan finds no production project URL/key and no privileged credential; a fresh customer config connects only to the customer's project.

### FE-02 — Remove backup and restore from Kit v1

Remove all of the following:
- `Reports & Backup` label (rename to `Reports`);
- Export cloud backup button and hidden file input;
- restore button and file handler;
- `backup()` browser JSON export function;
- `restoreBackupFile()` and all references to `restore_business_backup`;
- restore visibility logic in initial boot and shop switching;
- event listeners and backup/restore status messages;
- documentation suggesting backup is part of the v1 browser workflow.

Reason: user-approved v1 scope excludes backup/restore, including UI, functions, grants and resources. The existing browser export is also incomplete: it serializes only currently loaded data, while product loading is active-only and sales/expenses are each capped at 500. It must not be presented as a complete backup.

Acceptance: source/build scan finds no backup/restore UI, function, RPC name, backup configuration or misleading export control.

### FE-03 — Replace direct product archive with trusted RPC

Current `deactivateProduct(id)` directly updates `products.is_active`.

Required change:
- Call `sb.rpc('archive_product', {p_business_id, p_product_id})` using the final frozen signature.
- Keep confirmation UX, disable the relevant action during the request, handle errors, refresh inventory.
- Do not grant browser UPDATE on `products`, including column-level UPDATE.
- Server enforces current owner/manager role, tenant scope, lock/race behavior, idempotency and one audit event.
- Ensure archived products cannot be newly checked out; archive/checkout locking contract must be tested.

Acceptance: static scan finds no direct products UPDATE; role, cross-tenant, repeated archive and archive-vs-checkout tests pass.

### FE-04 — Add checkout payment method `other`

The checkout selector currently offers cash, POS and bank transfer only. Expense selector already includes `other`.

Required change: add `<option value="other">Other</option>` to checkout. Keep UI, RPC allowlist and database constraint aligned.

Acceptance: all four approved methods pass end-to-end; invalid values fail server-side.

### FE-05 — Add checkout idempotency client contract

Current checkout sends no request key. A timeout/retry can create a duplicate sale if the first request committed but its response was lost.

Required change:
- Generate a sufficiently random request key once per logical cart submission.
- Send it as a required RPC argument (final parameter name/signature still to be frozen).
- Preserve the same key and normalized cart/payment payload after an ambiguous network/timeout outcome; do not generate a fresh key on retry.
- Clear the key only after a definitive completed result or a definitive server rejection that is safe to retry under a new key.
- Disable repeat submission while the same request is in flight; restore UI state in `finally`.
- Server stores actor/business/key/payload/result atomically with the sale. Same key + same payload replays original result; same key + different payload conflicts.
- Do not rely on browser localStorage as authorization or the only durable idempotency store.

Acceptance: retry-after-lost-response and concurrent same-key tests create one logical sale, one stock decrement and one audit/movement set.

### FE-06 — Implement first-shop onboarding view

Current login text explicitly says the page does not create accounts; `performBoot()` throws when no valid membership exists, and login handling returns to the login view. There is no shop-creation view or call to `create_business_with_owner`.

Required change:
- Preserve authenticated session when membership query succeeds with zero memberships.
- Distinguish zero memberships from membership-query/network/authorization errors.
- Show a dedicated first-shop setup view only after a successful zero-membership result.
- Collect shop name; phone/address optional; defaults NGN/₦ and Africa/Lagos only as accepted by final RPC.
- Call only the authenticated onboarding RPC; never direct-insert business, membership or settings.
- Use a fresh per-attempt request key, retain it for ambiguous retry, and allow distinct keys for additional shops.
- After success, re-query membership; only select the new shop after it appears in trusted membership results.
- Keep sign-out and refresh/retry paths.
- Never trust client-supplied creator, owner, role, business ID or subscription fields.

Acceptance: first shop, second shop with distinct key, same-key replay, payload mismatch, concurrent calls, rollback and zero-membership error-state tests pass.

### FE-07 — Align configuration and UI language

- Rename the tab from `Reports & Backup` to `Reports`.
- Replace production-centric wording such as `Cloud sync enabled` with neutral customer-install wording or a truthful configured deployment label.
- Add an installation/configuration error state without leaking credentials.
- Keep invited-staff password setup only if the customer install process documents how staff invitations are provisioned. This page currently supports accepting an invite and setting a password; it does not implement staff invitation creation or role management.
- Do not add staff-management writes in v1 without a separate API, permission matrix and tests.

## 4. Existing frontend behavior to preserve

- Email/password sign-in and Supabase Auth session handling.
- Invited-staff password setup flow, subject to the documented invitation provisioning path.
- Multi-shop membership selector. Its saved localStorage shop ID is currently checked against freshly fetched memberships before use; preserve this validation.
- Owner/manager-only UI visibility for product and shop-contact forms. This is UX only; database/RPC authorization remains authoritative.
- Active product search/cart, sales history, expense recording, reports, CSV export, receipt display and staff performance.
- Contact settings update only phone/address; the database grant must be column-scoped and row policy restricted.
- No direct sales/sale_items writes; checkout and void remain transactional RPCs.

## 5. Additional data and correctness constraints

1. The page loads at most 500 sales and 500 expenses, while reports operate only on loaded records. Either retain a clearly disclosed report window/limit or implement reliable pagination/aggregation before claiming complete historical reports.
2. Products are loaded active-only. This is suitable for sale selection but means archived products are not currently available for editing/reactivation in the same view. Decide whether a separate archived-products view belongs in v1; do not silently grant extra write permissions.
3. Expense INSERT currently sends `recorded_by:user.id`. The trusted database boundary must verify it equals `auth.uid()`; ideally the API derives actor identity rather than trusting the browser payload.
4. Client-side `canManage()` only hides controls. Every privileged action must independently check current database membership/role inside its trusted RPC or RLS policy.
5. UI disables on submit but asynchronous failures must restore controls with `finally`, particularly checkout and product save.
6. Nested sale-item visibility must be tested for owner, manager and cashier; a parent sales SELECT policy does not automatically prove the nested relationship query returns the intended rows.

## 6. Target frontend API contract

| Feature | Browser API |
|---|---|
| Shop discovery | SELECT `business_members` + embedded `businesses` |
| Shop contact update | UPDATE `businesses(phone,address)` only |
| Product list | SELECT `products` |
| Product create/edit | RPC `save_product` |
| Product archive | RPC `archive_product` |
| Checkout | RPC `checkout_sale` with stable idempotency key |
| Sale void | RPC `void_sale` |
| Sales/receipt history | SELECT `sales` + `sale_items` |
| Expense history | SELECT `expenses` |
| Expense creation | INSERT `expenses`, actor enforced by database |
| Staff roster | SELECT `business_members` only |
| First shop / additional shop | RPC `create_business_with_owner` with per-user distinct request keys |
| Backup/restore | Not present in v1 |

## 7. Recommended implementation order

1. Freeze the RPC signatures and response/replay shapes, especially checkout idempotency and onboarding.
2. Complete schema/RLS/grant/function ownership and disposable hosted-role proof. Do not build the client around unproven signatures.
3. Add customer-owned runtime Supabase configuration and remove production coupling.
4. Remove backup/restore completely.
5. Replace archive UPDATE with the trusted RPC and add checkout `other`.
6. Implement onboarding zero-membership state and stable request-key handling.
7. Implement checkout idempotency and robust in-flight/error state.
8. Run static scans for forbidden project IDs, privileged keys, backup/restore, direct product UPDATE and direct sales writes.
9. Run browser integration tests against a disposable customer-like project for owner, manager, cashier, unrelated user and anon.
10. Only after all tests and customer installation docs pass, consider a separately approved Kit release. No merge/deploy follows automatically.

## 8. Release gate

**NOT CUSTOMER-INSTALLABLE / NOT RELEASE-READY.** This audit is based on static source inspection only. No browser tests or disposable Supabase integration tests were run. No code, database, Auth, Storage, Edge Function, production resource, deployment or merge was changed by this audit.
