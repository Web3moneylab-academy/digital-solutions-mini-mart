# Mini-Mart Control V3 — Technical Architecture and Implementation Readiness Plan

**Status:** Proposed architecture; documentation only; not implementation authorization.  
**Target branch:** `product-kit-foundation`  
**Authority baseline:** `docs/MINI-MART-CONTROL-V3-PRODUCT-REQUIREMENTS-AND-ACCEPTANCE.md`  
**Related review:** `docs/MINI-MART-CONTROL-V3-FRONTEND-REMEDIATION-AND-ACCEPTANCE-SPECIFICATION.md`

## 1. Purpose and decision status

This plan translates the approved V3 product requirements into a proposed logical architecture, transaction invariants, implementation sequence, verification strategy and readiness gates.

It is a design proposal, not evidence that the current frontend, Supabase project, schema, RPCs, RLS policies or runtime already implement these controls. No database connection or runtime inspection was performed to prepare this document.

The six approved product decisions remain authoritative:
1. Reusable multi-business product with isolated tenant data.
2. Manager product management and reasoned, audited sale voids; owner-only critical settings and backup restore.
3. Staff see only their own sales and expenses; managers and owners see shop-wide records.
4. Complete stock movement ledger in the first release.
5. Cash tender/change, staff-recorded POS and transfer, split payments, and distinct independently verified settlement status.
6. Owner-only complete backup and restore with business/integrity validation.

Where this plan recommends a technical approach not explicitly decided by the user, it is labelled **proposed** and must be reviewed before implementation.

## 2. Architecture principles

### 2.1 Server-authoritative security
- The authenticated server-side identity is the source of actor identity.
- Business membership and role are resolved server-side for every protected operation.
- Client-supplied business IDs, role labels, product prices, stock quantities and authorization flags are untrusted input.
- UI visibility is usability only; it is never the enforcement boundary.
- All data access paths, including direct table access, RPCs, exports, reports and restore, must enforce the same policy.

### 2.2 Tenant isolation by construction
- Every tenant-owned business record must have an explicit business association, directly or through a parent whose ownership is validated.
- Reads and writes must be scoped to the caller's active, authorized business membership.
- Cross-tenant references must be rejected, including nested sale items, payments, stock movements and backup records.
- A user may belong to multiple businesses, but the selected business context does not grant access by itself.
- Tenant boundaries must be tested with at least two independently seeded businesses and deliberately substituted identifiers.

### 2.3 Transactional invariants
- A completed sale, its sale lines, payment components, stock deductions and stock movement records must commit together or not at all.
- A void transition, its reversal movements and audit event must commit together or not at all.
- An inventory adjustment must not change the stock balance without a corresponding ledger movement.
- Retries must not duplicate a sale, payment allocation, void or stock movement.
- Reports must not treat incomplete or capped client-side data as complete business totals.

### 2.4 Immutable historical facts
- Sale-line price and unit-cost snapshots represent the values used at sale time.
- Completed sale details and payment evidence must not be silently rewritten by later product edits.
- Voids and corrections are recorded as attributable events; they do not erase the original transaction history.
- Audit and stock movement history require append-only or equivalently tamper-resistant behavior, subject to a separately agreed retention policy.

## 3. Proposed logical architecture

The following is a logical separation of responsibilities. It does not prescribe a specific framework or assert that these components currently exist.

| Layer | Responsibility | Required trust boundary |
|---|---|---|
| Browser application | User interface, input validation, cart, navigation and display | Untrusted; no authoritative role, price, stock or tenant decision |
| Auth/session service | Establish authenticated identity and session lifecycle | Identity provider is authoritative for authentication, not business role |
| Business membership service | Resolve business membership, role and active context | Server-side authorization source |
| Domain API/RPC layer | Checkout, void, inventory adjustment, payment recording, reports and backup operations | Validate identity, tenant, permissions and business rules on every call |
| Relational data layer | Persist tenant records, constraints, relationships and transaction state | Enforce tenant and integrity invariants even for direct API access |
| Reporting/query layer | Complete date-bounded aggregates and paginated details | Apply role and business scope before aggregation |
| Backup/restore service | Owner-authorized export, validation and atomic restore | Treat uploaded backup as hostile input |
| Audit/evidence layer | Preserve actor, timestamp, reason, source and operation outcome | Server-generated attribution; no client-forged actor identity |

**Proposed deployment posture:** retain a single shared application/database only if tenant isolation can be demonstrated by server-side controls and adversarial tests. If the existing platform cannot reliably enforce that boundary, stop and evaluate a stronger isolation model before onboarding independent businesses. This is a design decision, not a claim about current platform capability.

