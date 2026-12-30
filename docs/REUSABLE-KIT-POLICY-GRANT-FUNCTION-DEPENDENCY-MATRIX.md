# Reusable Kit Policy, Grant and Function Dependency Matrix

**Status:** Design reconciliation — not an executable migration or release approval.  
**Branch:** `product-kit-foundation`  
**Date:** 2026-12-30  
**Scope:** Standalone customer-hosted Mini-Mart Kit only. No production resources changed.

## 1. Authorization model

The Kit should enforce three independent layers:

1. **SQL privileges** decide whether a role can attempt an operation at all.
2. **RLS policies** decide which rows the caller can see or affect.
3. **Trusted RPC authorization** validates business role, tenant ownership and business invariants inside a transaction.

A policy is not a grant. A grant is not a tenant boundary. SECURITY DEFINER is not authorization by itself.

The matrix below uses the current frontend permission scan and the proposed Kit policy set. It is not a claim that the current drafts have passed runtime tests.

## 2. Table-level matrix

| Table | Frontend operation | Proposed browser SQL grants | Proposed RLS boundary | Trusted write path / notes |
|---|---|---|---|---|
| `profiles` | No direct query in current page | None | Self SELECT/UPDATE policy may remain dormant until profile UI is used | Auth trigger creates profile; no browser INSERT |
| `businesses` | SELECT via membership embed; UPDATE phone/address | SELECT; column UPDATE(phone,address) only | Members SELECT; owner/manager UPDATE | First business via onboarding RPC; creator/business ID never client-authored |
| `business_members` | SELECT memberships and staff list | SELECT only | Self row or owner/manager in same tenant | No browser INSERT/UPDATE/DELETE; staff RPCs deferred |
| `business_settings` | No direct query in current page | None | Proposed member SELECT; manager INSERT/UPDATE; owner DELETE | Policies are future-facing and should be clearly marked dormant until a UI and grant review exists |
| `products` | SELECT; UPDATE is_active to archive | SELECT; column UPDATE(is_active) only | Member SELECT; owner/manager UPDATE | Create/edit/stock changes through `save_product`; direct archive path is a deliberate exception |
| `sales` | SELECT | SELECT only | Owner/manager all tenant sales; cashier own sales only | Checkout and void through RPCs; no direct browser writes |
| `sale_items` | Nested SELECT with sales | SELECT only | Owner/manager tenant lines; cashier lines only where parent sale matches sale ID, business ID and caller cashier ID | Checkout/void RPCs only; retain composite FK to (sale_id,business_id) |
| `expenses` | SELECT; INSERT | SELECT, INSERT | Insert only with recorded_by=auth.uid() and active tenant role; manager/owner all tenant rows; cashier own rows; manager UPDATE, owner DELETE | The draft has update/delete policies but no corresponding browser grants; do not add grants unless UI needs them |
| `stock_movements` | No direct query | None | Proposed member SELECT and manager INSERT | Mutations only inside trusted product/checkout/void RPCs; policies are future-facing/inert under current grants |
| `audit_logs` | No direct query | None | Proposed tenant member INSERT as self; owner/manager SELECT | Writes from trusted RPCs; no browser UPDATE/DELETE |

### Required effective grant outcome

For `anon`: no application-table privileges and no application RPC EXECUTE.

For `authenticated`, current-page baseline only:
- `businesses`: SELECT; UPDATE(phone,address) columns only.
- `business_members`: SELECT.
- `products`: SELECT; UPDATE(is_active) column only.
- `sales`, `sale_items`: SELECT.
- `expenses`: SELECT, INSERT.
- `profiles`, `business_settings`, `stock_movements`, `audit_logs`: no direct table grants.
- No table receives browser TRUNCATE, REFERENCES or TRIGGER.
- No browser role gets sequence privileges unless a concrete API operation requires them.
- Do not grant table-wide UPDATE on businesses or products as a shortcut.

This baseline is intentionally narrower than the full RLS policy catalogue. Policies without a matching grant do not authorize a direct API operation.

## 3. RLS policy matrix

All proposed policies target `authenticated`. Helper calls below mean `private.has_business_role(business_id, roles)`, which must be security-reviewed and tested.

| Table | SELECT policy | INSERT policy | UPDATE policy | DELETE policy |
|---|---|---|---|---|
| profiles | Self only | None | Self only | None |
| businesses | Any member of the business | None; onboarding RPC only | Owner/manager | None |
| business_members | Self or owner/manager in tenant | None | None | None |
| business_settings | Owner/manager/cashier | Owner/manager | Owner/manager | Owner only |
| products | Owner/manager/cashier | None | Owner/manager | None |
| sales | Owner/manager; cashier only own sales | None | None | None |
| sale_items | Owner/manager; cashier only if matching parent sale belongs to caller | None | None | None |
| expenses | Owner/manager; cashier only own recorded rows | Any tenant role, recorded_by=self | Owner/manager | Owner only |
| stock_movements | Owner/manager/cashier | Owner/manager | None | None |
| audit_logs | Owner/manager | Tenant role, actor_id=self | None | None |

