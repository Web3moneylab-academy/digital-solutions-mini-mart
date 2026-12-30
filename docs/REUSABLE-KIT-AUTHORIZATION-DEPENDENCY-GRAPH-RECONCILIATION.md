# Reusable Kit Authorization Dependency Graph and Reconciliation

**Status:** Static architecture reconciliation — not executable SQL and not installation approval.  
**Date:** 2026-12-30  
**Branch:** `product-kit-foundation`  
**Inputs:** Policy/grant/function dependency matrix; trusted-function authorization model; RLS/onboarding reconciliation; trusted RPC test matrix.  
**Safety:** Documentation only. No SQL, Supabase resources, production data, permissions, migrations, or deployed code were changed.

## 1. Executive result

The authorization model can be expressed as an acyclic dependency graph if the following boundary is adopted:

- Public RPC gateways are the only browser-callable business write endpoints and are SECURITY DEFINER, owned by the dedicated non-login, non-owner, NOBYPASSRLS role.
- Private implementations are not browser-callable; they are owned by the same dedicated role and execute under its RLS-limited authority.
- A single private boolean membership helper is SECURITY DEFINER under that role. It reads only the caller's exact membership facts from `business_members`.
- The `business_members` SELECT policy for the trusted role is the recursion break and must not call the membership helper.
- Other trusted-role table policies may call the helper. This creates a one-way dependency from trusted write policies to the helper, and from the helper to the non-recursive membership policy.
- Authenticated users receive EXECUTE on public gateways and, if required for authenticated RLS policy evaluation, the boolean membership helper. They receive no EXECUTE on private write implementations.
- The trusted role is never granted to anon/authenticated or any login role and must not own tenant tables.

**Release remains NOT INSTALL-READY.** The graph is a design target; role creation, policy behavior, grants, function ownership and JWT propagation remain to be proven in a hosted disposable project.

## 2. Reconciliations against earlier documents

The following older statements must be treated as superseded where they conflict with this document:

| Earlier document statement | Reconciled decision |
|---|---|
| Public checkout/save/void wrappers are SECURITY INVOKER and call private SECURITY DEFINER implementations. | For the browser-only API boundary, use SECURITY DEFINER public gateways owned by the dedicated trusted role. They invoke private implementations. This prevents the browser role from needing direct EXECUTE on private implementations. |
| Private implementations may be callable by authenticated if a policy dependency requires it. | Browser EXECUTE on private write implementations is denied. Authenticated gets only the public gateway EXECUTE and the minimum helper EXECUTE needed by RLS expressions. |
| The old grant matrix allows direct browser UPDATE of `products.is_active` for archive. | Superseded by the approved `archive_product` RPC. Remove browser product UPDATE column grants and the direct archive policy. |
| The old frontend permission matrix lists product archive as direct UPDATE. | Superseded: frontend archive must call `archive_product`; no direct product UPDATE. |
| The old policy matrix includes business_settings, stock_movements and audit_logs browser policies for future operations. | These policies remain dormant or are omitted in v1 unless a current frontend feature requires them. Trusted RPC write policies are separate and targeted only to the trusted role. |
| The old function dependency matrix lists the helper as authenticated-executable without clarifying its internal execution role. | Authenticated may receive EXECUTE solely so RLS policy expressions can call the boolean helper. The helper runs SECURITY DEFINER as the trusted role and returns only a boolean. Test its direct-call information boundary. |
| The earlier dependency matrix models private helper access as private schema USAGE plus helper EXECUTE. | Preserve this only if hosted PostgREST/RLS tests prove it is required. Keep the schema unexposed and all other private functions inaccessible. |

The product decision approvals remain unchanged: selling price > 0; payment methods cash/pos/transfer/other; multi-shop onboarding with distinct request keys; restore excluded from Kit v1; no self-service business deletion.

## 3. Ordered authorization dependency graph

The graph below describes the intended runtime call and policy dependencies. It is deliberately one-way.