## 4. Logical domain model

The entities below describe required concepts, not a finalized schema or migration.

### 4.1 Identity and tenancy
- **Business:** tenant identity, business profile, validated IANA timezone and lifecycle state.
- **Membership:** relationship between authenticated user and business, with a role and membership status.
- **Role policy:** approved capability mapping, evaluated in the context of a specific business.
- **Invitation:** controlled membership onboarding with expiry, single-use semantics and safe password/session handling.

A user identifier must not be accepted as proof of membership. Membership status, business ownership and role must be checked on the server for each sensitive operation.

### 4.2 Catalogue and inventory
- **Product:** business-owned catalogue item, active/archive state and current operational attributes.
- **Stock balance:** current quantity representation, if retained for efficient reads.
- **Stock movement:** immutable record of each quantity change, including business, product, actor, server timestamp, type, signed quantity delta, reason and source transaction where applicable.

**Proposed balance rule:** if a cached/current balance is stored, it is a transactionally maintained projection of the movement ledger, not an independent source of truth. A reconciliation operation must be able to compare the balance to opening stock plus all valid movements. Whether the balance is derived on read or maintained transactionally is an implementation choice requiring performance and concurrency review.

### 4.3 Sales and payments
- **Sale:** business, cashier, server timestamp, business-date interpretation, status, totals and idempotency identity.
- **Sale line:** product reference plus immutable sale-time description/identifier, quantity, unit selling price and unit cost snapshots, and line-level discount/tax allocations once rules are decided.
- **Payment component:** one method/amount/actor/timestamp/reference per component; split payments produce multiple components.
- **Settlement evidence:** separately records independent verification source, reference, timestamp and outcome if an actual verification integration is later approved.
- **Void event:** original sale reference, actor, mandatory reason, timestamp and resulting reversal reference.

A staff-entered POS or transfer record is a recorded payment claim, not independent proof of settlement. The data model and receipt language must preserve this distinction.

### 4.4 Expenses, reporting and audit
- **Expense:** business, creator, amount, category, timestamp, status and any approved supporting details. Staff creation/edit permissions remain undecided.
- **Audit event:** actor, business, action, target record, timestamp, reason/context and operation outcome. Sensitive values should not be copied into logs unnecessarily.
- **Report query:** server-side, role-scoped aggregation using business timezone boundaries; detail records are paginated independently.

## 5. Authorization architecture

### 5.1 Approved baseline

| Capability | Staff | Manager | Owner |
|---|---:|---:|---:|
| View own sales | Yes | Yes | Yes |
| View all staff sales | No | Yes | Yes |
| View own expenses | Yes | Yes | Yes |
| View all expenses | No | Yes | Yes |
| Add/edit/archive products | No | Yes | Yes |
| Void completed sales | No | Yes, mandatory reason and audit | Yes |
| Change critical shop settings | No | No | Yes |
| Export complete backup | No | No | Yes |
| Restore backup | No | No | Yes |
| Manage business membership/roles | No | No | Yes baseline |

The exact scope of owner membership management and its workflows still requires detailed design.

### 5.2 Enforcement requirements
- Enforce permissions in database policies and/or trusted server-side domain functions, not only in the browser.
- Resolve role from trusted membership data; never trust a role parameter from the client.
- Validate both the business and every referenced child record belong to the same authorized tenant.
- Review direct table grants, RPC execute grants, function ownership, SECURITY DEFINER/INVOKER behavior, search_path and object privileges as one security boundary.
- Review RLS policies for recursive membership lookups, privilege escalation and unintended policy composition.
- Review service-role or privileged server credentials so they cannot be exposed to the browser.
- Treat exports, aggregate reports, detail endpoints and restore as protected data access paths subject to the same role rules.
- Ensure staff own-record restrictions are enforced for list, detail, count, export and aggregate paths, not just filtered in the UI.

**Required negative cases:** anonymous caller, authenticated non-member, wrong-business member, staff requesting another employee's record, manager attempting owner-only action, inactive/revoked membership, and direct API/RPC invocation bypassing the UI.

## 6. Critical transaction designs

These are proposed transaction contracts. Exact SQL, RPC signatures, locking strategy and storage structures are intentionally not specified here.

