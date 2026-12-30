# Reusable Kit Frontend-to-Database Permission Map

**Status:** Static source review of `index.html` on `product-kit-foundation`; not runtime-tested.  
**Captured:** 2026-12-30.  
**No database or production resources changed.**

## 1. Observed frontend operations

The current frontend uses the following direct Supabase operations:

| Operation | Table / RPC | Purpose | Required browser access |
|---|---|---|---|
| SELECT | `business_members` + embedded `businesses` | Discover the signed-in user's shops and role | SELECT on both tables |
| SELECT | `products` | Load active products | SELECT |
| SELECT | `sales` with nested `sale_items` | Load sales and receipt lines | SELECT on both |
| SELECT | `expenses` | Load recent expenses | SELECT |
| SELECT | `business_members` | Owner/manager staff list | SELECT |
| UPDATE | `businesses` | Save shop phone/address | UPDATE |
| UPDATE | `products` | Archive/deactivate product | UPDATE |
| INSERT | `expenses` | Record an expense | INSERT |
| RPC | `checkout_sale` | Complete sale transaction | EXECUTE only |
| RPC | `save_product` | Create/edit product and stock movement | EXECUTE only |
| RPC | `void_sale` | Void sale and restore stock | EXECUTE only |
| RPC | `restore_business_backup` | Owner-only restore | EXECUTE only |

The frontend does not currently directly write to `sales`, `sale_items`, `stock_movements`, `audit_logs`, `business_settings`, `profiles`, or `business_members`. It does not directly create businesses or memberships. Staff-management writes and a business-creation flow are not yet implemented in this page.

## 2. Narrow browser grant recommendation for the current page

This is the least-privilege starting point for the observed frontend, not a final grant migration:

| Table | Current page requirement | Proposed browser grant |
|---|---|---|
| profiles | No direct query; Auth trigger owns profile creation | none |
| businesses | Membership relation SELECT; update phone/address | SELECT, UPDATE |
| business_members | Membership discovery and staff list | SELECT only |
| business_settings | No direct query | none |
| products | Load products; archive by UPDATE; create/edit through RPC | SELECT, UPDATE |
| sales | Load sales | SELECT |
| sale_items | Nested receipt lines | SELECT |
| expenses | Load and insert | SELECT, INSERT |
| stock_movements | No direct query; writes performed inside trusted RPCs | none |
| audit_logs | No direct query; writes performed inside trusted RPCs | none |

Additional constraints:
- No browser role receives `TRUNCATE`, `REFERENCES`, or `TRIGGER`.
- Do not grant direct INSERT/DELETE on products while create/edit/archive behavior remains split between the RPC and archive UPDATE. Reconcile the archive path separately; an archive RPC would allow products to be UPDATE-free from the browser.
- No direct browser write on sales or sale_items.
- The current page has no direct staff add/update/remove workflow. Keep business_members browser grants SELECT-only until that workflow is implemented and separately reviewed.
- No browser grant is needed for audit_logs or stock_movements while all mutations are inside the SECURITY DEFINER business RPCs.
- Keep `business_settings` ungranted until a real frontend feature uses it.
- Businesses INSERT must be through the atomic `create_business_with_owner` RPC, not a direct client insert.

## 3. RPC-specific boundaries

The current frontend invokes four public RPCs. Their public wrappers should:
- Revoke EXECUTE from `PUBLIC` and `anon`.
- Grant EXECUTE to `authenticated` only.
- Retain explicit `auth.uid()` and role checks in the internal implementation.
- Use SECURITY INVOKER public wrappers and tightly controlled SECURITY DEFINER private implementations.
- Keep an empty search_path and fully qualified references.

The private implementations must remain the only paths for sales writes, stock movements, and audit events. Restore needs its separate hardening review and owner-only acceptance tests.

## 4. Known mismatch requiring follow-up

The product editor uses `save_product` for create/edit, but product archival currently uses a direct `products UPDATE` to set `is_active=false`. The existing RPC does not expose this field. Options:
1. Keep the direct UPDATE and grant UPDATE on products under manager/owner RLS; or
2. Extend the RPC with an explicit archive operation and remove direct browser UPDATE.

Do not change this behavior silently. The choice affects the grant matrix and must be tested.

## 5. Limitations

This is a source-level scan, not a complete runtime trace. It does not inspect every dynamically generated query, Supabase Storage access, Auth operations, browser network behavior, or other deployment entry points. Before final grants, search the entire repository for Supabase client calls and test all roles in a disposable project.

**Release status:** The narrow grant matrix is now grounded in the current page's visible calls. RLS policy SQL and runtime tests remain open.


---

## 6. Binding supersession — 2026-12-30

This addendum supersedes the older archive and wrapper assumptions above and must be read with `REUSABLE-KIT-FRONTEND-TO-API-IMPLEMENTATION-GAP-AUDIT.md`.

- Product archive is exclusively the trusted `archive_product` RPC. Remove direct `products UPDATE`, including column-level grants.
- Public business gateways use the target SECURITY DEFINER ownership model in `REUSABLE-KIT-TRUSTED-FUNCTION-AUTHORIZATION-MODEL.md`, subject to hosted disposable-project feasibility. This supersedes the earlier SECURITY INVOKER wrapper statement.
- The checkout API must accept a durable caller/business-scoped idempotency key. The current frontend sends none; this is a release blocker.
- Checkout must include approved `other` payment method.
- First-shop and additional-shop creation use `create_business_with_owner`; current page has no onboarding UI and must preserve authenticated zero-membership state.
- Backup and restore are excluded completely from Kit v1. Remove export and restore UI, handlers, function calls and references; the current browser export is not a complete backup.
- Customer-hosted frontend must not embed the production Supabase project URL/key. Load a customer-owned publishable configuration and never fall back to production.
- Browser grants remain: businesses SELECT plus approved phone/address column UPDATE; business_members SELECT; products SELECT; sales/sale_items SELECT; expenses SELECT/INSERT. No browser grants for profile/settings/stock movement/audit/onboarding ledger; no browser product UPDATE.
- Expense actor identity must be enforced server-side (`recorded_by = auth.uid()`); client-side role checks are not authorization.
- Existing sales/expense list caps (500 each) must be disclosed or replaced by pagination/aggregation before reports are represented as complete.

**Status: static source map only; no runtime tests.** The full implementation checklist and exact call inventory are in the linked frontend-to-API gap audit.
