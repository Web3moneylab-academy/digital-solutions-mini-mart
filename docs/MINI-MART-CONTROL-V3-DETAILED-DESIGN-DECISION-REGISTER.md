# Mini-Mart Control V3 — Detailed Design Decision Register

**Status:** Proposed decision register; all entries below are open unless explicitly marked approved.  
**Target branch:** `product-kit-foundation`  
**Authority baseline:** `docs/MINI-MART-CONTROL-V3-PRODUCT-REQUIREMENTS-AND-ACCEPTANCE.md`  
**Architecture reference:** `docs/MINI-MART-CONTROL-V3-TECHNICAL-ARCHITECTURE-AND-IMPLEMENTATION-READINESS-PLAN.md`

## 1. Purpose and decision rules

This register converts unresolved V3 product and technical questions into explicit decisions. Each entry states:
- the question that must be decided;
- viable options and their consequences;
- a recommended starting position;
- the implementation and acceptance impact;
- the approval status.

**Important:** recommendations are not user decisions. Every item in this register is **OPEN — NOT APPROVED** until the user explicitly confirms or changes it. No option is silently adopted by the application or database.

The six approved product-policy decisions remain unchanged and authoritative. This register does not reopen them.

## 2. Decision summary

| ID | Decision area | Recommended starting position | Status |
|---|---|---|---|
| DD-01 | Staff expense creation/editing | Staff may submit own expenses; submitted records are corrected through audited adjustments | Open |
| DD-02 | Manager invitations/settings | Owner controls membership and role changes; managers may request invitations | Open |
| DD-03 | Critical shop settings | Explicit allowlist; owner-only changes | Open |
| DD-04 | Product cost/margin visibility | Staff see selling data only; managers/owners see cost and margin | Open |
| DD-05 | Partial payments/refunds | Full settlement at checkout; split methods allowed; refunds deferred with audited void distinction | Open |
| DD-06 | Currency/tax/discount/rounding | NGN per business for first release; explicit deterministic calculation rules | Open |
| DD-07 | Quantity precision | Whole-unit stock by default; fractional units require a product-level decision | Open |
| DD-08 | Payment states/receipts | Separate recorded, pending verification, verified, partially paid, refunded and voided concepts | Open |
| DD-09 | Independent settlement verification | No verification integration in first release unless separately scoped and approved | Open |
| DD-10 | Backup restore mode | Restore into a new/empty business context; no silent overwrite or merge | Open |
| DD-11 | Backup metadata | Include operational history and safe configuration; exclude credentials and privileged identity | Open |
| DD-12 | Audit/stock history retention | No routine hard deletion; retention and legal exceptions explicitly defined | Open |
| DD-13 | Owner bootstrap/onboarding | Verified creator becomes initial owner through an atomic, one-time process | Open |
| DD-14 | Business closure/deletion | Soft-close, export and retention workflow; hard deletion only under approved policy | Open |
| DD-15 | Financial metric definitions | Publish formulas and labels; avoid presenting incomplete accounting profit as net profit | Open |

## 3. Detailed decisions

### DD-01 — May staff create or edit expenses?

**Question:** Staff are approved to view only their own expenses. Their permission to create or edit expense records is not yet decided.

**Options**
- **A. View only:** staff cannot create or edit expenses. Managers/owners enter all expenses. Simple controls, but creates operational overhead and weakens attribution when staff incur expenses.
- **B. Submit own expenses; no silent edits after submission:** staff may create expenses attributed to themselves. Drafts may be edited before submission; submitted records are corrected by a manager/owner through an audited adjustment or reversal. Managers/owners retain shop-wide visibility.
- **C. Create and edit own expenses:** staff can modify their own submitted records. Easier workflow, but weakens historical integrity unless every revision is versioned and audited.

**Recommended:** Option B. It preserves staff attribution while keeping submitted financial history reviewable.

**Acceptance implications:** staff cannot view another person's expense; direct API attempts to edit submitted records are denied; correction events retain original amount, actor, timestamp and reason.

