# Mini-Mart Control V3 — Remediation Specification

**Status:** Proposed review specification; not implementation approval.  
**Target branch:** `product-kit-foundation`  
**Source reviewed:** User-supplied standalone HTML/CSS/JavaScript for “Mini-Mart Control V3 · Digital Solutions”.  
**Review type:** Static frontend source review only.  
**Database evidence:** Not inspected. Supabase schema, RLS policies, RPC definitions, triggers, grants, and deployed function bodies remain unverified.

## 1. Purpose and authority

This document converts the static review findings into traceable remediation requirements and acceptance criteria. It is intended to guide a later, separately authorized implementation and verification plan.

This document does **not**:
- authorize edits to application code, SQL, migrations, database functions, policies, triggers, or grants;
- authorize Supabase/database access or live verification;
- authorize tests, dependency changes, CI/workflow changes, production changes, merge, or deployment;
- establish that any listed backend vulnerability is present;
- replace the existing v2.3 permission-catalog decisions or authorize the blocked v2.3 parser.

All proposed changes must preserve existing Academy infrastructure, student accounts, certificates, payment records, and payment integrations unless separately authorized.

## 2. Evidence classification

Use these classifications throughout the review:

- **Frontend-confirmed:** directly visible in the supplied source.
- **Backend-verification-required:** frontend behavior raises a material risk, but the actual control may exist in an RPC, RLS policy, trigger, constraint, or grant not supplied.
- **Business-rule decision:** expected behavior is not fully specified and must be agreed before implementation.
- **Not assessed:** cannot be concluded from the supplied source.

A client-side role check is never proof of server-side authorization. Conversely, the presence of a Supabase RPC call does not prove that the RPC is secure or atomic.

## 3. Release blockers

### V3-R01 — Server-enforced business and role authorization

**Classification:** Backend-verification-required  
**Frontend locations:** `canManage()`, `boot()`, `saveBusinessSettings()`, `saveProduct()`, `deactivateProduct()`, `voidSale()`, `restoreBackupFile()`, direct table reads/writes.

**Finding:** The browser hides controls and checks `role`, but browser code is modifiable and requests can be made directly to Supabase. These checks are usability controls only.

**Requirement:**
1. Every privileged RPC and direct table mutation must derive the authenticated actor from the server-side auth context.
2. The server must verify membership in the exact target business and the required role for that operation.
3. The server must not trust a caller-supplied user ID, role, business name, or UI state as proof of authority.
4. Read policies must explicitly define which roles may read products, sales, sale items, expenses, member records, business settings, and backup data.
5. Keep owner-only restore distinct from manager permissions unless a documented business decision changes that rule.
6. Deny by default when membership is absent, ambiguous, revoked, or inconsistent.

**Acceptance evidence:** A role/action matrix; reviewed definitions for every referenced RPC; RLS policy and grant inventory; negative tests showing direct unauthorized requests fail for staff, managers, non-members, and cross-business IDs. Do not infer success from hidden buttons.

### V3-R02 — Checkout idempotency and atomic stock control

**Classification:** Frontend-confirmed request gap; backend-verification-required for actual vulnerability  
**Frontend locations:** `checkout()`, `addCart()`, `changeQty()`; RPC `checkout_sale`.

**Finding:** The client submits a checkout without a visible idempotency key. Stock availability is checked against a browser snapshot. Concurrent cashiers or retries can race unless the database function independently handles them.

**Requirement:**
1. Define a client-generated checkout request ID with sufficient uniqueness and persist it across retry attempts for the same logical checkout.
2. Enforce uniqueness server-side within the appropriate business scope.
3. Repeating the same request ID with the same canonical payload must return the original outcome, not create another sale.
4. Reusing the request ID with a different payload must fail safely.
5. The database transaction must validate product ownership, active status, quantity, price/cost snapshot rules, and available stock at transaction time.
6. Stock decrement, sale header, sale items, and audit event must commit atomically or roll back together.
7. Concurrent sales for the last units must not oversell.
8. Client timeout after server commit must be recoverable by retrying the same request ID.