**Critical check:** the production policy inventory includes additional policies for business bootstrap, staff management, product insert/delete and settings/stock operations. The Kit draft deliberately removes or narrows some of these. A clean install must create only the Kit policy set; it must not leave old permissive production policies behind. PostgreSQL permissive policies combine with OR.

## 4. Function dependency and execution matrix

| Function / object | Security mode | Who may execute | Required authorization / dependency | Release treatment |
|---|---|---|---|---|
| `private.has_business_role(uuid,text[])` | SECURITY DEFINER; empty search_path | Authenticated only if required for RLS evaluation | Uses `auth.uid()`, business ID and allowlisted role comparison; fully qualified references; trusted owner | Core dependency; review direct-call information leakage and private schema exposure |
| `public.create_business_with_owner(uuid,text,text,text,text,text,text)` | SECURITY DEFINER; empty search_path | Authenticated only | Derives creator from `auth.uid()`; validates fields; writes businesses, owner membership, settings, audit and idempotency ledger atomically | Core onboarding RPC; disposable transaction/concurrency tests required |
| `public.checkout_sale(...)` wrapper | SECURITY INVOKER; empty search_path | Authenticated only | Wrapper calls controlled internal implementation; caller must be owner/manager/cashier for supplied business | Core sales RPC; exact signature must be frozen from reviewed source |
| Internal checkout implementation | SECURITY DEFINER; empty search_path | Internal call path only; do not expose unnecessarily | Owner/manager/cashier; validate every product belongs to target business; atomic sale, stock, movement and audit writes | Core; duplicate lines, concurrency and stock race tests required |
| `public.save_product(...)` wrapper | SECURITY INVOKER; empty search_path | Authenticated only | Calls controlled internal implementation | Core product RPC; exact signature must be frozen |
| Internal product-save implementation | SECURITY DEFINER; empty search_path | Internal call path only | Owner/manager; tenant-scoped product update/insert, stock movement and audit | Core; reconcile omitted SKU/barcode/category/unit/is_active fields |
| `public.void_sale(...)` wrapper | SECURITY INVOKER; empty search_path | Authenticated only | Calls controlled internal implementation | Core sales RPC; exact signature must be frozen |
| Internal sale-void implementation | SECURITY DEFINER; empty search_path | Internal call path only | Owner/manager; tenant-scoped sale and items; restore stock once; audit | Core; test repeated/concurrent void |
| `public.restore_business_backup(...)` | Current production function is SECURITY DEFINER | Owner-only in current implementation | Backup target must match authenticated owner's tenant; cross-tenant product refs need explicit validation | Exclude/disable in first Kit release until hardening and complete tests pass |
| `private.can_bootstrap_owner(...)` | Production helper; exact implementation needs review | Not required by new onboarding path | Legacy self-owner bootstrap policy must not survive into Kit | Exclude unless a later approved feature genuinely needs it |
| `public.handle_new_user()` | SECURITY DEFINER; empty search_path | Trigger invocation, not browser RPC | Auth user insert; profile ID from NEW.id; safe metadata fallback; duplicate-safe | Core Auth integration; verify trigger compatibility in fresh project |
| `public.set_updated_at()` | SECURITY INVOKER per production catalog | Trigger invocation | Updates only intended updated_at field | Core trigger helper; do not grant public EXECUTE unless required |
| `public.business_onboarding_requests` table | RLS enabled; no browser grants/policies | Accessed only within onboarding SECURITY DEFINER transaction | Unique (user_id,request_key); user_id derived from auth.uid; payload replay match | Core idempotency ledger; test no direct PostgREST access |

### Function ACL rules

- Revoke EXECUTE from PUBLIC and anon for every application function by explicit signature.
- Grant authenticated EXECUTE only to intended public API wrappers and the onboarding RPC.
- Keep internal SECURITY DEFINER implementations inaccessible to browser roles unless a verified policy dependency requires otherwise.
- If RLS calls a private helper directly, prove the minimum required schema USAGE and function EXECUTE privileges in a disposable project. Do not expose `private` through PostgREST.
- Never rely on function names or schema placement alone as access control.
- For each SECURITY DEFINER function record owner, `prosecdef`, `proconfig/search_path`, full body, EXECUTE ACL and every nested function it calls.
- Keep all object references schema-qualified with an empty search_path.
- Trigger functions should not be callable as user-facing RPCs.

## 5. Cross-layer mismatch register

