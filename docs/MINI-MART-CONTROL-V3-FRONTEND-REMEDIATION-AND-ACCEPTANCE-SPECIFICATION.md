# Mini-Mart Control V3 — Frontend Remediation and Acceptance Specification

**Status:** Proposed review specification; not approved implementation.
**Target branch:** `product-kit-foundation`
**Scope:** Documentation only. Review of the user-supplied Mini-Mart Control V3 HTML/JavaScript.
**Authority boundary:** This document does not authorize application code, SQL, tests, dependency changes, CI/workflow changes, Supabase/database access, production changes, merge, or deployment.

## 1. Review basis and confidence

This specification is based on a static review of the HTML, CSS, and JavaScript pasted for Mini-Mart Control V3. The source references the production Supabase project but no connection was made and no database objects or runtime behavior were inspected.

Findings are classified as:

- **Confirmed in supplied frontend:** directly visible in the pasted source.
- **Database verification required:** a material risk whose actual control may exist inside an RPC, trigger, constraint, RLS policy, or database configuration not supplied.
- **Design decision required:** expected behavior must be agreed before implementation.

A frontend observation is not proof that the database lacks a corresponding safeguard.

## 2. Release position

**Recommendation: do not treat the supplied V3 frontend as production-ready until the blocker items in Section 4 have been verified and accepted.**

The following are confirmed frontend limitations:
1. Client-side role checks and hidden controls are used for presentation; they cannot be the authorization boundary.
2. Sales and expenses are each loaded with a fixed 500-row limit, while reports are calculated from those in-memory arrays.
3. Date grouping uses the browser's local timezone rather than the business timezone field.
4. The export function exports only records currently loaded in the browser, and products are fetched only where `is_active = true`.
5. The sign-out handler does not clear all user/business-specific in-memory state.
6. The invite password handler changes report date fields and invokes report rendering before invitation validation.
7. The restore UI hides the restore button for non-owners, but the restore function itself permits `canManage()` (owner or manager).
8. Backup validation checks only a small set of top-level properties before submitting the payload to the restore RPC.

The following are not confirmed defects until database evidence is reviewed:
- Whether checkout is idempotent.
- Whether stock decrement is atomic and concurrency-safe.
- Whether RLS correctly restricts records by business and role.
- Whether voiding restores stock exactly once and preserves immutable audit evidence.
- Whether restore validates ownership, references, duplicates, payload limits and atomicity.
- Whether sale-item cost snapshots are immutable and used for historical gross profit.

## 3. Required evidence before implementation

For every database-dependent item, collect and review:
- Exact function name, signature, owner, SECURITY DEFINER/INVOKER status, search_path, execute grants and function body.
- Relevant table definitions, constraints, indexes, triggers and foreign keys.
- RLS enabled/forced status and complete policies for each affected table.
- Role and membership model, including owner, manager and staff permissions.
- Existing audit/event records and transaction semantics.
- A disposable test environment matching the hosted PostgreSQL major version and relevant Supabase behavior.

Do not query or change the production project as part of this documentation-only phase.

## 4. Prioritized remediation register

### V3-01 — Server-enforced authorization
**Priority:** Blocker
**Classification:** Database verification required

The frontend's `canManage()`, hidden tabs, hidden buttons and client-supplied `BUSINESS_ID` are user-interface controls only. An authenticated user can call the Supabase API directly or alter browser JavaScript.

**Required outcome**
- Every read/write path enforces authenticated identity, business membership, business scope and permitted role at the database boundary.
- RPCs independently validate the caller and requested business; they do not trust a business ID or role supplied by the browser.
- Staff, manager and owner capabilities are defined explicitly for products, expenses, sales, voids, reports, exports, settings and restore.
- RLS policies do not rely on frontend visibility and do not introduce recursive membership-policy dependencies.
- Privileged functions use a reviewed ownership, search_path and execute-grant model.

**Acceptance evidence**
- Policy/function inventory with exact definitions and grants.
- Negative tests for unauthenticated, non-member, wrong-business, staff, manager and owner callers.
- Direct API attempts demonstrate that hiding a control is not required to protect the data.

### V3-02 — Checkout idempotency and atomic stock control
**Priority:** Blocker
**Classification:** Database verification required

