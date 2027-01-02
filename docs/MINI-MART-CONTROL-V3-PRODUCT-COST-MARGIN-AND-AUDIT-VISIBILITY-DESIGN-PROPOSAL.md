# Mini-Mart Control V3 — Product Cost, Margin and Audit-Information Visibility Design Proposal

**Status:** Proposed detailed design; DD-04 remains OPEN — NOT APPROVED.  
**Target branch:** `product-kit-foundation`  
**Authority baseline:** `docs/MINI-MART-CONTROL-V3-PRODUCT-REQUIREMENTS-AND-ACCEPTANCE.md`  
**Decision register:** `docs/MINI-MART-CONTROL-V3-DETAILED-DESIGN-DECISION-REGISTER.md`  
**Related proposals:** Technical architecture and implementation readiness; critical settings and owner-only permission design.

## 1. Purpose and decision boundary

This document expands DD-04: which product cost, margin, financial-performance and audit information each role may view, and how those permissions apply consistently across every data surface.

The six previously approved V3 product decisions remain unchanged. In particular:
- staff may see only their own sales and expenses;
- managers and owners may see shop-wide sales and expenses;
- business data must remain isolated by tenant and protected at the server/data boundary;
- the stock movement ledger is mandatory;
- payments must distinguish staff-recorded methods from independently verified settlement;
- backup export and restore are owner-only and must preserve the approved history requirements.

Those approvals do not, by themselves, settle the visibility of product purchase cost, gross margin, supplier information, detailed audit records or financial-performance calculations. Those matters remain open under DD-04.

This is a documentation-only proposal. It is not an implementation, schema, migration, SQL plan, test implementation, or authorization to inspect or modify Supabase or production systems.

## 2. Design principles

1. **Least privilege:** expose only information needed for the role's approved work.
2. **Server-side enforcement:** permissions apply to queries, direct record access, exports, reports, RPC/API responses and background jobs—not only visible interface controls.
3. **Tenant isolation:** every record and derived result must be scoped to the authenticated user's active membership in the exact business.
4. **Consistent policy:** the same field must not be hidden on a screen but exposed through search, CSV, browser state, receipt payloads or an alternate endpoint.
5. **Separate operational facts from sensitive financial facts:** selling price, quantity and sale status are not the same as acquisition cost, margin or supplier terms.
6. **Historical accuracy:** historical cost and margin must use transaction-time evidence where available; current product cost must not be substituted silently.
7. **Purpose limitation:** detailed audit data is for authorized oversight and investigation, not general browsing by every shop member.
8. **No false accounting claims:** operational summaries must not be labelled formal net profit or complete accounts unless all required accounting inputs and rules are defined and validated.
9. **Data minimization:** do not expose credentials, secrets, personal data or unrelated business records as part of audit visibility.
10. **Default deny:** new sensitive fields and newly introduced data surfaces remain unavailable to roles unless explicitly classified.

## 3. Information classes

The following classes provide a proposed vocabulary for the access matrix.

| Class | Information | Examples |
|---|---|---|
| A — Operational product data | Information needed to identify and sell stock | Product name, SKU, category, selling price, active/archive status |
| B — Operational stock data | Current quantity and routine stock status | Available quantity, low-stock indicator, stock movement type and quantity |
| C — Transaction data | Sale and expense records within the role's approved scope | Sale date, items, quantities, selling price, payment method/state, expense amount |
| D — Cost and supplier data | Acquisition and sourcing information | Unit purchase cost, supplier identity, supplier contact, purchase reference, landed cost |
| E — Derived financial analysis | Calculations based on revenue and cost | Gross profit, gross margin percentage, markup, cost contribution |
| F — Detailed audit/security data | Evidence about changes and access-sensitive events | Actor IDs, role changes, before/after values, privileged actions, security events |
| G — Safe operational history | Non-sensitive history needed to explain business operations | Stock adjustment reason, void reason, product archive event, transaction reference |
| H — Restricted secrets and credentials | Authentication and integration secrets | Passwords, access tokens, API keys, webhook secrets, private keys |

Classification is field-level. A record may contain several classes. A role's permission to view a record does not imply permission to view every field in that record.

