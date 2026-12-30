# Reusable Kit Function, Trigger, FK and Policy Dependency Adjacency

**Status:** Static source-to-design reconciliation; architecture only. Not executable SQL and not installation approval.  
**Date:** 2026-12-30  
**Branch:** product-kit-foundation

## 1. Executive result

This document makes the known function, policy, trigger and foreign-key dependencies explicit. It reconciles the source reconstruction, RPC specification, trusted-function model, policy draft, and reconstructed schema.

**Release status remains NOT INSTALL-READY.** This is static analysis only. No SQL was executed and no Supabase project or production resource was changed.

Key findings:
1. The membership helper must terminate at a business_members SELECT policy targeted to the trusted non-login function-owner role. That root policy must not call the helper.
2. Trusted write policies may call the helper; the helper reads only the exact (business_id, auth.uid()) membership and returns a boolean.
3. Onboarding is a bootstrap exception: the new business has no membership before its INSERT, so its initial INSERT policy cannot require an existing membership.
4. The cashier sale-item SELECT policy reads sales, creating a policy-to-policy edge: sale_items -> sales -> membership helper. This is not a cycle if the helper root remains independent.
5. The Auth profile trigger is a separate privileged execution path, not covered by the business RPC trusted-role model.
6. Product foreign keys are not tenant-composite in the current schema. RPC-side tenant checks remain mandatory unless the schema is deliberately corrected and tested.

## 2. Function inventory and required dependencies

| Function | Observed/source behavior | Kit dependency contract |
|---|---|---|
| private.has_business_role(uuid,text[]) | SECURITY DEFINER, stable, empty search_path; reads business_members for auth.uid() and requested business/roles. | Reads business_members only; must use trusted root SELECT policy with no helper call. Returns boolean only; reject null identity/business and invalid role input. |
| private.can_bootstrap_owner(uuid) | SECURITY DEFINER helper checks business creator against auth.uid(); not an atomic onboarding flow. | Exclude from public Kit API unless a separately justified use is found. Do not substitute it for onboarding transaction. |
| create_business_with_owner | Draft SECURITY DEFINER function; derives user from auth.uid(); idempotency ledger; creates business, owner membership, settings, audit, then completes ledger. | Public gateway -> private implementation; ledger SELECT/INSERT/UPDATE; businesses INSERT; members INSERT; settings INSERT; audit INSERT. Requires bootstrap-only policy paths. |
| checkout_sale | Source function checks owner/manager/cashier; locks products; derives price from DB; inserts sale/lines; decrements stock; movement/audit. | Membership helper; products SELECT/UPDATE; sales INSERT; sale_items INSERT; stock_movements INSERT; audit_logs INSERT. Product UPDATE fires updated_at trigger. |
| save_product | Source function checks owner/manager; creates/updates product; records stock delta movement and audit. | Membership helper; products SELECT/INSERT/UPDATE; stock_movements INSERT; audit_logs INSERT. |
| archive_product | New Kit operation, not present in production source. | Membership helper; products SELECT/UPDATE; audit_logs INSERT. Product UPDATE fires updated_at. Idempotent transition behavior must be explicit. |
| void_sale | Source function checks owner/manager; locks completed sale; marks void; restores extant product stock; movement/audit. | Membership helper; sales SELECT/UPDATE; sale_items SELECT; products SELECT/UPDATE; stock_movements INSERT; audit_logs INSERT. Product UPDATE fires updated_at. |
| Public RPC gateways | Existing production wrappers are SECURITY INVOKER. Reconciled Kit target supersedes this with SECURITY DEFINER gateways. | Authenticated EXECUTE on exact public signatures only; trusted owner; delegates to private implementation. Prove auth.uid() survives nested calls. |
| public.handle_new_user() | Auth trigger SECURITY DEFINER; inserts profile keyed by NEW.id and display-name metadata fallback. | Separate Auth-trigger owner/RLS/ACL design; profiles INSERT only; no business membership writes; not a browser RPC. |
| public.set_updated_at() | Trigger SECURITY INVOKER; assigns NEW.updated_at. | Runs on UPDATE of profiles, businesses, business_settings and products; no separate table query. Verify invocation/EXECUTE behavior. |

The clean Kit must contain five complete reviewed business paths: onboarding, checkout, save, archive and void. The branch currently has specifications and a draft onboarding body, not a complete final implementation set.

## 3. Function-to-table operation adjacency