The frontend sends `checkout_sale` with business ID, items, payment method and null amount-paid. It does not send an idempotency key. Browser stock checks cannot prevent concurrent overselling.

**Required outcome**
- Define a client-generated unique checkout request key scoped to the business and authenticated cashier.
- Persist and enforce uniqueness transactionally so retries return the original result rather than creating a second sale.
- Validate product ownership, active status, quantities, prices and stock on the server.
- Lock or atomically condition stock updates so concurrent checkouts cannot sell more than available inventory.
- Create sale, sale items, stock movements and audit records in one transaction.
- Define behavior for timeout after commit, duplicate request, stale cart, product price change and insufficient stock.

**Acceptance evidence**
- Function definition and unique constraint/index.
- Concurrent checkout test with limited stock.
- Retry-after-timeout test proving one sale and one stock decrement.
- Negative tests for inactive, foreign-business and insufficient-stock products.

### V3-03 — Complete reporting data and server-side aggregation
**Priority:** Blocker
**Classification:** Confirmed frontend limitation

The `loadAll()` queries load at most 500 sales and 500 expenses. Dashboard and reports then aggregate only those loaded rows. Older records can be silently omitted.

**Required outcome**
- Use date-bounded server-side aggregation for revenue, cost of goods, gross profit, expenses, voids and payment-method totals.
- Paginate detail tables independently from summary calculations.
- Clearly distinguish a complete aggregate from a partial page of detail rows.
- Ensure the owner dashboard and staff reports use the same canonical business-date and status rules.
- Provide explicit loading/error states rather than presenting incomplete totals as final.

**Acceptance evidence**
- Test fixture with more than 500 sales and more than 500 expenses in the selected period.
- Reconciled server totals against independently calculated fixture totals.
- Pagination tests proving no missing or duplicated detail rows.

### V3-04 — Business timezone and date boundaries
**Priority:** Blocker
**Classification:** Confirmed frontend limitation

The business record includes a timezone field, but `localDay()` uses the device's local timezone. A staff device in a different timezone can group sales and expenses into different business days.

**Required outcome**
- Define one authoritative business timezone using a validated IANA timezone identifier.
- Define business-day boundaries using that timezone, including daylight-saving transitions where applicable.
- Use server-side date filtering/aggregation with explicit inclusive/exclusive timestamp boundaries.
- Keep display formatting separate from business-date classification.

**Acceptance evidence**
- Tests with devices configured to different timezones.
- Tests around midnight and daylight-saving boundary dates for supported zones.
- Reconciliation of a single transaction to the same business date on every device.

### V3-05 — Complete, versioned backup and safe restore
**Priority:** Blocker
**Classification:** User-approved requirement + confirmed frontend limitation + database verification required

The export serializes only currently loaded arrays. Product loading filters to active products; sales and expenses are limited to 500. The payload has no schema version. Restore checks only business ID and three arrays before calling an RPC.

**Required outcome**
- Define a versioned backup format with schema version, export timestamp, business identity and declared record counts.
- Export active and archived products, complete historical sales and sale items, expenses, the complete stock movement ledger and audit history.
- Backup export and restoration are owner-only; managers and staff must be denied by server-side authorization as well as the UI.
- Include business identity and the records required to preserve referential integrity, while excluding secrets, authentication credentials and privileged membership/role changes unless a separately reviewed design explicitly permits them.
- Document any excluded operational records, including settings, receipts and idempotency metadata, and define how restore handles them safely.
- Validate file size, record counts, types, required fields, relationships, business ownership and supported schema version before any writes.
- Restore atomically, with deterministic duplicate handling and a complete summary of inserted, skipped and rejected records.
- Prevent restoring privileged identity/membership or audit fields from untrusted payloads unless a separately approved import design explicitly allows them.
- Define backup compatibility, rollback, partial-failure and repeat-restore behavior.

**Acceptance evidence**
- Backup manifest/schema and version compatibility policy.
- Export completeness reconciliation against server-side counts.
- Malformed, oversized, wrong-business, duplicate and cross-business payload tests.
- Repeat-restore and injected-failure tests proving deterministic and atomic outcomes.
- Owner/manager/staff authorization tests proving export and restore are owner-only.

### V3-06 — Align restore authorization
**Priority:** High
**Classification:** Confirmed frontend inconsistency