**Acceptance evidence:** Transaction design; unique constraint or equivalent idempotency ledger; tests for double-click, retry after timeout, same-key/different-payload, simultaneous last-unit sales, mixed valid/invalid items, and rollback on injected failure.

### V3-R03 — Complete and trustworthy reporting data

**Classification:** Frontend-confirmed  
**Frontend locations:** `loadAll()`, `getDay()`, `getRange()`, `renderReport()`, `renderOwnerDashboard()`, `renderStaffDetail()`, `csv()`, `exportStaffReport()`, `backup()`.

**Finding:** Sales and expenses are loaded with `.limit(500)`, then browser-side calculations treat the loaded subset as the full period. Once a business exceeds the limit, totals and exports may be incomplete without a visible warning.

**Requirement:**
1. Use server-side aggregation for financial totals and date-range reports, or implement deterministic pagination that proves the full requested range was retrieved.
2. Apply business ID, status, and date filters consistently on the server.
3. Return explicit completeness metadata, such as pagination cursor, total count, or report completeness status.
4. Do not label a partial result as a complete report or backup.
5. Define whether voided sales are excluded from revenue and how voids, refunds, discounts, and adjustments affect historical reports.
6. Ensure CSV exports are generated from the same complete, authorized dataset as the displayed report.

**Acceptance evidence:** Reconciliation against database totals for ranges with more than 500 records; boundary tests across pages; voided-sale and refund cases; proof that partial data is clearly marked or rejected.

### V3-R04 — Business timezone and business-date semantics

**Classification:** Frontend-confirmed  
**Frontend locations:** `localDay()`, `today()`, `getDay()`, `getRange()`, `dateOffset()`, report presets, staff date filters.

**Finding:** Date grouping uses the device's local timezone. The loaded business record includes `timezone`, but the code does not use it for business-day calculations. A staff device in a different timezone can produce inconsistent daily totals.

**Requirement:**
1. Define the business timezone as the authoritative timezone for business-day reports.
2. Convert timestamps to business-local dates using a timezone-aware implementation; do not rely on the device timezone.
3. Define date-range inclusivity and daylight-saving behavior for supported timezones.
4. Ensure report presets (“Today”, “Last 7 days”, “This month”) use the business calendar.
5. Keep stored event timestamps unambiguous (prefer UTC instants) and derive display/report dates from the business timezone.

**Acceptance evidence:** Tests where device timezone differs from business timezone; events around midnight; month/year boundaries; leap day; daylight-saving transitions for any supported timezone.

### V3-R05 — Backup completeness, authorization, and restore safety

**Classification:** Frontend-confirmed export scope gap; backend-verification-required restore controls  
**Frontend locations:** `backup()`, `restoreBackupFile()`, `restoreBackupBtn`, `loadAll()`; RPC `restore_business_backup`.

**Finding:** Export includes only currently loaded products, sales, and expenses. Products are loaded with `is_active=true`; sales and expenses are limited to 500. Therefore the generated file is not a complete cloud backup. The UI describes it as a cloud backup without declaring these omissions.

**Requirement:**
1. Rename the current export to a clearly scoped snapshot unless it is upgraded to a complete export.
2. A complete export must define and include all required business-owned records, including archived products, all sales, all sale items, expenses, and necessary reference metadata.
3. Include a versioned manifest: schema version, export timestamp, business ID, record counts, date coverage, completeness marker, and integrity checksum where appropriate.
4. Enforce export authorization server-side; decide explicitly whether staff may export business-wide records.
5. Restore must be owner-only if that is the chosen policy, enforced server-side.
6. Validate schema version, business identity, record limits, types, numeric bounds, references, ownership, and allowed fields before writes.
7. Restore must be transactional or use a documented staged process with safe rollback and a clear result report.
8. Define duplicate detection and conflict behavior for every record type. A merge must never silently overwrite existing financial history.
9. Validate that sale items belong to the referenced sale and product/business context; do not trust relationships supplied by JSON.
10. Reject unsupported future versions and malformed/oversized files safely.