## 4. Proposed role visibility matrix

This matrix is a proposal for decision review, not an approved change to the role policy.

| Information class | Staff | Manager | Owner |
|---|---|---|---|
| A — Operational product data | View | View/manage products under approved product permissions | View/manage |
| B — Operational stock data | View operational quantity/status; no unauthorized adjustments | View; manage stock only through approved audited operations | View; manage through approved operations |
| C — Transaction data | Own sales and own expenses only | Shop-wide sales and expenses | Shop-wide sales and expenses |
| D — Cost and supplier data | Proposed: hidden | Proposed: view | Proposed: view |
| E — Derived financial analysis | Proposed: hidden | Proposed: view, with defined formulas and caveats | Proposed: view, with defined formulas and caveats |
| F — Detailed audit/security data | Proposed: own relevant activity summary only | Proposed: limited operational audit, no security/ownership administration | Proposed: full business audit subject to sensitive-data redaction |
| G — Safe operational history | View only where needed for assigned operations; own relevant actions | Shop-wide operational history | Shop-wide operational history |
| H — Secrets and credentials | Never view | Never view | Never view in plaintext through ordinary application screens |

**Important:** the proposal recommends hiding product cost and margin from staff while making them available to managers and owners. This is a recommendation only. DD-04 remains open until the user confirms or changes it.

“Owner can view” does not mean credentials should be displayed in plaintext. Secrets should be masked, stored securely and exposed only through controlled actions such as rotation or reconnection.

## 5. Proposed field-level visibility

### 5.1 Product catalogue and product detail

| Field | Staff | Manager | Owner |
|---|---|---|---|
| Product name, SKU, category | View | View/edit as authorized | View/edit |
| Selling price | View | View/edit as authorized | View/edit |
| Current stock quantity | View | View | View |
| Low-stock threshold/status | Proposed view | View/manage if authorized | View/manage |
| Active/archive status | View | View/manage as authorized | View/manage |
| Current unit purchase cost | Proposed hidden | Proposed view | Proposed view |
| Supplier identity/contact | Proposed hidden | Proposed view | Proposed view |
| Cost change history | Proposed hidden | Proposed view | Proposed view |
| Internal product notes | Proposed hidden unless explicitly classified | Proposed view | View |

The interface must not send hidden cost fields to staff clients and merely conceal them with CSS or conditional rendering. If a role cannot view a field, the server response should omit or safely redact it.

### 5.2 Sales and sale items

| Field | Staff | Manager | Owner |
|---|---|---|---|
| Sale ID/reference, date, status | Own sales | Shop-wide | Shop-wide |
| Sale items, quantities and selling prices | Own sales | Shop-wide | Shop-wide |
| Payment method and staff-recorded status | Own sales | Shop-wide | Shop-wide |
| Independently verified settlement evidence | Own sale view only if approved; never imply verification | Shop-wide evidence/status | Shop-wide evidence/status |
| Unit cost snapshot and line cost | Proposed hidden | Proposed view | Proposed view |
| Gross profit/margin per line or sale | Proposed hidden | Proposed view | Proposed view |
| Void reason and actor | Own sale's relevant status/reason | Shop-wide | Shop-wide |
| Internal risk/security annotations | Hidden | Hidden unless separately authorized | Restricted owner access if defined |

The approved rule that staff see only their own sales remains in force. The proposal does not expand staff access to other employees' transactions.

### 5.3 Expenses

| Field | Staff | Manager | Owner |
|---|---|---|---|
| Own expense records | View own records | View | View |
| Other staff expense records | No | View | View |
| Amount, date, category, description | Own records | Shop-wide | Shop-wide |
| Receipt or supporting attachment | Own attachment subject to privacy controls | Shop-wide subject to privacy controls | Shop-wide subject to privacy controls |
| Audit trail and corrections | Proposed own-action summary | Proposed operational detail | Proposed full detail with redaction |

Whether staff may create or edit expenses, and how submitted expenses are corrected, remains an unresolved decision under DD-01. This document does not decide it.

### 5.4 Stock movement ledger

The approved stock movement ledger remains mandatory. Proposed visibility:

