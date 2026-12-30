# Approved Decisions — Migration Traceability and Remaining Gates

**Status:** Approved product decisions recorded; migration design still in progress.  
**Approval date:** 2026-12-30.  
**Branch:** `product-kit-foundation`.  
**Scope:** Customer-hosted Mini-Mart Reusable Kit only.

## 1. Approved product decisions

The product owner approved all seven recommendations recorded in `REUSABLE-KIT-PRODUCT-DECISIONS.md` on 2026-12-30:

1. Product archive will use a dedicated trusted RPC; no direct browser UPDATE on products.
2. Product selling price must be strictly greater than zero.
3. Checkout supports cash, POS, transfer and other.
4. One authenticated user may create multiple shops using distinct onboarding request keys.
5. Backup and restore are excluded from the first Kit release.
6. Settings and stock-operation browser permissions remain dormant until their UI and trusted write paths exist.
7. Self-service business deletion is excluded; offboarding requires a controlled process.

This approval is not authorization to alter the live DIGITAL SOLUTIONS production project, merge to `main`, or deploy.

## 2. Decision-to-schema/RPC traceability

| Decision | Required implementation | Verification |
|---|---|---|
| Dedicated archive RPC | Add a public SECURITY INVOKER wrapper and private SECURITY DEFINER implementation; verify owner/manager membership; scope product by business; set `is_active=false`; record audit event; revoke direct product UPDATE from browser roles. | Owner/manager success; cashier/anon denied; cross-tenant product ID denied; repeated archive safe; audit row tenant-scoped. |
| Selling price > 0 | Add a strict positive check to the clean-install products table and enforce the same rule in product-save RPC validation. | Zero and negative values rejected by both direct SQL constraint and RPC; positive values accepted. |
| Payment method `other` | Align checkout RPC validation and frontend option list with the existing sales/expenses check constraints. | Each of cash/POS/transfer/other completes; unsupported values rejected. |
| Multi-shop onboarding | Keep unique `(user_id, request_key)`; permit new distinct keys; same key/same payload returns original business; same key/different payload rejects. | Sequential and concurrent same-key tests; distinct-key creates a second shop; cross-user key isolation. |
| No backup/restore in v1 | Omit backup/restore tables, buckets, functions, grants, UI and deployment configuration from the initial customer-hosted Kit. | Repository scan confirms no restore invocation or backup configuration in the v1 package. |
| Dormant settings/stock | No browser grants or unused write policies for settings/stock operations until the matching workflows are implemented. Internal RPC writes remain narrowly scoped where needed for checkout/product operations. | Effective grants and RLS tests; frontend source scan matches allowed operations. |
| No self-service deletion | No browser DELETE grant or policy on businesses; no deletion endpoint/UI. Document that business deletion cascades operational data and Auth-user deletion may be restricted by historical references. | Anonymous/authenticated DELETE and direct RPC attempts denied; offboarding runbook reviewed separately. |

## 3. Migration work sequence

1. **Source freeze and reconciliation:** capture exact current frontend query/mutation inventory and authoritative definitions of the business RPCs and triggers. Resolve any mismatch between source, docs and schema.
2. **Core schema:** create the ten app tables, constraints and indexes in dependency order. Apply the approved positive selling-price constraint. Keep business deletion unavailable to browser roles.
3. **Triggers:** implement and test `set_updated_at()` and the Auth-user profile trigger with fixed search paths and narrow ownership/execute boundaries.
4. **Private authorization helpers:** implement `has_business_role` and onboarding helper dependencies in the non-exposed `private` schema.
5. **RLS:** enable RLS on every application table; create policies from the approved tenant/role matrix. Do not mistake policies for grants.
6. **Privileges/default ACLs:** determine the actual migration object owner in a clean Supabase project; revoke dangerous browser privileges including TRUNCATE, REFERENCES and TRIGGER; apply only creator-specific default ACL changes that the actual role is authorized to make; verify effective privileges.
7. **Transactional RPCs:** implement checkout, save, void, archive and onboarding with fixed search paths, explicit identity/role checks, tenant predicates, audit records and narrow EXECUTE ACLs. Do not copy unreviewed production bodies blindly.
8. **Frontend integration:** wire archive RPC and multi-shop onboarding; remove restore UI/call; reconcile all direct reads/writes with the grant matrix.
9. **Disposable-project acceptance:** execute migrations and the full owner/manager/cashier/anonymous/cross-tenant, concurrency, rollback and effective-privilege tests in a disposable customer-like project.
10. **Release packaging:** only after acceptance, prepare customer installation instructions and a versioned release. Production `main` remains untouched unless separately authorized.

