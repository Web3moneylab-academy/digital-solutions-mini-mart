# Mini-Mart Control V3 — Product Requirements and Acceptance

**Status:** Product decisions approved; implementation not authorized.
**Branch:** `product-kit-foundation`
**Document type:** Product requirements and acceptance baseline.
**Related specification:** `docs/MINI-MART-CONTROL-V3-FRONTEND-REMEDIATION-AND-ACCEPTANCE-SPECIFICATION.md`

## 1. Purpose

This document consolidates the user's approved product direction and six policy decisions for Mini-Mart Control V3. It is the product-level reference for subsequent architecture, detailed design, implementation planning and acceptance.

The requirements below do not prove that the current application or database satisfies them. Existing frontend and database behavior must be assessed separately.

## 2. Product vision and tenancy model

Mini-Mart Control V3 is a reusable multi-business mini-mart management product.

- Multiple independent businesses must be able to register and use the platform.
- Each business operates within its own tenant/business boundary.
- Products, sales, sale items, expenses, staff, reports, inventory movements, audit history and backups must be scoped to the correct business.
- A user may have access to one or more businesses only through explicit membership.
- A user's role and permissions must be evaluated in the context of the selected business.
- Cross-business access must be denied by default, including through direct API/RPC calls, guessed identifiers, exports and restore payloads.
- No tenant may rely on client-side business IDs, hidden controls or browser filtering as a security boundary.

**Acceptance criteria**
1. A user belonging to Business A cannot read, modify, export or restore Business B data by changing browser state or directly calling an API.
2. A user with no membership cannot access a business's protected records.
3. Business selection changes the active context without leaking cached data from the previously selected business.
4. Business-scoped records and operations are attributable to the correct business.
5. Server-side authorization is tested for anonymous, non-member, wrong-business and valid member scenarios.

## 3. Approved role and access policy

The following decisions are approved:

| Capability | Staff | Manager | Owner |
|---|---|---|---|
| View own sales | Yes | Yes | Yes |
| View all staff sales | No | Yes | Yes |
| View own expenses | Yes | Yes | Yes |
| View all expenses | No | Yes | Yes |
| Add, edit and archive products | No | Yes | Yes |
| Void completed sales | No | Yes, with mandatory reason and audit trail | Yes |
| Change critical shop settings | No | No | Yes |
| Export complete backup | No | No | Yes |
| Restore backup | No | No | Yes |
| Manage business membership and roles | No | Not approved; owner-only baseline pending detailed policy | Yes |

Additional requirements:
- Staff visibility is limited to their own sales and expenses.
- Managers and owners may view shop-wide sales and expenses.
- The staff visibility rule applies to list queries, detail views, reports, exports and direct record access.
- Manager void operations require a reason and an audit trail.
- Backup export and restore are owner-only.
- Critical shop settings are owner-only.
- The database/API must enforce permissions. Frontend checks are presentation only.

**Not yet decided:** whether staff may create or edit expense records; whether managers may invite staff or manage non-critical settings; detailed read access for product costs, margins and audit events; and the exact definition/list of critical settings. These must be resolved before the relevant implementation.

## 4. Inventory and stock movement ledger

A complete stock movement ledger is mandatory for the first release.

Every stock quantity change must create a corresponding movement record. No direct stock edit may bypass ledger recording.

Required movement categories include:
- Opening stock.
- Purchases and restocking.
- Sale deductions.
- Stock restoration resulting from a valid sale void.
- Damaged or expired goods.
- Manual corrections and authorized adjustments.

Each movement must preserve, at minimum:
- Business and product identifiers.
- Actor responsible for the movement.
- Server-authoritative timestamp.
- Quantity delta and movement type.
- Reason or explanatory note where applicable.
- Source transaction/reference where applicable.
- Sufficient immutable context to investigate and reconcile the change.

Current stock must be reconcilable against the movement history. Checkout deductions and void reversals must be atomic and repeat-safe. A duplicate void must not restore stock twice.

**Acceptance criteria**
1. Each supported stock-changing workflow writes exactly one valid movement for the intended change.
2. Failed transactions do not leave stock and ledger records inconsistent.
3. Concurrent sales cannot oversell stock.
4. A repeated checkout request or void cannot duplicate stock movement.
5. A reconciliation report can explain the current quantity from opening stock plus all subsequent movements.
6. The audit view can identify who changed stock, when, by how much and why.

## 5. First-release payment model

The user approved the following payment capabilities:

### 5.1 Cash
- Capture the amount tendered.
- Calculate and display change due.
- Reject insufficient tender for a sale represented as fully paid.
- Preserve the sale total, tendered amount and change calculation.

### 5.2 POS
- Allow staff to record a POS payment.
- Preserve amount, actor, timestamp and any supplied transaction reference.
- A staff-entered POS record is not independently verified settlement.

### 5.3 Bank transfer
- Allow staff to record a bank-transfer payment.
- Preserve amount, actor, timestamp and any supplied transfer reference.
- A staff-entered transfer is not independently verified settlement.

### 5.4 Split payments
- Support a sale paid through multiple supported payment components.
- Preserve each component's method, amount, actor, timestamp and supplied reference.
- Payment allocations must reconcile to the sale amount under the agreed rounding rules.

### 5.5 Payment status and receipts
- Distinguish staff-recorded payments from independently verified settlement.
- Never label a transfer or POS entry as verified/settled without independent verification evidence.
- Define consistent receipt wording for recorded, pending, partially paid, verified, refunded and voided states before implementation.