**Status:** OPEN — NOT APPROVED.

### DD-02 — May managers invite staff or change non-critical settings?

**Question:** Membership and role management is owner-only as the current baseline, but invitation delegation and low-risk settings have not been fully specified.

**Options**
- **A. Owner-only:** owner invites, disables and changes roles; managers cannot administer membership.
- **B. Delegated invitations:** owner controls roles and removal; managers may issue invitations for a constrained staff role.
- **C. Broad manager administration:** managers can invite and change roles/settings within a defined scope.

**Recommended:** Option A for first release. Consider Option B later with invitation limits and audit evidence. Avoid Option C until the threat model and delegation rules are reviewed.

**Acceptance implications:** direct API/RPC calls by managers cannot add, promote, demote or remove members; invitation tokens are single-use, expiring and business-scoped.

**Status:** OPEN — NOT APPROVED.

### DD-03 — Which settings are critical and owner-only?

**Proposed critical-settings allowlist**
- Business ownership and legal/business identity.
- Business timezone and base currency.
- Membership roles and owner transfer.
- Payment and settlement configuration.
- Tax configuration and financial calculation policy.
- Backup export/restore and retention controls.
- Security/session settings and integrations/secrets.
- Business closure, deletion and data-retention controls.

**Lower-risk settings for possible delegation:** receipt footer text, catalogue display preferences and non-financial UI preferences. Delegation still requires a defined permission.

**Recommended:** start with the allowlist above as owner-only. Treat any unclassified setting as owner-only until expressly categorized.

**Acceptance implications:** every setting mutation checks permission server-side, validates values, records actor/time/old and new values where safe, and prevents privilege changes through backup restore.

**Status:** OPEN — NOT APPROVED.

### DD-04 — Which product cost, margin and audit fields may staff see?

**Options**
- **A. Staff see selling price and stock only; managers/owners see cost, margin and full audit details.**
- **B. Staff see cost but not margin.**
- **C. All roles see cost and margin.**

**Recommended:** Option A. Cost and margin are commercially sensitive and not necessary for ordinary checkout. Managers and owners can see cost/margin data needed for operations. Audit access should be purpose-limited; not every role needs every security or administrative event.

**Acceptance implications:** protect cost/margin fields in direct API/table reads and exports, not only by hiding columns. Define a separate safe staff activity history if needed.

**Status:** OPEN — NOT APPROVED.

### DD-05 — Are partial payments and refunds in the first release?

**Options**
- **A. Full settlement only:** cash or split payment components must total the full sale amount at checkout; no open balance. Refund processing is deferred.
- **B. Partial payments:** allow an outstanding balance and subsequent payment collection; requires balance aging, receipt and reporting rules.
- **C. Full and partial payments plus refunds:** most capable, but materially increases state complexity and financial reconciliation requirements.

**Recommended:** Option A for first release. The approved split-payment capability remains: multiple payment methods may combine, but their allocations must reconcile to the full sale amount. A sale void must not be described as a cash refund. Refunds should be a separate, auditable workflow in a later approved scope.

**Acceptance implications:** reject underpaid checkout if the sale is represented as paid; no negative or unallocated balances; void and refund are distinct states/events.

**Status:** OPEN — NOT APPROVED.

### DD-06 — Currency, tax, discount order and rounding

**Options**
- **Currency:** single NGN currency per business; multiple currencies per business; or multi-currency with conversion and settlement rules.
- **Tax:** no tax feature; configurable tax rates; or integrated tax calculation with jurisdiction-specific rules.
- **Discount order:** apply line discounts before tax; apply order-level discounts by a documented allocation method; or use a tax-engine-defined order.
- **Rounding:** define decimal precision and rounding mode per currency and calculation stage.