**Acceptance evidence:** Export count reconciliation; archived-product inclusion; more-than-500-record test; tampered/cross-business backup rejection; duplicate restore test; partial-failure rollback test; staff-versus-owner authorization tests; explicit restore preview and outcome.

### V3-R06 — Account switching and local state isolation

**Classification:** Frontend-confirmed  
**Frontend locations:** `logoutBtn` handler, module-level state variables, `showLogin()`, `boot()`, `loadAll()`.

**Finding:** Sign-out clears `user` and changes the view, but does not reset the cart and other module-level business data. The same page instance can retain prior-account data after sign-out.

**Requirement:**
1. Centralize session teardown.
2. On sign-out, clear cart, products, sales, expenses, members, business, role, editing state, selected staff details, report state, and any cached user-specific data.
3. Clear sensitive DOM content before another user can access the page.
4. Reset state before booting a different account and do not render the dashboard until its business membership is verified.
5. Handle auth-session expiry and account switching consistently.

**Acceptance evidence:** Sign in as business A, add items and load records, sign out, sign in as business B in the same tab; verify no business A values, cart items, or reports remain.

## 4. High-priority requirements

### V3-R07 — Role consistency for restore and export

**Classification:** Frontend-confirmed inconsistency  
**Frontend locations:** `boot()` toggles restore button only for `role==='owner'`; `restoreBackupFile()` permits `canManage()` (owner or manager).

**Requirement:** Choose one policy and apply it consistently in the UI and server. Recommended candidate: owner-only restore; export permission separately decided by business data sensitivity. Server authorization is authoritative.

**Acceptance evidence:** Role/action matrix and direct RPC tests for owner, manager, staff, and non-member.

### V3-R08 — Immutable cost snapshot and profit definitions

**Classification:** Backend-verification-required; business-rule decision  
**Frontend locations:** `getDay()`, `getRange()`, `renderReport()`; sale item fields `unit_price`, `unit_cost`, `quantity`.

**Finding:** Profit calculations rely on sale-item `unit_cost`. The source does not show whether this is an immutable snapshot captured at checkout.

**Requirement:**
1. Persist the agreed cost basis on each sale item at the time of sale.
2. Historical reports must not change when a product's current cost or selling price is edited.
3. Define treatment of discounts, returns/refunds, taxes, fees, wastage, and manual adjustments.
4. Label net profit as estimated unless all relevant accounting inputs are captured.
5. Reconcile report formulas across dashboard, staff report, CSV, and WhatsApp summary.

**Acceptance evidence:** Edit product cost after a sale and prove historical gross profit is unchanged; test discount and void behavior; reconcile all report surfaces.

### V3-R09 — Stock movement ledger

**Classification:** Business-rule decision; frontend-confirmed audit gap  
**Frontend locations:** `saveProduct()`, `deactivateProduct()`, inventory UI.

**Finding:** The interface permits stock quantity editing but does not show a stock movement history or reasoned adjustment workflow.

**Requirement:** Define and record stock receipts, checkout deductions, void reversals, manual adjustments, opening balances, and corrections with actor, timestamp, business, product, quantity delta, reason, and source reference. Ledger writes must be server-controlled and atomic with the corresponding operation.

**Acceptance evidence:** Reconcile current stock from opening balance plus movements; prove checkout and void produce exactly one corresponding movement; prove manual adjustment requires reason and actor.

### V3-R10 — CSV formula-injection hardening

**Classification:** Frontend-confirmed hardening gap  
**Frontend locations:** `csv()`, `exportStaffReport()`.