### 6.1 Checkout contract
1. Authenticate the caller and resolve the active business membership and cashier permissions.
2. Validate a unique idempotency key scoped to the business and appropriate caller/request boundary.
3. If the key has already completed, return the original committed outcome without creating a second sale.
4. Validate every product belongs to the business, is sellable and has valid price/quantity data.
5. Re-read authoritative price and stock values server-side; do not trust cart totals supplied by the browser.
6. Apply agreed quantity, currency, discount, tax and rounding rules.
7. Enforce stock availability under concurrency using a reviewed atomic update/locking strategy.
8. Persist sale, sale lines and immutable price/cost snapshots.
9. Persist payment components and ensure allocations satisfy the approved payment-state rules.
10. Write sale deduction stock movements and audit attribution.
11. Commit all effects atomically and return a stable result suitable for safe retry.

**Stop conditions:** no checkout implementation until partial-payment/refund policy, quantity precision, currency, tax/discount order, rounding, payment states and idempotency retention are decided.

### 6.2 Sale void contract
1. Authenticate caller and resolve manager/owner permission for the sale's business.
2. Confirm sale is in a voidable state and reason is present and valid.
3. Ensure the sale has not already been voided.
4. Transition sale state, write a durable void/audit event and create stock reversal movements exactly once.
5. Define how payment components, refunds and receipts are represented; a void must not falsely imply that money was returned.
6. Commit as one atomic operation.

A repeated or concurrent void request must return a deterministic already-voided outcome and must not create another reversal.

### 6.3 Inventory adjustment contract
- Every opening balance, restock, sale deduction, void reversal, damaged/expired write-off and manual correction creates a movement.
- Each movement includes signed delta, movement type, product and business identity, actor, server timestamp, reason and source reference where applicable.
- Direct stock quantity editing without a movement is prohibited.
- Define which roles may initiate each movement type and what evidence/reason is mandatory.
- Define how opening stock is established during onboarding and how corrections are approved.
- Reconciliation must identify discrepancies without silently rewriting historical movements.

### 6.4 Payment contract
- Cash: store tendered amount and calculated change; insufficient tender cannot be represented as fully paid.
- POS/transfer: record method, amount, actor, timestamp and supplied reference; status remains staff-recorded unless independent verification evidence exists.
- Split payments: each component is independently attributable; sum and rounding reconcile to sale amount under agreed policy.
- Receipts must use explicit language for recorded, pending, partially paid, independently verified, refunded and voided states as applicable.
- Partial payments, refunds, chargebacks and actual provider/bank verification remain design decisions.

### 6.5 Reporting contract
- Use server-side aggregation over the full authorized record set.
- Apply staff/manager/owner scope before aggregation.
- Use a validated business IANA timezone and explicit half-open timestamp intervals for business-date ranges.
- Paginate detail records separately from summary totals.
- Define how voids, refunds, discounts, taxes, expenses, stock purchases and owner withdrawals affect each metric.
- Never imply complete totals when a query has failed, been truncated or is only a page of detail data.

## 7. Backup and restore architecture

### 7.1 Export
Owner-only export must include the approved complete scope:
- Active and archived products.
- Complete sales and sale items.
- Expenses.
- Complete stock movement history.
- Audit history.

The versioned manifest should declare schema version, business identity, export timestamp, record counts and integrity metadata. Export must use complete server-side data, not currently loaded browser arrays.

### 7.2 Restore validation
Treat every uploaded backup as untrusted. Validate before writing:
- Supported schema version and manifest.
- File size and bounded record counts.
- Record shapes, required fields, types and allowed enumerations.
- Business identity and tenant ownership.
- Referential integrity and absence of cross-business references.
- Duplicate identities and deterministic collision policy.
- Protected fields, including credentials, secrets and privileged membership/role assignments.
- Audit and stock history provenance policy.
- Any excluded settings or operational metadata and their restore behavior.

### 7.3 Atomicity and repeat behavior
- Restore must either complete fully or leave the target business unchanged.
- If full transaction atomicity is infeasible, a separately reviewed rollback/staging strategy must demonstrate equivalent safety before acceptance.
- Define whether restore replaces, merges or creates a new business snapshot; do not infer this behavior.
- Repeated restore must be deterministic and must not duplicate records or movements.
- Produce an owner-visible result summary with inserted, skipped and rejected counts plus actionable validation errors.
- Restore is owner-only at both UI and server/API boundary.

**Blocking decision:** the exact restore mode and treatment of settings, receipts, idempotency metadata, external references and historical actor identities must be decided before implementation.

## 8. Session, privacy and export safeguards