**Recommended starting position:** one NGN currency per business for the initial Nigeria-focused release; store amounts in a consistent minor-unit or exact decimal representation; do not use binary floating-point for authoritative monetary calculations. Keep tax disabled unless the business explicitly configures an agreed tax rule. Define line discounts and order-level discount allocation before enabling them. Use one documented rounding rule consistently across sale lines, payment allocations, receipts and reports.

**Important:** this is a proposed product default, not tax or accounting advice. Applicable tax treatment must be confirmed for the business before activation.

**Acceptance implications:** test exact, boundary and fractional calculations; payment components must reconcile exactly under the chosen representation; changing currency or tax policy must not rewrite historical sales.

**Status:** OPEN — NOT APPROVED.

### DD-07 — Whole-unit or fractional stock quantities?

**Options**
- **A. Whole units only:** integer stock quantities; simpler and suitable for packaged goods.
- **B. Fractional quantities:** support configurable precision for weight, volume or measured goods.
- **C. Mixed:** product-level unit and precision rules, such as pieces, kg, litres and metres.

**Recommended:** Option A for the first release unless the target mini-mart customers require measured goods at launch. If fractional quantities are needed, adopt Option C with explicit unit definitions, precision, rounding and minimum sale increments; do not simply allow arbitrary decimals.

**Acceptance implications:** validate quantities server-side, prevent precision loss, and test concurrent sales, returns/voids and ledger reconciliation using the approved unit model.

**Status:** OPEN — NOT APPROVED.

### DD-08 — Payment state machine and receipt wording

**Proposed state concepts**
- **Recorded:** staff or system has recorded a payment component; this describes data entry, not independent settlement.
- **Pending verification:** a non-cash payment has been recorded but has not been independently confirmed.
- **Verified:** independent evidence confirms settlement; preserve source, reference and verification timestamp.
- **Partially paid:** only if partial payments are approved; an outstanding balance remains.
- **Refunded:** money return has been separately evidenced and recorded.
- **Voided:** sale is cancelled under the approved void workflow; this does not itself prove a refund.

**Recommended:** use separate sale status and payment/settlement status rather than one overloaded status field. Cash tender/change can be marked as cash received according to the approved cash workflow; staff-entered POS/transfer remains recorded/pending until verified. Never infer verification from a staff checkbox alone.

**Acceptance implications:** receipts and reports must use consistent language; a void must not silently mark payment as refunded; state transitions must be auditable and repeat-safe.

**Status:** OPEN — NOT APPROVED.

### DD-09 — Is independent POS/bank settlement verification included in first release?

**Options**
- **A. No integration in first release:** staff can record references; owner/manager reconciles externally and updates a verified state only with evidence under a controlled permission.
- **B. Manual evidence review:** attach reference/evidence and require an authorized reviewer distinct from the cashier.
- **C. Automated provider/bank integration:** verification comes from an approved provider callback/API with signature validation, idempotency and reconciliation.

**Recommended:** Option A initially, with a carefully audited manual verification action only if the business requires it. Automated integration should be separately scoped after provider, fees, credentials, callback security and operational ownership are known.

**Acceptance implications:** no payment component becomes verified solely because the cashier selected POS or transfer; verification actor/source/time are preserved.

**Status:** OPEN — NOT APPROVED.

### DD-10 — What should restore do: replace, merge or restore into a new business?

**Options**
- **A. Replace existing business data:** destructive unless staging, full validation, explicit confirmation and rollback are guaranteed.
- **B. Merge:** complex conflict resolution, identity collision and duplicate-history risks.
- **C. Restore into a new/empty business context:** preserves the existing business and avoids silent overwrite; owner must confirm the target and resulting ownership context.

**Recommended:** Option C for the first safe restore workflow. Do not allow overwrite or merge until their conflict, rollback and audit semantics are separately specified.

**Acceptance implications:** restore cannot target a different tenant; existing data is not silently deleted; repeat restore is deterministic; the owner sees a preview and final record counts before commit.

**Status:** OPEN — NOT APPROVED.

### DD-11 — Which additional metadata belongs in backups?