The restore button is hidden unless `role === 'owner'`, but `restoreBackupFile()` checks `canManage()`, which allows owner or manager.

**Required outcome**
- Agree whether restore is owner-only or owner-and-manager.
- Apply the same rule in UI presentation and server-side authorization.
- Never rely on the UI check as the enforcement mechanism.

**Acceptance evidence**
- Written role matrix.
- Direct RPC/API tests for each role.
- UI and backend behavior agree.

### V3-07 — Clear account-specific state on sign-out/account switch
**Priority:** High
**Classification:** Confirmed frontend limitation

The sign-out handler clears only `user` and displays the login view. Cart and previously loaded business data remain in JavaScript memory.

**Required outcome**
- Clear cart, products, sales, expenses, members, business, role, editing state, staff detail state and report selections on sign-out.
- Reset state before bootstrapping a different account or business.
- Prevent late asynchronous responses from a previous session from repopulating the new session's UI.
- Ensure sign-out errors are surfaced and session state is handled consistently.

**Acceptance evidence**
- Sign out with a non-empty cart and sign in as another account.
- Switch between accounts with different business memberships.
- Simulate delayed requests completing after sign-out.

### V3-08 — Historical cost and profit integrity
**Priority:** High
**Classification:** Database verification required

Gross profit is computed from sale-item `unit_price`, `unit_cost` and quantity. Correct historical reporting requires immutable transaction-time cost and price snapshots.

**Required outcome**
- Store the actual unit selling price and unit cost used for each completed sale line.
- Do not recalculate historical profit from the current product record.
- Define discounts, refunds, taxes, rounding, fractional quantities and cost adjustments.
- Define whether expenses include owner withdrawals, stock purchases and capital expenditure, so the net figure is not misleading.
- Label the displayed figure as estimated net profit if it is not a complete accounting profit measure.

**Acceptance evidence**
- Change product cost after a sale and prove the historical sale profit remains unchanged.
- Tests for discounts, rounding, voids and supported adjustment types.
- Reconciliation against an agreed accounting formula.

### V3-09 — Void-sale invariants and audit trail
**Priority:** High
**Classification:** Database verification required

The frontend calls `void_sale` with a reason and then reports that stock was restored. The database must guarantee the operation is authorized, atomic and repeat-safe.

**Required outcome**
- Only authorized roles can void a completed sale.
- A void reason is mandatory and retained in an append-only or otherwise tamper-resistant audit history.
- Sale status transition and stock restoration occur exactly once in one transaction.
- A second void attempt cannot restore stock again.
- Voids retain original sale details and are excluded from completed revenue/profit totals consistently.

**Acceptance evidence**
- Function, trigger, constraint and policy review.
- Duplicate and concurrent void tests.
- Reconciliation of sale status, stock movements and audit history.

### V3-10 — Inventory movement ledger
**Priority:** Blocker for first release
**Classification:** User-approved requirement

The current UI allows stock quantity to be edited through `save_product`, but no movement ledger is visible in the supplied frontend. The user approved a complete stock movement ledger for the first release.

**Required outcome**
- Every stock change must create a movement record; no direct quantity edit may bypass the ledger.
- Record opening stock, purchases/restocks, checkout deductions, void reversals, corrections, damaged/expired goods and authorized adjustments.
- Store actor, timestamp, business, product, quantity delta, reason and source transaction.
- Derive or reconcile current stock against the movement ledger.

**Acceptance evidence**
- Agreed movement types and role matrix.
- Reconciliation test from opening stock through sales, voids and adjustments.
- Audit report showing who changed stock and why.

### V3-11 — CSV formula-injection hardening
**Priority:** High
**Classification:** Confirmed improvement required

The two CSV exporters prefix values beginning directly with selected formula characters. Spreadsheet parsing can be affected by leading whitespace/control characters and application-specific behavior.

**Required outcome**
- Centralize CSV cell encoding.
- Neutralize formula-leading values after accounting for leading whitespace/control characters.
- Quote and escape cells consistently.
- Preserve legitimate values and test supported spreadsheet applications.

**Acceptance evidence**
- Tests for values beginning with `=`, `+`, `-`, `@`, tabs, CR/LF and leading spaces.
- Tests for embedded quotes, commas and newlines.