**Finding:** Current formula-prefix handling is basic and may not cover leading whitespace/control characters or spreadsheet-specific interpretation.

**Requirement:** Use a single reviewed CSV cell-escaping helper for all exports. Normalize detection for dangerous leading characters and prefixes before formula checks; preserve valid data safely; quote and escape every field consistently. Do not mutate stored data.

**Acceptance evidence:** Test cells beginning with `=`, `+`, `-`, `@`, tabs, carriage returns, line feeds, and leading whitespace before formula characters in product names, descriptions, and staff names.

### V3-R11 — Invitation password flow separation

**Classification:** Frontend-confirmed  
**Frontend location:** `saveInvitePassword()`.

**Finding:** Invitation password handling unexpectedly sets report date fields and calls `renderReport()` before validating the invitation session.

**Requirement:** Remove unrelated report initialization from the invite flow. Validate session/invite state first; handle expired, malformed, already-used, and successful invite cases without accessing dashboard elements that may not be initialized.

**Acceptance evidence:** Invite flow tests for valid, expired, absent, and already-used sessions; no report/dashboard function is invoked during password setup.

### V3-R12 — Payment recording semantics

**Classification:** Business-rule decision  
**Frontend locations:** payment selector, `checkout()`, receipt rendering.

**Finding:** Checkout sends `p_amount_paid:null`. The UI records a payment method but does not collect amount tendered, calculate cash change, or verify POS/transfer settlement.

**Requirement:** Decide whether this product is a sales-recording POS or a payment-verification system. For a recording-only POS, label payment method as staff-recorded and do not imply independent settlement verification. If cash tender/change is supported, capture amount received and calculate change server-side. If transfer/POS confirmation is needed, define evidence/reference and reconciliation workflow.

**Acceptance evidence:** Approved payment-method specification; tests for cash exact payment/overpayment/underpayment and for non-cash recorded-versus-verified states.

### V3-R13 — Refresh and transaction outcome clarity

**Classification:** Frontend-confirmed UX/reliability gap  
**Frontend locations:** `checkout()`, `addExpense()`, `saveProduct()`, `voidSale()`, `loadAll()`.

**Finding:** Some operations commit successfully and then refresh the data. If refresh fails, users may see an error without knowing that the original transaction succeeded.

**Requirement:** Separate mutation outcome from subsequent refresh outcome. Show a durable success reference after the server confirms commit, then report refresh failure separately. Disable duplicate submission while a mutation is pending and restore controls in `finally` blocks.

**Acceptance evidence:** Simulate a successful mutation followed by a failed read; user sees the committed transaction reference and a separate refresh warning, not an ambiguous “failed” message.

## 5. Additional design and accessibility requirements

### V3-R14 — Business isolation and hardcoded business identifier

**Classification:** Business-rule decision; backend-verification-required

The hardcoded `BUSINESS_ID` may be acceptable for a dedicated single-business deployment. If the application is intended as a reusable kit or multi-business product, introduce a trusted business-selection/assignment flow rather than trusting a client-provided ID. In either case, every server operation must verify membership and business ownership.

### V3-R15 — Consistent error and empty states

Standardize inline status messages, loading states, retry behavior, and empty states. Avoid exposing raw internal database errors to ordinary users; retain diagnostic detail only in appropriately protected logs. Ensure asynchronous actions restore disabled controls in `finally` blocks.

### V3-R16 — Keyboard and assistive technology support

Use semantic labels and status announcements for cart changes, loading, validation errors, and completed actions. Ensure dynamically rendered controls remain keyboard-accessible and focus is managed after dialogs, staff-detail views, and validation failures.

## 6. Required backend evidence inventory

Before accepting the security and transaction requirements, obtain and review the exact deployed definitions and relevant grants for:

- `checkout_sale`
- `save_product`
- `void_sale`
- `restore_business_backup`
- any helper functions called by those RPCs
- policies and grants for `businesses`, `business_members`, `products`, `sales`, `sale_items`, and `expenses)
- constraints, indexes, triggers, and ownership relevant to those operations
- auth/session and invitation configuration relevant to staff onboarding

For each function, record owner, security mode, search path, executable roles, authenticated actor derivation, business-membership validation, input validation, transaction boundaries, and error behavior. Do not assume SECURITY DEFINER is safe by itself; inspect ownership, search path, grants, and internal authorization.

No backend evidence was obtained during this static review.

## 7. Minimum role/action matrix to approve

| Action | Owner | Manager | Staff | Server enforcement required |
|---|---:|---:|---:|---:|
| View products and sell | Yes | Yes | Yes | Yes |
| View own sales | Yes | Yes | Yes | Yes |
| View all staff sales | Decide | Decide | No by default | Yes |
| Record expenses | Yes | Yes | Decide | Yes |
| View all expenses | Yes | Yes | Decide | Yes |
| Add/edit/archive products | Yes | Yes | No | Yes |
| Edit shop details | Yes | Yes | No | Yes |
| Void a sale | Yes | Yes | No | Yes |
| Export complete business backup | Yes | Decide | No by default | Yes |
| Restore business backup | Yes | No by default | No | Yes |
| Manage staff membership/roles | Yes | Decide | No | Yes |

“Decide” entries must be resolved by the product owner before implementation. UI visibility is not an enforcement mechanism.

## 8. Verification plan (proposed; not executed)

The implementation phase should use an isolated disposable environment with a database version and configuration matching the target deployment. Production must not be used as a test fixture.

Minimum test groups:
1. Authentication, invitation, expiry, sign-out, and account switching.
2. Business isolation and direct unauthorized RPC/table requests.
3. Checkout idempotency, concurrency, stock boundary, and rollback.
4. Sale voiding, stock reversal, and audit integrity.
5. Report completeness beyond 500 records and timezone boundaries.
6. Immutable cost snapshots and financial reconciliation.
7. Backup export completeness, authorization, tamper rejection, duplicate merge, and rollback.
8. CSV formula-injection cases.
9. Mobile layout, keyboard access, and error/retry behavior.

Record environment version, migration state, test fixtures, exact expected outcomes, observed outcomes, and reviewer sign-off. A passing UI test is not proof of RLS or database authorization.

## 9. Acceptance gates and current disposition

| Gate | Required evidence | Current state |
|---|---|---|
| G1 Server authorization | RPC/RLS/grant review and negative tests | **OPEN** |
| G2 Checkout integrity | Idempotency and concurrency evidence | **OPEN** |
| G3 Report completeness | Full-range reconciliation | **OPEN** |
| G4 Business timezone | Cross-timezone tests | **OPEN** |
| G5 Backup/restore safety | Complete export and transactional restore tests | **OPEN** |
| G6 Account isolation | Same-tab account-switch test | **OPEN** |
| G7 Financial definitions | Approved formulas and immutable cost evidence | **OPEN** |
| G8 Stock ledger | Approved movement model and reconciliation | **OPEN** |
| G9 Payment semantics | Approved payment workflow | **OPEN** |
| G10 Release verification | Isolated test evidence and reviewer sign-off | **OPEN** |

**Disposition:** NOT READY FOR PRODUCTION ACCEPTANCE based on the supplied frontend source and absent backend evidence.

## 10. Change-control boundary

This specification is documentation only. Each implementation category requires separate, explicit authorization. In particular:
- frontend code changes require approval for the named files and branch;
- SQL/RLS/RPC/migration changes require separate approval and an isolated test plan;
- CI/workflow changes require separate approval;
- Supabase access and production changes require separate explicit approval;
- merge and deployment require separate approval.

No parser implementation approval is implied or granted by this document. CONS-01-A and CONS-01-B remain open unless accepted through their existing evidence and sign-off process.