| Function | Table | Required operations | Policy dependency |
|---|---|---|---|
| Onboarding | business_onboarding_requests | INSERT, SELECT FOR UPDATE, UPDATE | Trusted policy scoped to auth.uid(); no membership helper |
| Onboarding | businesses | INSERT | Bootstrap-only trusted INSERT; created_by=auth.uid() |
| Onboarding | business_members | INSERT | Trusted bootstrap INSERT; separate trusted SELECT root for helper |
| Onboarding | business_settings | INSERT | Bootstrap-only trusted INSERT tied to newly created business |
| Onboarding | audit_logs | INSERT | Bootstrap-only trusted INSERT; actor_id=auth.uid() |
| Checkout | business_members | helper SELECT | Helper -> trusted root SELECT; no recursion |
| Checkout | products | SELECT/lock, UPDATE stock | Trusted SELECT/UPDATE policies call helper; IDs tenant-scoped |
| Checkout | sales | INSERT | Trusted INSERT policy calls helper |
| Checkout | sale_items | INSERT | Trusted INSERT policy calls helper; sale/product tenant IDs validated |
| Checkout | stock_movements | INSERT | Trusted INSERT policy calls helper; actor/product/business server-derived |
| Checkout | audit_logs | INSERT | Trusted INSERT policy calls helper |
| Save product | business_members | helper SELECT | Helper -> trusted root SELECT |
| Save product | products | SELECT, INSERT or UPDATE/lock | Trusted SELECT/INSERT/UPDATE policies call helper |
| Save product | stock_movements | INSERT when stock changes | Trusted INSERT policy calls helper |
| Save product | audit_logs | INSERT | Trusted INSERT policy calls helper |
| Archive product | business_members | helper SELECT | Helper -> trusted root SELECT |
| Archive product | products | SELECT, UPDATE | Trusted SELECT/UPDATE policies call helper |
| Archive product | audit_logs | INSERT on first transition | Trusted INSERT policy calls helper |
| Void sale | business_members | helper SELECT | Helper -> trusted root SELECT |
| Void sale | sales | SELECT/lock, UPDATE | Trusted SELECT/UPDATE policies call helper |
| Void sale | sale_items | SELECT | Trusted SELECT policy calls helper |
| Void sale | products | SELECT/lock, UPDATE stock | Trusted SELECT/UPDATE policies call helper |
| Void sale | stock_movements | INSERT | Trusted INSERT policy calls helper |
| Void sale | audit_logs | INSERT | Trusted INSERT policy calls helper |

No v1 trusted policy is required for expenses or profiles from these business operations.

## 4. Policy-expression adjacency

### 4.1 Membership root

    private.current_user_has_business_role
      -> SELECT public.business_members
           -> business_members_trusted_root (TO mini_mart_rpc_owner)
                -> role-only predicate; MUST NOT call helper

    business_members_authenticated_read
      -> own-row predicate OR helper(business_id, owner/manager)
           -> helper -> business_members_trusted_root

The trusted root policy is the only permitted root for helper membership reads. A USING(true) policy means the non-login role can read all membership rows. This is a concentrated trust boundary. If rejected, use a protected authorization relation synchronized transactionally; do not make the role table owner or grant BYPASSRLS.

### 4.2 Browser policy edges

| Policy | Referenced tables/functions | Adjacency |
|---|---|---|
| businesses_read_members | helper on businesses.id | businesses SELECT -> helper -> business_members root |
| businesses_update_managers | helper in USING and WITH CHECK | businesses UPDATE -> helper -> business_members root |
| members_read_self_or_managers | own user ID OR helper | business_members SELECT -> helper -> root policy |
| products_read_members | helper on business_id | products SELECT -> helper -> root |
| sales_read_members | helper for owner/manager or cashier | sales SELECT -> helper -> root |
| sale_items_read_members | helper plus subquery to sales | sale_items SELECT -> sales SELECT policy -> helper -> root |
| expenses_read_members | helper plus recorded_by | expenses SELECT -> helper -> root |
| expenses_create_members | recorded_by=auth.uid() plus helper | expenses INSERT -> helper -> root |

The sale-items subquery is a policy-to-policy edge, not a helper recursion by itself. The sales policy must remain independently resolvable through the same root path. Test cashier-own-sale and manager/owner tenant-wide reads with two tenants.

### 4.3 Trusted-role policies

For existing-tenant operations, trusted policies on products, sales, sale_items, stock_movements and audit_logs may call the helper:

    trusted tenant table policy -> membership helper
                               -> business_members trusted root SELECT

Onboarding cannot use that path for the first business INSERT:

    onboarding implementation
      -> onboarding ledger policy (auth.uid()-scoped)
      -> businesses INSERT bootstrap policy
      -> business_members INSERT bootstrap policy
      -> business_settings INSERT bootstrap policy
      -> audit_logs INSERT bootstrap policy