### V3-12 — Invitation flow separation and validation
**Priority:** Medium
**Classification:** Confirmed frontend defect

`saveInvitePassword()` currently sets report date fields and invokes `renderReport()` before checking the invitation session. Those operations are unrelated to invitation password setup.

**Required outcome**
- Keep invite handling isolated from dashboard/report initialization.
- Validate invitation/session state before password update.
- Define expired, reused, malformed and already-authenticated invitation behavior.
- Do not expose whether unrelated account addresses exist.

**Acceptance evidence**
- Valid, expired, malformed and reused invitation tests.
- Password mismatch and minimum policy tests.
- No dashboard/report DOM dependency in invitation-only flow.

### V3-13 — Payment capture and receipt semantics
**Priority:** Blocker for first release
**Classification:** User-approved requirement

The checkout request sends `p_amount_paid: null`; the UI records a payment method but has no tendered amount, change-due or settlement reference flow. The user approved support for cash tender/change, staff-recorded POS and bank transfer, split payments, and an explicit distinction between recorded and independently verified settlement.

**Required outcome**
- Cash payments must capture amount tendered and calculate change due; reject an insufficient tender amount for a fully paid cash sale.
- Support POS and bank-transfer payments as staff-recorded payment methods unless a genuine provider/bank verification integration confirms settlement.
- Support split payments across the enabled methods and require payment allocations to reconcile to the sale amount under the agreed rounding rules.
- Represent payment status explicitly so `recorded` is never displayed as `verified` or `settled` without independent evidence.
- Preserve payment method, amount, actor, timestamp and any supplied reference for each payment component.
- Define refunds, partial payments and receipt status consistently before implementation.

**Acceptance evidence**
- Agreed payment state model and receipt wording.
- Tests for each supported payment method and edge case.
- Reconciliation between payment records and sale totals.

### V3-14 — Consistent operation feedback and recovery
**Priority:** Medium
**Classification:** Confirmed improvement required

Some operations use browser alerts while others use message regions. A committed transaction followed by a failed refresh may be confusing to the user.

**Required outcome**
- Standardize success, validation, permission, network and server-error feedback.
- Separate transaction outcome from subsequent refresh outcome.
- Disable duplicate submissions while a request is in flight, without treating client disabling as idempotency.
- Provide a safe way to refresh/reconcile after an uncertain network result.

**Acceptance evidence**
- Simulated network interruption before and after server commit.
- Tests for duplicate clicks and failed refresh after successful mutation.
- Clear status messaging for every primary action.

## 5. Proposed role matrix for review

This role policy incorporates the user-approved decisions recorded below; rows still marked proposed remain undecided.

| Capability | Staff | Manager | Owner |
|---|---:|---:|---:|
| View sale screen and create sales | Proposed yes | Proposed yes | Yes |
| View own sales | Yes | Yes | Yes |
| View all staff sales | No | Yes | Yes |
| Record expenses | Proposed yes | Proposed yes | Yes |
| View all expenses | No | Yes | Yes |
| Add/edit/archive products | No by default | Yes | Yes |
| Void completed sales | No by default | Yes, with a mandatory reason and audit trail | Yes |
| Change critical shop settings | No | No | Yes |
| View owner dashboard | No | Proposed yes | Yes |
| Export business-wide backup | No by default | No by default | Proposed yes |
| Restore backup | No | No | Yes |
| Manage membership/roles | No | No by default | Proposed yes |

Every proposed permission must be confirmed against the business's operating model before implementation. Database policies and RPCs must enforce the accepted matrix.

## 6. Required test plan before release

The following test groups are required in a disposable environment before production approval:

1. **Authorization:** anonymous, wrong-business, non-member, staff, manager, owner, direct API/RPC bypass.
2. **Checkout:** concurrent last-item sales, duplicate request key, retry after timeout, stale price, inactive product, insufficient stock.
3. **Void:** unauthorized void, missing reason, duplicate void, concurrent void, stock restoration exactly once.
4. **Reporting:** more than 500 records, empty period, mixed statuses, business timezone, month/year boundaries, pagination.
5. **Profit:** historical cost snapshot, discounts, rounding, voids and expenses.
6. **Backup/restore:** full export, archived products, malformed file, wrong business, oversized file, duplicates, repeat restore, rollback on failure.
7. **Session lifecycle:** sign-out with cart, account switching, expired session, invitation completion, stale asynchronous response.
8. **CSV:** formula injection, whitespace/control prefixes, quotes, commas and multiline fields.
9. **Inventory:** every supported stock movement and ledger reconciliation.
10. **Payment:** cash tender/change, POS, transfer, settlement state and receipt wording.

