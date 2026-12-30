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