```text
HTTP request with authenticated JWT
        |
        v
PostgREST role = authenticated
        |
        +---- EXECUTE on public RPC gateway only
        |          |
        |          v
        |    SECURITY DEFINER gateway
        |    current_user = mini_mart_rpc_owner
        |    auth.uid() = original JWT subject (must be proven)
        |          |
        |          v
        |    private implementation
        |    same trusted owner / RLS applies
        |          |
        |          +---- business-role check
        |          |          |
        |          |          v
        |          |    membership boolean helper
        |          |    SECURITY DEFINER / trusted owner
        |          |          |
        |          |          v
        |          |    business_members SELECT
        |          |    trusted-role policy (no helper call)
        |          |
        |          +---- tenant table operation
        |                     |
        |                     v
        |              trusted-role RLS policy
        |                     |
        |                     +---- may call membership helper
        |                              (one-way back to the
        |                               non-recursive member SELECT)
        |
        +---- RLS policy evaluation for browser SELECT/expense INSERT
                   |
                   v
             membership boolean helper
             SECURITY DEFINER / trusted owner
                   |
                   v
             business_members SELECT
             trusted-role policy (no helper call)
```

There is no edge from the trusted-role `business_members` SELECT policy back to the helper. This is the key recursion invariant.

## 4. Function execution and ACL dependency matrix

| Function | Caller EXECUTE | Function owner/security | Calls | Browser direct call |
|---|---|---|---|---|
| `public.checkout_sale(...)` | authenticated | trusted role / SECURITY DEFINER | private checkout implementation | Allowed only through public gateway |
| `public.save_product(...)` | authenticated | trusted role / SECURITY DEFINER | private save implementation | Allowed only through public gateway |
| `public.archive_product(...)` | authenticated | trusted role / SECURITY DEFINER | private archive implementation | Allowed only through public gateway |
| `public.void_sale(...)` | authenticated | trusted role / SECURITY DEFINER | private void implementation | Allowed only through public gateway |
| `public.create_business_with_owner(...)` | authenticated | trusted role / SECURITY DEFINER | private onboarding implementation or reviewed in-gateway body | Allowed only through public gateway |
| `private.*_impl(...)` | trusted role only | trusted role / SECURITY DEFINER | table operations + helper | Denied |
| `private.current_user_has_business_role(...)` | authenticated only if RLS expressions require it; trusted role | trusted role / SECURITY DEFINER | exact membership lookup | Boolean-only call; test for no enumeration |
| `public.handle_new_user()` | trigger invocation only | separately selected least-privilege trigger owner/security mode | profile insert | Not a browser RPC |
| `public.set_updated_at()` | trigger invocation only | invoker unless disposable test proves otherwise necessary | NEW.updated_at assignment | Not a browser RPC |

All function signatures must be exact and explicit in final SQL. Revoke EXECUTE from PUBLIC and anon by exact signature. Do not rely on schema placement. Configure safe defaults for the actual object creator and inspect effective grants for PUBLIC, anon, authenticated, trusted role and inherited memberships.

### Important caller identity invariant

Inside SECURITY DEFINER code, `current_user` is the function owner. It is not the human caller. All authorization uses `auth.uid()` from the verified request context. The nested gateway/implementation/helper chain must preserve the original JWT claim context. If `auth.uid()` becomes NULL or changes unexpectedly in any nested call, the call fails closed.

## 5. Ordered policy dependency graph

Policies are listed in dependency order, not creation order. Final migration creation order may need helper/function objects before policies that reference them.

### Layer A — membership root

| Table | Command | Target role | Policy predicate | Dependency |
|---|---|---|---|---|
| `business_members` | SELECT | `mini_mart_rpc_owner` | narrowly scoped role-only policy; proposed `USING (true)` only if non-login/ungranted trust boundary is proven | No helper call; this is the root recursion break |

This policy means the trusted role can read membership rows. It is acceptable only if no untrusted principal can assume the role and no function owned by it exposes arbitrary membership data. The helper itself filters by `p_business_id` and `auth.uid()` and returns only boolean.

### Layer B — authenticated membership helper

The helper reads `business_members` through Layer A. It does not query any table whose policy calls the helper. It must not return row details, user IDs, role strings, or membership lists.

Authenticated RLS policies may call this helper only if the runtime requires authenticated EXECUTE and private schema USAGE. These grants are a controlled boolean authorization interface, not general private-schema access.

### Layer C — trusted tenant operation policies