| ID | Finding | Risk / consequence | Required resolution |
|---|---|---|---|
| M-01 | Businesses and products use column-level UPDATE grants while RLS is table/row based | A future code change could accidentally expose more writable columns if grant widened | Preserve exact column grants; test attempts to change name, created_by, stock and price directly |
| M-02 | Product archive uses direct UPDATE(is_active) but save_product handles create/edit/stock | Archive is a special browser write path | Either keep column grant + manager RLS, or add an archive RPC and remove direct UPDATE; document decision |
| M-03 | Expenses has UPDATE/DELETE policies but no current UI grants | Dormant policy surface may confuse future maintainers | Keep grants absent until a feature is explicitly added; add policy tests only for future release scope |
| M-04 | Settings and stock policies exist without current browser grants | Policy set broader than actual frontend permission | Mark as future-only; do not add grants by habit |
| M-05 | private helper requires callable privileges for RLS evaluation | Granting schema USAGE can expose other private routines if EXECUTE is broad | Enumerate all private functions; grant only required helper EXECUTE; test PostgREST schema exposure and direct RPC calls |
| M-06 | Existing production creator defaults differ by object owner | Future tables/functions may receive unsafe ACLs | Identify actual migration owner; configure defaults for that owner only; inspect effective privileges after creating sentinel objects |
| M-07 | Product FKs are single-column | FK does not prove product and movement/sale line share tenant | Validate tenant in trusted RPCs; evaluate composite FK migration separately |
| M-08 | Checkout method allowlist differs from sales table check | API and storage accept different values | Decide canonical payment methods and align RPC, constraint, UI and docs |
| M-09 | Product save requires selling price > 0 while table check allows zero | Conflicting business rule | Decide whether free/zero-price products are valid; align DB, RPC and UI |
| M-10 | Restore is in current page but not release-hardened | A visible action may expose unsafe/unavailable behavior in customer Kit | Disable/remove restore until full optional backup release passes |
| M-11 | Auth trigger and updated_at triggers are not in core schema draft | Fresh install may lack profile creation/timestamp behavior | Add explicit trigger migration and fresh Auth signup tests |
| M-12 | Function signatures and internal source bodies are not yet fully frozen in a standalone install spec | Reconstructed function SQL could drift from frontend calls | Extract source bodies/signatures, review dependencies and pin regression tests before migration generation |

## 6. Specific answers to open security questions

### Private schema access

The current draft grants authenticated `USAGE` on `private` and EXECUTE on the membership helper because policies call it. This is not automatically wrong, but it must be minimized. Before accepting it:
1. Inventory every function in `private`.
2. Revoke PUBLIC/anon/authenticated EXECUTE from all private functions by default.
3. Grant only the helper EXECUTE required for RLS.
4. Verify no private schema is exposed in Supabase/PostgREST configuration.
5. Test direct RPC invocation and policy evaluation as owner, manager, cashier, unrelated user and anon.
6. Confirm helper returns only the minimum boolean result and cannot be used to enumerate another tenant's members or data.

If the runtime requires schema USAGE for policy execution, grant it narrowly but keep all other private functions uncallable.

### Default ACLs

Do not copy the production ACLs. Do not grant the migration user membership in `supabase_admin`. On a fresh disposable project:
1. Record session_user/current_user and the owner of each created object.
2. Inspect default ACLs for the actual object-creating role in `public` and `private`.
3. Create sentinel table, sequence and function as that role.
4. Inspect effective privileges for anon/authenticated and PUBLIC inheritance.
5. Revoke dangerous privileges and set safe defaults for the actual creator.
6. Re-run sentinel creation and prove future objects are safe.

If a Supabase-managed creator role cannot be safely configured by the available migration identity, treat that as an explicit deployment prerequisite, not a reason to escalate role membership.

## 7. Required next decisions before executable migrations

1. Keep direct product archive UPDATE, or replace it with a dedicated archive RPC?
2. Should zero-selling-price products be valid?
3. Should payment method `other` remain supported in checkout?
4. Confirm that one authenticated user may create multiple shops using distinct onboarding request keys.
5. Confirm restore is excluded from the initial customer-hosted Kit release.
6. Confirm that settings and stock policies remain dormant until corresponding frontend operations are built.
7. Confirm business deletion/cascade and account-offboarding behavior for customer data.

No default ACL or private-schema question should be marked resolved without a fresh-project test.

## 8. Disposable-project acceptance gates

- Inspect all functions in `public` and `private`, including overloads and trigger functions.
- Verify every SECURITY DEFINER owner, search_path, body, ACL and nested dependency.
- Test anon/authenticated effective privileges for every table, sequence and function.
- Prove no browser TRUNCATE, REFERENCES or TRIGGER.
- Test column-level updates to allowed and forbidden columns.
- Test every RLS command under owner, manager, cashier, removed member and unrelated tenant.
- Test direct RPC calls to public wrappers and private helpers.
- Test that public wrappers do not permit bypassing internal role checks.
- Test onboarding idempotency, payload mismatch, concurrency and injected rollback.
- Test all transaction RPCs with cross-tenant product IDs and concurrent operations.
- Confirm all unsupported UI actions (especially restore) are disabled in the Kit build.