| Ledger field | Staff | Manager | Owner |
|---|---|---|---|
| Product, movement type, quantity delta, timestamp | View operationally relevant movements; exact scope open | Shop-wide | Shop-wide |
| Current balance and source transaction reference | View where operationally required | View | View |
| Reason for adjustment/damage/expiry | Proposed view for operational transparency | View | View |
| Actor identity | Proposed display name for relevant action, not internal identifiers | View | View |
| Cost valuation or financial impact | Proposed hidden | Proposed view if supported | Proposed view if supported |
| Security-sensitive metadata | Hidden | Hidden | Restricted, redacted access |

Stock ledger access must not provide a way to alter historical movements. Corrections must use approved new movement events, not mutation or deletion of prior ledger entries.

## 6. Detailed audit-information policy proposal

Audit information should be separated into at least three levels.

### 6.1 Operational activity history

Examples:
- product created, edited or archived;
- stock restock, sale deduction, void reversal, damage/expiry and manual adjustment;
- sale void and reason;
- expense submission or correction event;
- routine receipt or catalogue setting change.

Proposed access:
- staff: their own relevant activity and operational history needed for assigned work;
- manager: shop-wide operational history;
- owner: shop-wide operational history.

### 6.2 Privileged business administration history

Examples:
- membership invitation, role assignment, suspension or removal;
- critical setting changes;
- backup export or restore;
- ownership recovery/transfer;
- business closure or reopening.

Proposed access:
- staff: no detailed access; a user may see a safe notice about their own membership state where appropriate;
- manager: no access unless a specific action requires a limited confirmation;
- owner: view relevant business administration events, with secret and personal-data redaction.

Membership and ownership permissions remain subject to DD-02 and the separate owner-bootstrap/lifecycle proposals.

### 6.3 Security and authentication history

Examples:
- authentication failures and suspicious session events;
- session revocation;
- credential or integration-secret rotation;
- authorization denials involving sensitive operations;
- security policy changes.

Proposed access:
- staff: no detailed security log; user-facing account notices only;
- manager: no detailed security log by default;
- owner: limited security event summaries and controlled investigation details, with personal-data minimization;
- platform/security operators: any exceptional access must be separately governed, purpose-limited and audited.

No role should receive passwords, access tokens, private keys, raw invitation tokens, session secrets or webhook signing secrets in audit records.

## 7. Derived financial metrics and calculation safeguards

DD-04 must distinguish access to calculations from confidence in those calculations.

### 7.1 Candidate metric definitions

- **Sales revenue:** sum of completed sale line selling amounts under a documented treatment of discounts, tax and voids.
- **Recorded cost of goods sold (COGS):** sum of sale-time unit cost snapshots multiplied by sold quantities, under an explicitly selected costing method.
- **Gross profit:** defined revenue basis minus recorded COGS.
- **Gross margin percentage:** gross profit divided by the defined revenue basis, with an explicit zero/negative denominator rule.
- **Markup percentage:** gross profit divided by the applicable cost basis, with an explicit zero-cost rule.
- **Recorded expenses:** expense entries included under the approved expense policy and reporting period.
- **Operating result estimate:** only if its included/excluded categories are explicitly enumerated and it is labelled as an estimate rather than formal net profit.

These are candidate definitions, not final accounting policy. Tax treatment, discounts, returns/refunds, payment settlement, stock valuation, purchase costs, expense recognition and other accounting inputs require explicit product decisions.

### 7.2 Cost snapshot requirement

Historical margin must not be calculated by multiplying historical sold quantities by the product's current purchase cost.

If historical gross profit or margin is to be shown, the product and sale model must preserve an appropriate immutable sale-time cost basis for each sale item, with provenance and costing policy. Whether and how that cost snapshot is captured is an implementation dependency requiring separate design and approval.

Where the cost basis is missing, incomplete or not trustworthy:
- do not silently substitute current cost;
- do not present the result as verified profit;
- label the metric unavailable or incomplete;
- disclose the missing-data condition in reports and exports.

### 7.3 Avoid misleading “net profit”