- On sign-out, account switch or business switch, clear all tenant-specific UI state and invalidate in-flight requests from the prior context.
- Do not allow stale asynchronous responses to repopulate a new user's view.
- Invitation/password setup must be isolated from dashboard initialization and validate invitation/session state before mutation.
- Keep secrets and privileged credentials out of browser code, exports and logs.
- CSV serialization must consistently quote/escape values and neutralize formula-leading values even after leading whitespace/control characters.
- Error messages must distinguish authorization failure, validation failure, uncertain transaction outcome and post-commit refresh failure without leaking another tenant's data.
- Minimize sensitive data in audit logs and define retention/access rules before launch.

## 9. Implementation sequence and dependency gates

The following is a recommended sequence, not permission to start implementation.

| Phase | Scope | Entry condition | Exit evidence |
|---|---|---|---|
| 0. Evidence and decisions | Inventory current schema, policies, grants, functions and frontend/API paths using an explicitly approved non-production evidence source; resolve open product rules | Separate authorization for evidence collection; no production access implied | Reviewed baseline, decision log, threat model and gap list |
| 1. Tenant and authorization foundation | Business membership model, server-side tenant scoping, role enforcement, onboarding and session boundaries | Role details and tenancy model accepted | Negative cross-tenant and role tests pass |
| 2. Product and inventory foundation | Product lifecycle, opening stock, stock movement ledger, adjustment rules and reconciliation | Movement types and role rules accepted | Every stock path reconciles; no bypass path |
| 3. Sales and payment integrity | Checkout transaction, idempotency, sale snapshots, cash/POS/transfer/split payments, void contract | Payment and commercial rules resolved | Concurrency, retry, payment and void invariants pass |
| 4. Reporting and expenses | Complete aggregates, timezone logic, expense permissions and definitions | Metric definitions, expense permissions and timezone accepted | Reconciled totals, pagination and role-scope tests pass |
| 5. Backup/restore | Versioned export, validation, owner-only restore and rollback/repeat semantics | Restore mode and inclusion/exclusion policy accepted | Completeness, adversarial payload and atomicity evidence |
| 6. Frontend remediation | Align UI with accepted server contracts; session reset, invitation isolation, feedback and CSV safety | Backend contracts stable and implementation explicitly authorized | Browser acceptance evidence; UI cannot bypass server policy |
| 7. Release readiness | Disposable-environment regression, security review, operational runbook and recovery rehearsal | All prior phase evidence reviewed | Release gates signed off |
| 8. Production change | Production migration/deployment and monitoring | Separate exact production authorization | Approved change record, backup/rollback plan and post-deploy verification |

Do not skip the tenant/security foundation and attempt to compensate with frontend filtering later.

## 10. Verification strategy and evidence package

All executable tests belong to a separately authorized implementation phase and must run first in a disposable, non-production environment matching the hosted platform and database major version.

### 10.1 Required test families
1. **Tenant isolation:** two or more businesses; cross-tenant reads, writes, joins, guessed IDs, exports and restore attempts.
2. **Authorization:** anonymous, non-member, staff, manager, owner, revoked membership and direct API/RPC calls.
3. **Checkout:** duplicate idempotency key, retry after timeout, concurrent final-unit sales, inactive/wrong-tenant product, stale price and insufficient stock.
4. **Inventory:** opening stock, purchase, sale, void, damaged/expired, manual correction, duplicate movement and ledger reconciliation.
5. **Void:** missing reason, unauthorized actor, repeated/concurrent request, stock reversal exactly once, payment/refund distinction.
6. **Payments:** exact/excess/insufficient cash tender, split allocation, rounding boundaries, staff-recorded transfer/POS and independently verified evidence.
7. **Reporting:** more than 500 records, pagination, complete aggregates, role-scoped summaries, business timezone and date boundaries.
8. **Historical integrity:** product price/cost changes after sale do not rewrite sale snapshots; voids preserve original details.
9. **Backup/restore:** complete export, archived products, malformed/oversized/cross-tenant payload, duplicate identities, unsupported version, injected failure and repeat restore.
10. **Session lifecycle:** sign-out with cart, account/business switching, delayed responses, expired session and invitation completion.
11. **CSV safety:** formula prefixes, leading whitespace/control characters, quotes, commas and multiline values.
12. **Operational recovery:** uncertain network outcome, post-commit refresh failure, backup restoration rehearsal and audit traceability.

### 10.2 Evidence required for each control
Each test record should capture:
- Requirement/control identifier.
- Environment and version information.
- Test case and actor/role/business context.
- Expected and actual outcome.
- Relevant sanitized request/result evidence.
- Pass/fail status and reviewer.
- Any exception, severity, owner and resolution.
- Link to the implementation revision tested.