| Table | Trusted-role commands required | Policy predicate dependency | Function-body checks |
|---|---|---|---|
| `businesses` | INSERT; SELECT/UPDATE only if required | membership helper only for existing tenant operations; onboarding INSERT is the new-tenant exception | Onboarding sets created_by from auth.uid(); update filters exact business and allowed columns |
| `business_settings` | INSERT | helper for existing tenant operation; onboarding bootstrap exception | Business ID must be the new business created in same transaction |
| `business_onboarding_requests` | SELECT, INSERT, UPDATE | no membership helper; filter by auth.uid() | User ID always auth.uid(); lock unique (user_id,request_key); compare canonical payload |
| `products` | SELECT, INSERT, UPDATE | helper for existing tenant operations | Require allowed business role; filter product and business IDs; price/stock validation |
| `sales` | SELECT, INSERT, UPDATE | helper | Checkout role; void owner/manager; tenant-scoped row locks |
| `sale_items` | SELECT, INSERT | helper | Every sale/product reference belongs to same business |
| `stock_movements` | INSERT | helper | Product/business match and server-derived movement |
| `audit_logs` | INSERT | helper for existing tenant operations; onboarding bootstrap exception | actor_id=auth.uid(); server-authored action/details |
| `expenses` | None for trusted role in v1 | n/a | Browser INSERT uses authenticated policy and own actor ID |
| `profiles` | None for business RPC role | n/a | Auth trigger has separate owner/policy design |

**Onboarding bootstrap exception:** The new business does not yet have a membership row when it is inserted. The onboarding function must first validate authenticated identity and request ledger, insert the business with created_by=auth.uid(), then create the owner membership, then settings and audit. A blanket helper-based policy would block the first insert. The dedicated trusted-role policy for this bootstrap path must be scoped to the function owner's unassumable role and complemented by the function's strict checks. Test transaction rollback and ensure no other trusted function can create a business without the same checks.

### Layer D — browser policies and grants

These policies are evaluated for authenticated browser requests and call the boolean helper where needed. They do not grant the trusted role.

| Table | Browser grant | Browser RLS boundary |
|---|---|---|
| `businesses` | SELECT; UPDATE(phone,address) only | Current members SELECT; owner/manager UPDATE |
| `business_members` | SELECT | Own membership row; owner/manager roster within own tenant |
| `products` | SELECT only | Current tenant members |
| `sales` | SELECT | Owner/manager tenant-wide; cashier own sales |
| `sale_items` | SELECT | Owner/manager tenant-wide; cashier only own parent sale |
| `expenses` | SELECT, INSERT | Owner/manager tenant-wide; cashier own rows; INSERT only recorded_by=auth.uid() and current member |
| `profiles` | No current frontend grant | No browser writes; self profile UI deferred |
| `business_settings` | No current frontend grant | No browser policy needed for v1 unless UI added |
| `stock_movements` | No current frontend grant | No browser policy needed for v1 unless UI added |
| `audit_logs` | No current frontend grant | No browser policy needed for v1 unless UI added |
| `business_onboarding_requests` | None | No browser access |

There are no browser INSERT/UPDATE/DELETE grants on products, sales, sale_items, stock_movements, audit_logs, settings, members, or onboarding ledger. There is no browser product UPDATE column grant after archive RPC integration. Browser roles must have no TRUNCATE, REFERENCES or TRIGGER privileges.

## 6. Trusted function table-operation matrix

This table is the minimum permission contract. Before SQL is written, compare actual function bodies line-by-line and add every read, write, lock and trigger side effect.

| Function | Tables and operations | Caller authorization |
|---|---|---|
| Onboarding | onboarding ledger SELECT/INSERT/UPDATE; businesses INSERT; business_members INSERT; business_settings INSERT; audit_logs INSERT | authenticated non-null auth.uid(); caller can create only their own shop |
| Checkout | business_members SELECT; products SELECT/UPDATE; sales INSERT; sale_items INSERT; stock_movements INSERT; audit_logs INSERT | owner/manager/cashier in supplied business |
| Save product | business_members SELECT; products SELECT/INSERT/UPDATE; stock_movements INSERT; audit_logs INSERT | owner/manager in supplied business |
| Archive product | business_members SELECT; products SELECT/UPDATE; audit_logs INSERT | owner/manager in supplied business |
| Void sale | business_members SELECT; sales SELECT/UPDATE; sale_items SELECT; products SELECT/UPDATE; stock_movements INSERT; audit_logs INSERT | owner/manager in supplied business |