These bootstrap policies must be restricted to the non-login trusted role and paired with strict function sequencing. Ensure no other trusted function exposes an unchecked bootstrap route.

## 5. Trigger side-effect adjacency

| Trigger | Parent operation | Side effect | Security dependency |
|---|---|---|---|
| on_auth_user_created AFTER INSERT on auth.users | Auth signup | Calls handle_new_user(); inserts profiles(id,full_name) | Separate SECURITY DEFINER owner and profiles INSERT/RLS path |
| profiles_set_updated_at BEFORE UPDATE | Profile update if later enabled | Sets NEW.updated_at | Invoker trigger function; no extra table access |
| businesses_set_updated_at BEFORE UPDATE | Owner/manager contact update | Sets NEW.updated_at | Part of business UPDATE; no extra table access |
| business_settings_set_updated_at BEFORE UPDATE | Future settings update | Sets NEW.updated_at | No v1 browser settings update; no current RPC needs settings UPDATE |
| products_set_updated_at BEFORE UPDATE | Checkout, save, archive, void product UPDATE | Sets NEW.updated_at | Must work under trusted role and UPDATE grants |

Timestamp trigger only mutates the pending row. Auth trigger crosses from auth.users into public.profiles and is a separate privileged workflow.

Auth-trigger failure semantics remain unresolved: test whether profile insertion failure aborts signup, then choose and test the intended behavior. Do not weaken profile RLS or grant browser profile INSERT merely to make signup work.

## 6. Foreign-key and referential-integrity adjacency

PostgreSQL's internal referential-integrity triggers perform FK checks/actions; these are not ordinary RPC calls, but their side effects must be tested.

| Child FK | Parent | Current action | Dependency / risk |
|---|---|---|---|
| business_members.business_id | businesses.id | ON DELETE CASCADE | Business deletion cascades membership; no self-service deletion in v1. |
| business_members.user_id | auth.users.id | ON DELETE CASCADE | Auth-user deletion removes membership; offboarding is controlled support process. |
| business_settings.business_id | businesses.id | ON DELETE CASCADE | Settings removed with business. |
| products.business_id | businesses.id | ON DELETE CASCADE | Products removed with business. |
| sales.business_id | businesses.id | ON DELETE CASCADE | Sales history removed with business; reinforces deletion exclusion. |
| sales.cashier_id / voided_by | auth.users.id | NO ACTION | Auth-user deletion may be blocked by sales history. |
| sale_items.business_id | businesses.id | ON DELETE CASCADE | Cascades with tenant. |
| sale_items(sale_id,business_id) | sales(id,business_id) | ON DELETE CASCADE | Sale deletion removes sale-line snapshots. |
| sale_items.product_id | products.id | ON DELETE SET NULL | Historical line remains, but single-column FK does not enforce same-tenant product. |
| stock_movements.business_id | businesses.id | ON DELETE CASCADE | Movement history removed with tenant. |
| stock_movements.product_id | products.id | ON DELETE SET NULL | Product reference nulls; single-column FK does not enforce same-tenant product. |
| expenses.business_id | businesses.id | ON DELETE CASCADE | Expense history removed with tenant. |
| expenses.recorded_by | auth.users.id | NO ACTION | Historical expense may block Auth-user deletion. |
| audit_logs.business_id | businesses.id | ON DELETE CASCADE | Audit history removed with tenant. |
| audit_logs.actor_id | auth.users.id | NO ACTION | Historical audit actor may block Auth-user deletion. |
| business_onboarding_requests.user_id | auth.users.id | ON DELETE CASCADE | Ledger removed with Auth user; reconcile with account deletion. |
| business_onboarding_requests.business_id | businesses.id | ON DELETE RESTRICT | Ledger can prevent business deletion; preserve unless retention policy changes. |
| profiles.id | auth.users.id | ON DELETE CASCADE | Profile follows Auth user deletion. |

### Tenant-reference integrity gap

The schema has a composite tenant FK for sale_items(sale_id,business_id) -> sales(id,business_id), but product references remain single-column. A defective trusted function could create a sale_items row for business A referencing a product in business B unless it validates the product's business. The same applies to stock_movements.

Before SQL authoring, choose either:
- composite tenant-aware product FKs using a unique products(id,business_id) key; or
- retain single-column FKs but validate product/business equality in every trusted function and add negative cross-tenant tests.

For sale_items, any composite ON DELETE SET NULL must null only product_id, not required business_id. Verify column-list SET NULL support on the target PostgreSQL version before choosing it.