## 9. Status

**Not install-ready.** This matrix is a review artifact. It does not authorize running SQL, changing production grants, creating migrations, deploying code or merging to `main`. All verification listed above remains pending in a disposable Supabase project.


---

## 10. Binding supersession addendum — 2026-12-30

This section supersedes conflicting statements in Sections 2, 3, 4, 5 and 7 above. Read it together with:
- `REUSABLE-KIT-TRUSTED-FUNCTION-AUTHORIZATION-MODEL.md`
- `REUSABLE-KIT-AUTHORIZATION-DEPENDENCY-GRAPH-RECONCILIATION.md`
- `REUSABLE-KIT-FUNCTION-TRIGGER-FK-POLICY-ADJACENCY.md`
- `REUSABLE-KIT-RPC-BODY-AUTHORIZATION-GAP-REGISTER.md`

### Binding decisions

1. **Product archive:** no browser UPDATE privilege or policy on `products`, including `is_active`. Archive only through the owner/manager-authorized `archive_product` public gateway. The operation must be tenant-scoped, idempotent and audited.
2. **Public gateways:** public business RPC gateways are the intended SECURITY DEFINER boundary, owned by the dedicated `NOLOGIN`, non-table-owner, `NOBYPASSRLS` trusted role, but only if hosted disposable-project feasibility proves that role model works. This supersedes the earlier SECURITY INVOKER wrapper rows. Private implementations are not browser-callable.
3. **Membership helper:** the helper's membership lookup must use a non-recursive root RLS path. The `business_members` root policy targeted to the trusted function-owner role must not call the helper. The helper must derive the actor from `auth.uid()`; no BYPASSRLS or tenant-table ownership workaround is permitted.
4. **Trusted writes:** add only the specific trusted-role RLS policies required by the operation matrix. Every policy/function dependency must be acyclic and tested. SECURITY DEFINER does not bypass RLS for this proposed NOBYPASSRLS role.
5. **Browser grants:** authenticated receives only the approved direct reads and expense insert needed by the actual v1 UI. No direct browser product writes, audit-log writes, stock-movement writes, settings writes, sale writes, or membership writes. Revoke column-level UPDATE grants explicitly as well as table-level grants where required; a table-level REVOKE alone is not proof that old column ACLs disappeared.
6. **Dormant surfaces:** do not create dormant browser policies for settings, stock operations, profiles self-edit, or audit insertion unless an explicitly shipped feature requires them. No browser audit INSERT.
7. **Onboarding:** `create_business_with_owner` is a trusted public gateway. Its owner must be assigned explicitly to the proven trusted role; never rely on whichever role happens to run CREATE FUNCTION. Its bootstrap path is a separately reviewed exception because membership does not yet exist.
8. **Backup/restore and business deletion:** excluded from Kit v1, including their browser UI, grants, and callable RPCs.
9. **Unresolved checkout retry protection:** checkout request idempotency remains a release blocker. Define a caller-scoped request key and durable transaction outcome before declaring the API complete; a timeout retry must not create a second sale.
10. **Tenant integrity:** either enforce tenant-consistent product references with suitable composite constraints or prove every trusted RPC validates same-business product references. Do not assume a single-column product FK enforces tenant consistency.

### Corrected minimum direct-browser grant baseline

| Object | Authenticated browser access |
|---|---|
| `businesses` | SELECT; UPDATE only on explicitly approved contact columns |
| `business_members` | SELECT limited by the non-recursive membership policy |
| `products` | SELECT only |
| `sales`, `sale_items` | SELECT only, tenant/role constrained |
| `expenses` | SELECT and INSERT only, with actor and tenant checks |
| `profiles`, `business_settings`, `stock_movements`, `audit_logs`, onboarding ledger | No direct browser table grants in v1 |

No anon/PUBLIC application-table or application-RPC access; no browser TRUNCATE, REFERENCES, TRIGGER or unnecessary sequence privileges. Effective privileges, inherited grants, column ACLs and default ACLs must be tested, not inferred from explicit ACL text.

### Current status

The earlier decision questions in Section 7 are closed by the user's approvals for archive RPC, positive selling price, payment method `other`, multiple shops with distinct request keys, restore exclusion, dormant settings/stock UI permissions, and no self-service business deletion in v1. This does **not** resolve the technical proof gates: trusted-role feasibility, default ACLs, policy recursion, RLS write paths, checkout idempotency, FK tenant integrity and disposable-project tests remain open.

**Status remains NOT INSTALL-READY.** This addendum is a binding design reconciliation, not executable SQL or authorization to modify production.