**Required by approved policy:** active and archived products, complete sales and sale items, expenses, full stock movement history and audit history.

**Additional candidates**
- Business profile, timezone, base currency and approved operational settings.
- Payment components and settlement evidence.
- Category/unit definitions and other referenced catalogue metadata.
- Backup manifest, schema version, counts and integrity metadata.
- Idempotency records or a safe replay-prevention representation.
- Invitation tokens, credentials, secrets, authentication sessions and privileged membership/role assignments.

**Recommended:** include non-secret configuration and all records required to preserve the approved historical relationships, including payment components and settlement evidence. Do not export active credentials, secrets, invitation tokens, sessions or privileged membership/role grants. Define a safe strategy for idempotency history so restored data cannot accidentally replay old requests or accept duplicate transaction identities. Record excluded fields explicitly in the manifest/documentation.

**Acceptance implications:** backup schema has a field-by-field inclusion/exclusion policy; restore cannot import privileged identity; payment and audit relationships remain valid.

**Status:** OPEN — NOT APPROVED.

### DD-12 — Retention for audit and stock movement history

**Options**
- **A. Indefinite retention:** simplest reconciliation and audit continuity, but increases storage and privacy obligations.
- **B. Fixed retention window:** requires a business/legal policy and rules for legal holds, exports and historical reporting.
- **C. Configurable retention:** flexible, but requires owner controls and safeguards against premature deletion.

**Recommended:** no routine hard deletion of audit or stock movement records in the first release. Define a retention schedule and any legal/privacy exceptions before production. If records must be removed, use a controlled, approved process with documented scope and evidence; do not let ordinary managers/staff erase history.

**Acceptance implications:** test permissions around retention operations; backup/export behavior must disclose retained history; deletion must not silently break reconciliation.

**Status:** OPEN — NOT APPROVED.

### DD-13 — How is the initial business owner established?

**Risk:** a public registration flow must not allow a user to claim an existing business or become owner of a tenant they do not control.

**Options**
- **A. Verified creator bootstrap:** the authenticated creator creates a new business and is atomically assigned the initial owner membership.
- **B. Invitation-only onboarding:** an existing authorized owner or platform administrator provisions the business and owner.
- **C. Assisted/manual onboarding:** an operator verifies business identity and creates the initial owner.

**Recommended:** Option A for self-service new-business registration, with uniqueness checks and an atomic create-business-plus-owner-membership transaction. Existing businesses and ownership transfers require a separate verified process. Avoid claiming legal ownership based only on a typed business name.

**Acceptance implications:** concurrent onboarding cannot create conflicting owners; a user cannot claim an existing tenant; owner transfer requires explicit verification, confirmation and audit.

**Status:** OPEN — NOT APPROVED.

### DD-14 — Business closure, deletion and data export

**Options**
- **A. Soft-close only:** disable new operations while retaining records for access/export and obligations.
- **B. Owner-requested deletion:** permanent deletion after an explicit process and retention checks.
- **C. Mixed lifecycle:** close first; allow export; apply a defined retention period; delete/anonymize only when permitted.

**Recommended:** Option C with soft-close as the immediate state. Closing a business should stop new sales and membership changes except authorized recovery/admin tasks. Owner export should be available before any permitted deletion. Define treatment of audit, financial and legally required records; do not promise immediate erasure where retention obligations apply.

**Acceptance implications:** closed businesses cannot continue normal operations; closure is audited; restore/reopen permissions are defined; deletion cannot orphan cross-referenced records.

**Status:** OPEN — NOT APPROVED.

### DD-15 — How should financial metrics be defined?

**Problem:** a generic “profit” label can mislead if expenses, taxes, owner withdrawals, stock purchases, refunds or cost snapshots are treated inconsistently.