## 7. Consolidated directed adjacency list

    HTTP/JWT authenticated
      -> public RPC gateway (exact signature, SECURITY DEFINER, trusted owner)
      -> browser RLS policies for SELECT / expense INSERT

    public RPC gateway
      -> private business implementation
      -> auth.uid() request context (must remain original JWT subject)

    private.create_business_with_owner_impl
      -> auth.uid()
      -> business_onboarding_requests [INSERT, SELECT FOR UPDATE, UPDATE]
      -> businesses [INSERT bootstrap]
      -> business_members [INSERT bootstrap]
      -> business_settings [INSERT bootstrap]
      -> audit_logs [INSERT bootstrap]

    private.checkout_sale_impl
      -> membership helper
      -> products [SELECT/LOCK, UPDATE]
      -> sales [INSERT]
      -> sale_items [INSERT]
      -> stock_movements [INSERT]
      -> audit_logs [INSERT]
      -> products_set_updated_at trigger

    private.save_product_impl
      -> membership helper
      -> products [SELECT/INSERT/UPDATE]
      -> stock_movements [INSERT when stock delta]
      -> audit_logs [INSERT]
      -> products_set_updated_at trigger on UPDATE

    private.archive_product_impl
      -> membership helper
      -> products [SELECT/UPDATE is_active]
      -> audit_logs [INSERT]
      -> products_set_updated_at trigger

    private.void_sale_impl
      -> membership helper
      -> sales [SELECT/LOCK, UPDATE]
      -> sale_items [SELECT]
      -> products [SELECT/LOCK, UPDATE stock]
      -> stock_movements [INSERT]
      -> audit_logs [INSERT]
      -> products_set_updated_at trigger

    membership helper
      -> auth.uid()
      -> business_members [SELECT]
      -> business_members_trusted_root [no helper dependency]

    browser policies
      -> membership helper
      -> business_members_trusted_root
      -> sale_items_read_members -> sales_read_members -> membership helper

    Auth signup
      -> auth.users AFTER INSERT trigger
      -> public.handle_new_user (SECURITY DEFINER; separate owner)
      -> profiles [INSERT]

    UPDATE on businesses/products/settings/profiles
      -> respective set_updated_at BEFORE UPDATE trigger
      -> NEW.updated_at only

    FK enforcement/actions
      -> referenced parent rows and internal RI triggers
      -> CASCADE / SET NULL / RESTRICT / NO ACTION side effects

## 8. Cycles and forbidden dependencies

Intended acyclic core:

    tenant policy -> membership helper -> business_members trusted root SELECT

Forbidden:
- business_members trusted root policy -> membership helper.
- membership helper -> businesses policy -> membership helper.
- membership helper -> any table whose applicable RLS policy invokes helper.
- Browser policy -> helper -> policy cycle without trusted root break.
- Bootstrap INSERT policy requiring membership before first membership exists.
- Private write implementation EXECUTE granted to authenticated or anon.
- SECURITY DEFINER authorization using current_user as the human actor.
- Caller-supplied actor/user/role treated as authority.
- Sale or stock movement referencing another tenant's product.
- Direct browser products UPDATE after archive RPC integration.
- RLS relied upon to prevent TRUNCATE, REFERENCES or TRIGGER.
- Auth profile trigger assumed to be authorized by business RPC policies.

## 9. Open proof and design requirements

1. Obtain complete intended clean-Kit SQL bodies for all five business RPCs and compare every statement with this adjacency inventory.
2. Prove the hosted migration identity can create/assign the trusted role and that it remains NOLOGIN, non-owner, NOBYPASSRLS.
3. Prove gateway -> implementation -> helper preserves auth.uid() for real PostgREST JWT requests.
4. Prove each trusted-role RLS command succeeds with narrow grants and no recursion.
5. Decide whether all-membership visibility to the trusted role is acceptable; otherwise design a protected authorization relation.
6. Finalize tenant-reference enforcement for sale_items and stock_movements.
7. Finalize numeric precision and whole/fractional stock rules across RPC, DB and UI.
8. Decide Auth profile trigger owner/security/RLS and signup failure semantics independently.
9. Verify trigger invocation, FK actions, locks, cascade behavior and RLS interactions on the supported PostgreSQL version.
10. Build the final graph from actual pg_policies expressions and function definitions in the disposable project; check for cycles after each policy layer.
11. Inspect effective table, column, schema, sequence and function privileges, including PUBLIC and inherited roles.
12. Keep backup/restore, billing, platform admin, self-service business deletion and production-specific jobs out of Kit v1.

## 10. Safety and release gate

This is architecture documentation only. It does not authorize SQL execution, role/grant/policy changes, migration creation, production testing, merge, deployment or customer distribution.

**Current status: NOT INSTALL-READY.** Next safe work is to reconcile the exact planned function bodies against this inventory, resolve the FK and Auth-trigger design choices, and only then draft disposable-project migration tests.