**Acceptance criteria**
1. Cash tender and change are correct for exact, excess and insufficient tender.
2. Split payment components sum to the required amount without rounding drift.
3. Staff-recorded transfer/POS entries remain visibly distinct from verified settlement.
4. Payment records reconcile to the sale amount and preserve audit attribution.
5. Retries cannot duplicate payment components or sales.

**Still requiring detailed design:** partial payments, refunds, settlement-provider integrations, supported currencies, tax/discount ordering and rounding policy.

## 6. Backup and restore policy

Backup export and restore are owner-only.

The approved backup must include:
- Active and archived products.
- Complete historical sales and sale items.
- Expenses.
- Complete stock movement history.
- Audit history.

The backup format must be versioned and include a manifest with business identity, export timestamp, schema version and declared record counts.

Restore must:
- Validate file size, schema version, structure, record counts and required fields.
- Validate that the backup belongs to the authorized business.
- Validate record relationships and references before writing.
- Reject malformed, unsupported, cross-business or tampered payloads.
- Execute atomically or provide a demonstrably safe rollback strategy.
- Handle duplicate/repeated restore attempts deterministically.
- Report inserted, skipped and rejected records clearly.
- Be enforced as owner-only by the server/API, not only by hiding the UI control.

Untrusted backups must not be allowed to overwrite authentication credentials, secrets, privileged membership/role assignments or other protected identity fields. Any exclusions from the backup must be documented, including how omitted settings, receipts or idempotency metadata are handled.

**Acceptance criteria**
1. Export counts reconcile with complete server-side counts, including archived products and all history.
2. Manager and staff direct API/RPC attempts to export or restore are denied.
3. Wrong-business and malformed backups are rejected before writes.
4. Restore is atomic under injected failure.
5. Repeating a restore has deterministic, documented behavior.
6. The restored data preserves referential integrity and can be reconciled with the source manifest.

## 7. Cross-cutting security and integrity requirements

- Server-side authorization and tenant isolation are mandatory.
- RLS, RPC/function grants, ownership and transaction boundaries require review.
- Client-side role checks are never the sole authorization control.
- Checkout must use a unique idempotency key and atomic stock handling.
- Sale-time unit price and unit cost snapshots must preserve historical profit calculations.
- Voids must preserve the original transaction and audit history.
- Sign-out and business/account switching must clear all cached business-specific state and prevent late responses from repopulating it.
- Reports must use complete server-side aggregation rather than totals from a capped browser data set.
- Business date calculations must use the business's validated IANA timezone.
- CSV export must neutralize spreadsheet formula injection, including whitespace/control-prefixed values.
- Invitation/password flows must be isolated from dashboard/report initialization.
- User feedback must distinguish transaction success from a subsequent refresh failure.

## 8. Release acceptance gates

Release remains blocked until evidence is recorded for each applicable gate:

- **A1 — Tenant isolation:** independent businesses cannot access each other's records or operations.
- **A2 — Role enforcement:** approved staff/manager/owner rules are enforced server-side.
- **A3 — Checkout integrity:** idempotency, concurrency and atomic stock changes pass.
- **A4 — Inventory ledger:** every stock movement is recorded and reconciles.
- **A5 — Reporting:** aggregates are complete and use business timezone boundaries.
- **A6 — Payment integrity:** tender/change, split payments, references and verification states reconcile.
- **A7 — Backup/restore:** complete owner-only export and safe owner-only restore pass.
- **A8 — Historical integrity:** cost snapshots, voids and audit history remain correct.
- **A9 — Session lifecycle:** sign-out, account switching and invitation flows do not leak state.
- **A10 — Export safety:** CSV formula-injection and malformed-data cases are handled.
- **A11 — Disposable-environment validation:** relevant tests pass in a non-production environment matching the hosted database version and platform behavior.
- **A12 — Production authorization:** separate explicit approval is obtained for any production change or deployment.

No acceptance gate is marked passed by this document. No tests have been run.

## 9. Open product decisions and design questions

These are not to be inferred silently:
1. May staff create/edit expenses, or only view their own?
2. May managers invite staff or change non-critical settings?
3. Which exact settings are classified as critical?
4. Which product-cost, margin and audit fields may staff see?
5. Are partial payments and refunds in the first release?
6. Which currency/currencies, tax rules, discount ordering and rounding rules apply?
7. Which operational metadata beyond the approved records is included in backups?
8. What is the retention policy for audit and stock movement history?

Resolve these before designing the affected workflows.

## 10. Explicit authorization and stop conditions

This is a documentation-only product requirements artifact. It does not authorize:
- application or executable code changes;
- SQL creation or execution;
- Supabase/database connection, inspection or mutation;
- test code, test execution, dependency installation or CI/workflow changes;
- production changes, merge or deployment;
- paid infrastructure or external service commitments.

The separate v2.3 permission-catalog parser implementation remains blocked pending its exact approval. This V3 product approval does not grant that approval. Any implementation must receive a new, explicit authorization describing its precise scope and target environment.

## 11. Approved decision record

1. **Multi-business product:** approved. Independent shops register and manage their own isolated data.
2. **Manager permissions:** approved. Managers may add/edit/archive products and void sales with a reason and audit trail. Backup restore and critical settings remain owner-only.
3. **Staff data visibility:** approved. Staff see only their own sales and expenses; managers and owners see shop-wide records.
4. **Inventory ledger:** approved. A complete stock movement ledger is mandatory in the first release.
5. **Payment model:** approved. Cash tender/change, staff-recorded POS and bank transfer, split payments, and clear distinction between recorded and independently verified settlement.
6. **Backup policy:** approved. Active/archived products, complete sales and sale items, expenses, stock movements and audit history; export and restore owner-only with business and integrity validation.

**Decision status:** All six requested product-policy decisions are resolved. Open detailed-design questions remain as listed in Section 9.