**Proposed metric definitions for review**
- **Gross sales:** completed sale value before voids/refunds, using the agreed discount/tax inclusion convention.
- **Net sales:** gross sales less approved discounts, voids and refunds under the defined accounting treatment.
- **Cost of goods sold:** sale quantity multiplied by immutable sale-time unit cost, adjusted for returns/refunds under the agreed rule.
- **Gross profit:** net sales excluding pass-through tax, less cost of goods sold, under the chosen tax/discount policy.
- **Operating expenses:** approved expense records in the selected period; stock purchases should not automatically be double-counted as both inventory cost and operating expense.
- **Net operating result:** gross profit less defined operating expenses; label it as an operational estimate unless the product implements a complete accounting model.
- **Cash collected:** actual recorded/verified receipts by method, distinguished from sales value and unpaid balances.

**Recommended:** show clearly defined sales, COGS, gross profit, expenses and “estimated operating result” rather than claiming formal accounting net profit until accounting rules are complete. Display payment collection separately from revenue.

**Acceptance implications:** publish formulas in the product help/report UI; test each formula against a hand-calculated fixture including voids, refunds, discounts, taxes and expense categories.

**Status:** OPEN — NOT APPROVED.

## 4. Cross-decision dependencies

Some decisions cannot be finalized independently:

- DD-05, DD-06, DD-07 and DD-08 jointly define checkout validation and payment reconciliation.
- DD-04 and DD-11 determine which sensitive financial fields may be displayed or exported.
- DD-10 and DD-11 determine backup schema, restore safety and historical identity handling.
- DD-12 and DD-14 determine what may be retained or deleted when a business closes.
- DD-13 and DD-02 determine secure owner bootstrap, invitation and role administration.
- DD-15 depends on DD-05, DD-06 and the treatment of refunds, tax, discounts and stock purchases.

A dependent workflow must not be implemented until its prerequisite decisions are approved.

## 5. Suggested decision order

To minimize rework, resolve in this order:
1. DD-13 owner bootstrap and DD-02 membership administration.
2. DD-01 expense permissions and DD-03 critical settings.
3. DD-04 sensitive cost/margin visibility.
4. DD-05 through DD-09 payment, currency, tax, quantity and settlement semantics.
5. DD-15 financial metric definitions.
6. DD-11 backup content and DD-10 restore mode.
7. DD-12 retention and DD-14 business closure/deletion.

This is a suggested review order, not an instruction to accept the recommendations.

## 6. Approval recording format

When a decision is made, update its entry with:
- **Decision:** selected option or exact custom rule.
- **Approved by:** user confirmation reference/date.
- **Scope:** first release, later release or business-configurable.
- **Constraints:** exceptions and limits.
- **Acceptance evidence:** tests or reviewer evidence required.
- **Status:** Approved, Rejected, Deferred or Superseded.

Do not change an entry to Approved based only on silence, a generic “continue”, or the existence of a recommendation.

## 7. Current readiness effect

**Status: all DD-01 through DD-15 remain OPEN — NOT APPROVED.**

The six earlier product decisions remain approved. This register does not authorize:
- executable application or parser code changes;
- SQL creation or execution;
- Supabase/database access or mutation;
- test code, test execution, dependency installation or CI/workflow changes;
- production changes, merge or deployment;
- paid infrastructure or external service commitments.

The v2.3 parser approval remains separate and blocked. Any future implementation or evidence collection requires its own explicit, scope-specific authorization.

## 8. Related documents

- Product requirements: `docs/MINI-MART-CONTROL-V3-PRODUCT-REQUIREMENTS-AND-ACCEPTANCE.md`
- Frontend remediation: `docs/MINI-MART-CONTROL-V3-FRONTEND-REMEDIATION-AND-ACCEPTANCE-SPECIFICATION.md`
- Technical architecture: `docs/MINI-MART-CONTROL-V3-TECHNICAL-ARCHITECTURE-AND-IMPLEMENTATION-READINESS-PLAN.md`
- This register: `docs/MINI-MART-CONTROL-V3-DETAILED-DESIGN-DECISION-REGISTER.md`