## 7. Proposed release gates

A release should remain blocked until all applicable gates are evidenced:

- **G1:** Database authorization and RLS review accepted.
- **G2:** Checkout idempotency and atomic stock behavior accepted.
- **G3:** Reporting completeness and business timezone accepted.
- **G4:** Backup/restore completeness, safety and authorization accepted.
- **G5:** Historical cost, void and inventory ledger invariants accepted.
- **G6:** Session lifecycle and invitation handling accepted.
- **G7:** CSV, payment semantics and operational feedback accepted.
- **G8:** Disposable-environment tests pass and evidence is recorded.
- **G9:** Separate explicit authorization is granted for any production change or deployment.

No gate is marked passed by this specification. No test has been run.

## 8. Decisions required before implementation

1. **RESOLVED — Reusable multi-business product.** The user approved option B: multiple independent shops must be able to register and use the platform, with each business's products, sales, expenses, staff, reports and backups isolated from other businesses. Business-level data isolation and server-enforced authorization are foundational requirements. This is a product-direction decision only; it does not authorize implementation or any database/production activity.
2. **RESOLVED — Manager permissions for products, voids, restore and critical settings.** Managers may add, edit and archive products and void completed sales with a mandatory reason and audit trail. Backup restoration and changes to critical shop settings are owner-only. Staff cannot perform these manager/owner actions. Server-side authorization must enforce these rules; hiding controls is not sufficient. This approval is a product-policy decision only and does not authorize implementation or database/production activity.
3. **RESOLVED — Staff data visibility.** Staff may view only their own sales and expenses. Managers and owners may view shop-wide sales and expenses, including staff records. Enforce this restriction at the database/API boundary for list, detail, export, reporting and direct record access; client-side filtering alone is insufficient. This is a product-policy decision only and does not authorize implementation or database/production activity.
4. **RESOLVED — Complete stock movement ledger for first release.** Every stock change must be recorded, including opening stock, purchases/restocks, sale deductions, void reversals, damaged/expired goods and manual corrections/adjustments. Each movement must retain business, product, actor, timestamp, quantity delta, reason/type and source transaction where applicable. Current stock must be reconcilable against the ledger. No direct stock quantity edit may bypass ledger recording. This is a product requirement decision only and does not authorize implementation or database/production activity.
5. **RESOLVED — First-release payment model.** The user approved cash payments with amount tendered and change due; POS and bank-transfer payments recorded by staff; split payments across supported methods; and explicit payment status distinguishing staff-recorded payments from independently verified settlement. A transfer or POS entry must not be labelled verified/settled without actual verification evidence. Payment allocations must reconcile to the sale amount. This is a product requirement decision only and does not authorize implementation or database/production activity.
6. **RESOLVED — Backup scope and authorization.** The user approved a complete backup containing active and archived products, complete sales and sale items, expenses, stock movement history and audit history. Both export and restore are owner-only. Restore must validate business ownership and backup integrity before writing. Server-side authorization must enforce owner-only access. Secrets, authentication credentials and privileged membership/role changes must not be imported from an untrusted backup; any other exclusions must be explicitly documented. This is a product requirement decision only and does not authorize implementation or database/production activity.

These are product-policy questions; do not silently infer answers from current UI behavior.

## 9. Explicit scope and stop conditions

This document is a review artifact only. It does not:
- change frontend or backend code;
- create or execute SQL;
- inspect or connect to Supabase;
- run tests or CI;
- install dependencies;
- change RLS, functions, triggers, schema or data;
- change production behavior;
- merge or deploy any branch.

The existing v2.3 parser implementation remains separately blocked pending its exact approval. This V3 frontend review does not grant that approval. CI/workflow changes also require separate authorization.

**Next permitted step:** collect the relevant schema/function/policy definitions from an approved non-production evidence source or obtain reviewer decisions on the product-policy questions. Implementation requires separate explicit approval for its exact scope.