No trusted function may accept an authoritative actor ID or role from the browser. Every product, sale, sale-item, stock movement, and audit write must be tenant-scoped and atomic.

## 7. Recursion and cycle audit

### Approved acyclic path

`tenant policy -> membership helper -> business_members trusted SELECT policy`

### Forbidden paths

- `business_members trusted SELECT policy -> membership helper` (direct recursion).
- `membership helper -> businesses policy -> membership helper` (indirect cycle).
- `membership helper -> any table policy that itself invokes membership helper`.
- `trusted policy -> helper -> function -> write to same table` unless a separate, proven non-recursive operation path exists.
- `authenticated RLS policy -> private function -> authenticated policy` with no trusted-role policy break.
- `business_members policy -> can_business_role -> business_members policy` (legacy pattern).

Before implementation, create a policy dependency adjacency list from every USING/WITH CHECK expression, including policies on tables referenced by helper SQL. Use catalog inspection and static SQL review to verify no strongly connected component exists in the policy/helper graph except explicitly justified PostgreSQL operations proven safe in disposable tests.

## 8. Remaining design caveats

1. **Trusted role broad membership visibility:** the root SELECT policy may expose all membership rows to the trusted role. This is a deliberate trust concentration. Prove the role is non-login/ungranted and all owned functions are audited. If unacceptable, use a separate protected authorization relation with transactional synchronization.
2. **Onboarding bootstrap:** first business INSERT cannot require an existing membership; it needs a separate narrowly controlled bootstrap rule and strict function body.
3. **Nested SECURITY DEFINER context:** prove auth.uid() remains the original JWT subject through public gateway, private implementation and helper calls.
4. **Private schema access:** authenticated schema USAGE/EXECUTE may be needed for RLS helper expressions. Grant only if proven necessary; private remains excluded from PostgREST exposed schemas.
5. **Trigger side effects:** FK checks, updated_at triggers and Auth profile triggers may introduce additional object/table access requirements. Add them to the matrix after source reconstruction.
6. **Policy command behavior:** UPDATE also requires SELECT visibility; each trusted UPDATE policy needs correct USING and WITH CHECK. INSERT needs WITH CHECK. Validate actual table grants and column grants separately.
7. **Function creator/default ACL:** role creation and ownership transfer are not assumed possible. Test exact migration identity and default ACL composition first.
8. **PostgreSQL policy semantics:** policies targeted to the trusted role apply when current_user is that role. Confirm on the target Supabase PostgreSQL version rather than relying only on static reasoning.

## 9. Disposable-project proof sequence

Run only after the user approves the architecture and a disposable project is available. Do not use production.

1. Record PostgreSQL version, CLI version, migration session_user/current_user and object creator.
2. Prove dedicated role creation, safe attributes, membership restrictions, SET ROLE semantics and function ownership transfer.
3. Create a sentinel table with RLS and a trusted-role SELECT policy on membership; verify helper reads without recursion.
4. Add one trusted SELECT/INSERT/UPDATE policy at a time and verify the exact command under the function owner.
5. Verify authenticated can execute only public gateways and the boolean helper if RLS requires it; direct private implementation execution fails.
6. Verify auth.uid() through nested SECURITY DEFINER calls for real JWT requests.
7. Exercise onboarding bootstrap, then checkout, save, archive and void with owner, manager, cashier, unrelated user, anon and two tenants.
8. Inspect effective table, column, schema and function privileges including PUBLIC/inherited role grants.
9. Run negative tests and failure injection; confirm atomic rollback and no cross-tenant data changes.
10. Re-run migrations and sentinel object tests; record evidence and unresolved exceptions.

## 10. Explicit next gate

Do not write executable SQL yet. First approve this reconciled graph, then:
- update the older matrix and frontend permission map to remove stale direct product archive and invoker-wrapper assumptions;
- extract exact function body dependencies including triggers and FK side effects;
- generate the final policy dependency adjacency list;
- only then prepare migration drafts for static review and disposable-project testing.

No production changes, paid project creation, merge to `main`, deployment or customer publication are authorized by this document.