A simple sales-minus-expenses figure may omit inventory valuation, taxes, refunds, liabilities, fees, unpaid supplier balances, depreciation and other accounting entries. Unless the product's accounting model explicitly covers the required inputs, use a label such as **recorded operating summary** or **estimated result**, with a clear formula and limitations. Do not label it formal net profit.

## 8. Enforcement across every data surface

The approved policy must apply consistently to all of the following:

| Surface | Required control |
|---|---|
| Product list/search | Server returns only fields authorized for the actor |
| Product detail | Direct lookup enforces tenant and field permissions |
| Product create/edit/archive | Mutation permissions remain separately enforced; hidden fields cannot be overwritten through broad payloads |
| Sales list | Staff receive own sales only; manager/owner receive shop-wide sales |
| Sale detail | Same row scope and field-level visibility as list |
| Expenses list/detail | Staff receive own expenses only; manager/owner receive shop-wide records |
| Reports/dashboard | Query scope and metric inputs respect role and business boundaries |
| CSV/PDF exports | Same row and field permissions as the source view; no hidden columns in export payloads |
| Receipts | Customer-facing document contains only intended sale/payment details; never expose internal costs, margins or audit metadata |
| Stock ledger | Role-scoped events and redacted actor details as approved |
| Audit viewer | Separate operational, privileged-administration and security categories |
| API/RPC endpoints | Enforce permissions independently of client UI |
| Search/autocomplete | No inference or leakage through result labels, counts, snippets or filters |
| Notifications | Do not include hidden financial or audit fields in push/email/message payloads |
| Browser cache/local state | Do not retain fields the current role is not authorized to receive |
| Backup/restore | Preserve approved history; export/restore remains owner-only under approved decision |
| Background jobs | Use explicit service authorization and tenant scope; do not bypass field classification |

A hidden column is not protected if its value remains in the network response, JavaScript state, downloadable export, notification, error message or browser cache.

## 9. Data minimization and privacy safeguards

- Use display names for routine operational attribution where appropriate; avoid exposing internal account identifiers unnecessarily.
- Restrict sensitive audit details to the smallest authorized audience.
- Redact personal contact details and sensitive attachment contents unless needed for a defined business purpose.
- Do not expose credentials or secret values in any ordinary application response.
- Avoid placing detailed audit payloads in analytics, client logs or third-party monitoring by default.
- Apply tenant scoping before aggregation; never aggregate records across businesses for an ordinary tenant report.
- Ensure error messages do not reveal whether another business's record or hidden field exists.
- Apply consistent access controls to attachment download URLs and storage objects, not only database metadata.

## 10. Abuse cases and required safeguards

| Abuse or failure | Required safeguard |
|---|---|
| Staff reads another staff member's sale by changing an ID | Server-side row scope on direct detail access |
| Staff sees unit cost in a product response despite a hidden UI column | Field-level response minimization |
| Staff downloads hidden cost through CSV or report endpoint | Reuse the same authorization policy for exports and aggregates |
| Manager accesses another business's margin | Membership and tenant scope enforced before query and aggregation |
| Client submits a forged role or actor ID | Derive identity and role from trusted server context |
| Historical margin changes when current product cost is edited | Immutable sale-time cost basis and defined costing policy |
| Report labels incomplete arithmetic as net profit | Formula definition, completeness checks and honest labels |
| Receipt leaks cost or internal audit metadata | Explicit receipt field allowlist |
| Search results reveal hidden product cost or private audit events | Apply field and row permissions before search projection |
| Notification includes sensitive financial detail | Safe notification templates and payload minimization |
| Audit log exposes token or password | Secret redaction and prohibition on logging secret values |
| Backup or restore bypasses role visibility | Owner-only backup controls and approved restore validation |

## 11. DD-04 acceptance criteria

A future implementation is not acceptable unless all applicable criteria are demonstrated:

1. Staff can access only their own sales and expenses; direct record access cannot bypass that scope.
2. Managers and owners can access shop-wide sales and expenses within their own business only.
3. Product cost and supplier fields follow the finally approved role matrix across all endpoints and surfaces.
4. Margin and cost-derived metrics are not exposed to roles that are not authorized to see their underlying sensitive data, unless an explicitly approved aggregate exception exists.
5. Hidden fields are omitted or safely redacted server-side; they are not merely hidden in the interface.
6. Lists, detail views, search, dashboards, reports, exports, receipts and notifications apply consistent permissions.
7. A user cannot retrieve another business's data by changing a business, product, sale, expense or audit identifier.
8. Aggregations are tenant-scoped before calculation.
9. Audit categories enforce distinct access policies for operational, privileged-administration and security events.
10. Audit records do not disclose passwords, tokens, private keys or secret values.
11. Historical margin never silently uses current product cost in place of missing sale-time cost.
12. Incomplete or unsupported financial metrics are labelled unavailable/incomplete or clearly qualified.
13. No incomplete operational calculation is represented as formal net profit.
14. Backup and restore visibility and execution remain consistent with the approved owner-only policy.
15. Permission coverage includes staff, manager, owner, non-member, anonymous and wrong-business contexts, once tests are separately authorized.
16. The same access policy is verified for direct API/RPC calls and not only the browser interface.

## 12. Open questions requiring product approval

The following questions remain unresolved and must not be inferred from this proposal:

1. Should staff be able to view current unit purchase cost? The recommendation is no.
2. Should managers be able to view product cost and supplier information? The recommendation is yes, within their own business.
3. Should staff see their own sale's gross profit or margin, without access to other staff records? The recommendation is no for the first release.
4. Should managers see gross profit and margin, or only product cost and sales totals? The recommendation is to permit margin only after formula and cost-snapshot reliability are defined.
5. Which supplier fields are sensitive, and should supplier contact details be restricted further than unit cost?
6. Should staff see all stock movement reasons, or only movements relevant to their assigned operations?
7. Should managers see detailed actor identifiers and before/after values for every operational audit event?
8. Which privileged administration events should be visible to the owner, and should any be visible to managers?
9. Should users see a limited personal activity history, and which event types qualify?
10. Which costing method is intended for the first release, and how will cost snapshots be captured and corrected?
11. Which revenue, discount, tax, void, refund and expense rules define each financial metric?
12. Which fields may be included on customer receipts and exported reports?
13. Should any aggregate financial indicator be available to staff without revealing item-level cost or margin?
14. What retention and legal/privacy rules govern detailed audit history and supporting attachments?

## 13. Explicit decision record

**DD-04 — Product cost, margin and audit-information visibility**

- **Recommended staff baseline:** operational product and stock information; own sales and expenses only; no current purchase cost, supplier terms, margin or detailed privileged/security audit data.
- **Recommended manager baseline:** shop-wide sales and expenses; product cost and supplier information; operational audit history; margin only when its formula and source cost data are reliable and explicitly approved.
- **Recommended owner baseline:** shop-wide operational and financial information plus appropriately redacted privileged administration and security summaries; secrets remain protected and are not displayed in plaintext.
- **Enforcement requirement:** identical row/field policy across UI, API/RPC, search, reports, exports, receipts, notifications, browser state and direct record access.
- **Financial integrity requirement:** no silent use of current cost for historical margin; no unsupported “net profit” claim.
- **Status:** OPEN — NOT APPROVED.

Recommendations are not user decisions. Approval must identify the selected role visibility for each sensitive category and any exceptions. A general instruction to continue work does not approve DD-04.

## 14. Implementation and authorization boundary

This document does not authorize:
- executable application or parser code;
- test code or test execution;
- dependency installation;
- CI or workflow changes;
- SQL, schema changes, migrations or Supabase/database access;
- production configuration or data changes;
- merge, release or deployment;
- paid infrastructure or services.

Those actions require separate, explicit authorization within their applicable scope. The existing documentation-only authorization remains unchanged.

## 15. Review outcome

**Document outcome:** proposed DD-04 visibility design recorded.  
**DD-04:** OPEN — NOT APPROVED.  
**Approved V3 decisions:** unchanged.  
**Implementation readiness:** unchanged; this document does not establish implementation readiness.  
**Next documentation dependency:** review DD-04's role/field visibility choices, then prepare a cross-surface access-control acceptance matrix without changing approved policies.