A passing UI demonstration alone is insufficient evidence for server-side authorization, atomicity or tenant isolation.

## 11. Risk register

| Risk | Impact | Required mitigation/evidence | Status |
|---|---|---|---|
| Client-side authorization mistaken for security | Cross-tenant or role data exposure | Direct API/RPC negative tests and server policy review | Open |
| Incomplete tenant scoping in nested records | Cross-business data corruption/leakage | Ownership validation and adversarial tenant tests | Open |
| Concurrent checkout oversells stock | Financial and inventory loss | Atomic stock control and concurrency tests | Open |
| Retry creates duplicate sale/payment | Incorrect revenue and stock | Persistent idempotency and timeout-retry tests | Open |
| Stock balance diverges from movement ledger | Unreliable inventory | Transactional ledger and reconciliation | Open |
| Staff-entered transfer shown as settled | False payment assurance | Explicit payment states and receipt review | Open |
| Historical profit changes after product edits | Misleading reporting | Immutable sale-time snapshots | Open |
| Browser-capped data drives totals/backup | Incomplete business records | Server-side aggregates and complete export reconciliation | Open |
| Restore imports malicious/cross-tenant data | Data loss or privilege escalation | Pre-write validation, owner-only gate and atomicity tests | Open |
| Session cache survives account switch | Privacy breach | Full state reset and stale-response tests | Open |
| Business timezone differs across devices | Inconsistent daily reports | Server-side business timezone boundaries | Open |
| Undefined accounting rules | Misleading profit/payment totals | Explicit metric, tax, discount and rounding decisions | Open |

## 12. Decisions still required

Do not silently infer these from the existing UI or database:
1. May staff create or edit expenses, or only view their own?
2. May managers invite staff or change non-critical settings?
3. Which exact settings are critical?
4. Which product cost, margin and audit fields may staff see?
5. Are partial payments and refunds included in the first release?
6. Which currency/currencies, tax rules, discount ordering and rounding policy apply?
7. What quantity precision is supported: whole units only or fractional quantities?
8. What is the exact payment state machine and receipt wording?
9. Will independent settlement verification be integrated in the first release, or remain a later capability?
10. What is the backup restore mode: replace, merge or restore into a new business?
11. Which additional settings, receipts, idempotency records or metadata are included/excluded from backup?
12. What is the audit and stock-ledger retention policy?
13. What business onboarding and owner-bootstrap process prevents unauthorized ownership claims?
14. What is the policy for business deletion, closure, data export and retention?
15. What are the agreed metric definitions for revenue, gross profit, expenses and net profit?

These decisions are phase-entry blockers only for the workflows they affect; they do not prevent further documentation review.

## 13. Readiness assessment

**Current status: NOT READY FOR IMPLEMENTATION OR RELEASE.**

Reasons:
- The approved product requirements are defined, but detailed commercial, payment, expense, restore and retention rules remain open.
- The existing frontend has confirmed limitations documented in the remediation specification.
- Database-dependent controls have not been inspected or verified.
- No disposable-environment tests have been run for this V3 work.
- No evidence currently establishes tenant isolation, RLS correctness, transaction atomicity, checkout idempotency, ledger completeness or restore safety.

This status is a planning assessment, not a finding that every database control is absent.

## 14. Authorization boundaries and stop conditions

This artifact is documentation-only. It does not authorize:
- executable frontend, backend or parser code changes;
- SQL creation, review against a live database, or execution;
- Supabase connection, inspection or mutation;
- test code, test execution, dependency installation or CI/workflow changes;
- production changes, merge or deployment;
- paid infrastructure, new services or external commitments.

The separate v2.3 permission-catalog parser remains blocked pending its exact, specific approval. Mini-Mart V3 product and architecture approvals do not grant that approval.

Any next implementation or evidence-gathering activity requires a separate explicit authorization stating its exact scope, repository/branch, environment and permitted actions. Production work always requires its own explicit authorization.

## 15. Relationship to governing documents

- Product requirements and approved policy: `docs/MINI-MART-CONTROL-V3-PRODUCT-REQUIREMENTS-AND-ACCEPTANCE.md`
- Frontend findings and remediation criteria: `docs/MINI-MART-CONTROL-V3-FRONTEND-REMEDIATION-AND-ACCEPTANCE-SPECIFICATION.md`
- This plan: proposed logical architecture, implementation sequencing, readiness risks and evidence strategy.

If this plan appears to conflict with the approved product requirements, the product requirements control. Any proposed technical interpretation that changes user-visible policy must return for a decision before implementation.