## 4. Blocking evidence still required before executable migration SQL

The current repository documents the function signatures and behavioral summaries, but does not contain complete authoritative source bodies for all internal RPCs. In particular, checkout, product save and sale void need full source-level reconstruction and review before their clean-kit implementations are written.

The clean-install role/object-owner and default-privilege behavior must also be proven in a disposable Supabase project. The production migration session was not authorized to change `supabase_admin` defaults, and the Kit must not solve this by granting extra role membership.

Additional checks:
- Confirm every index and constraint is represented exactly once.
- Include and test both trigger functions; the core schema draft alone does not include them.
- Reconcile all frontend operations, including dynamically generated calls and product archive.
- Test composite tenant relationships or retain explicit tenant checks wherever product IDs are referenced.
- Ensure private schema usage and function EXECUTE privileges are exactly as intended.
- Keep backup/restore, billing, platform administration, provisioning and customer data outside the initial Kit.

## 5. Safety boundary

This document and the approved decisions are repository planning artifacts only. No SQL has been executed, no production database or Auth configuration has been changed, no backup/cron/Storage resource has been changed, no production application has been deployed, and no merge to `main` has been performed.


---

## 6. Binding authorization-model supersession — 2026-12-30

This section supersedes conflicting implementation wording in the earlier traceability rows.

- The archive RPC is a public SECURITY DEFINER gateway explicitly owned by the dedicated trusted role, with a private implementation if that is the final tested structure. It is **not** a SECURITY INVOKER wrapper. The dedicated role must pass hosted disposable-project feasibility tests and remain NOLOGIN, non-table-owner and NOBYPASSRLS.
- All public business gateways follow the latest trusted-function authorization model and dependency graph. The role must be explicitly assigned; never rely on the migration executor as implicit function owner.
- The membership helper must read membership through a non-recursive root RLS path; no BYPASSRLS or tenant-table ownership shortcut.
- Trusted-role writes require explicit narrow RLS policies. SECURITY DEFINER does not bypass RLS for the proposed NOBYPASSRLS non-owner role.
- Checkout idempotency is now a mandatory release blocker, not merely a future consideration. The public API and browser client must share the caller/business-scoped key and replay contract.
- The frontend gap audit is authoritative for current browser calls and required UI changes: customer-owned Supabase config, no production fallback, remove all backup/restore, archive RPC, checkout `other`, onboarding state, checkout idempotency, and no direct product UPDATE.
- Backup/restore is absent from Kit v1 entirely, including export UI/function, restore UI/function/RPC, grants and resources.
- No implementation or test is implied by this traceability record; all hosted role, RLS, ACL and disposable-project proofs remain pending.

See `REUSABLE-KIT-FRONTEND-TO-API-IMPLEMENTATION-GAP-AUDIT.md`, `REUSABLE-KIT-TRUSTED-FUNCTION-AUTHORIZATION-MODEL.md`, `REUSABLE-KIT-AUTHORIZATION-DEPENDENCY-GRAPH-RECONCILIATION.md` and `REUSABLE-KIT-RPC-BODY-AUTHORIZATION-GAP-REGISTER.md`.

**Status remains NOT INSTALL-READY.**
