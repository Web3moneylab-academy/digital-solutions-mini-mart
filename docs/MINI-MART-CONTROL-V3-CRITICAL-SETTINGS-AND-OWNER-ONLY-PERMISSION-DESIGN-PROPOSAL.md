# Mini-Mart Control V3 — Critical Settings and Owner-Only Permission Design Proposal

**Status:** Proposed detailed design; DD-03 remains OPEN — NOT APPROVED.  
**Target branch:** `product-kit-foundation`  
**Authority baseline:** `docs/MINI-MART-CONTROL-V3-PRODUCT-REQUIREMENTS-AND-ACCEPTANCE.md`  
**Decision register:** `docs/MINI-MART-CONTROL-V3-DETAILED-DESIGN-DECISION-REGISTER.md`  
**Related proposals:** Owner bootstrap and membership lifecycle; Technical architecture and implementation readiness plan.

## 1. Purpose and decision boundary

This document expands DD-03: which business settings must be restricted to the owner, which may be delegated, and how unclassified settings should be handled.

The six previously approved V3 product decisions remain unchanged. In particular, critical shop settings are owner-only, backup export and restore are owner-only, and managers may manage products and void completed sales with a mandatory reason and audit trail.

The exact critical-settings allowlist and any manager-delegable settings have not yet been approved. This proposal does not silently adopt its recommendations.

This is documentation only. It is not an implementation, schema, migration, SQL plan, test implementation, or authorization to inspect or modify Supabase or production systems.

## 2. Design principles

1. **Default deny:** a setting is owner-only unless it is explicitly classified otherwise.
2. **Server enforcement:** permission checks must apply to every mutation path, including direct API/RPC calls and administrative interfaces. Hiding a control in the browser is not authorization.
3. **Business scope:** the actor must be an active member of the exact business whose setting is being changed.
4. **No role self-escalation:** a setting change must not let a manager or staff member grant themselves additional authority.
5. **Historical integrity:** changing a current setting must not silently rewrite completed sales, payment evidence, stock movements, or prior audit records.
6. **Safe auditability:** record who changed a setting, when, what changed and the outcome; do not log secrets or sensitive credentials.
7. **Atomicity:** settings that must change together should not be left in a partially applied state.
8. **Explicit classification:** new settings must be classified before they become available to non-owner roles.

## 3. Proposed settings classification

The table below is a proposed starting classification for review, not an approved permission matrix.

| Setting category | Examples | Staff | Manager | Owner |
|---|---|---:|---:|---:|
| Business identity | Legal/business name, registration identifiers, ownership identity | No | No | Manage |
| Business profile | Public display name, address, contact details | No | No | Manage |
| Business timezone | IANA timezone used for business-day boundaries and reports | No | No | Manage |
| Base currency | Currency used for pricing and financial records | No | No | Manage |
| Tax policy | Tax registration/configuration, rates, inclusive/exclusive treatment | No | No | Manage |
| Discount policy | Allowed discount types, limits, approval rules | No | No | Manage |
| Payment configuration | Supported payment methods, settlement references and verification policy | No | No | Manage |
| Membership and roles | Invitations, role assignment, suspension, removal, ownership transfer | No | No under current baseline | Manage, subject to DD-02 |
| Security and sessions | Session policy, authentication controls, integration credentials | No | No | Manage |
| Integrations and secrets | API credentials, webhooks, external service connections | No | No | Manage |
| Backup and restore | Export, restore, backup retention configuration | No | No | Manage |
| Data retention | Audit, sales, stock history retention and legal holds | No | No | Manage |
| Business lifecycle | Close, reopen, transfer or delete a business | No | No | Manage, subject to separate lifecycle policy |
| Receipt presentation | Non-financial footer text, display preferences | No | Proposed limited edit | Manage |
| Catalogue presentation | Non-financial display order, optional descriptions and labels | No | Proposed limited edit | Manage |
| Interface preferences | Theme, density, local display preferences | Personal only | Personal only | Personal only |

**Important distinctions:**
- “Manage” means a capability for the owner, not that every change is immediately effective or exempt from validation.
- Manager access to receipt or catalogue presentation is only a proposal. It must be explicitly approved and precisely scoped.
- Personal interface preferences may be user-local and need not be treated as business settings if they do not affect shared data or business operations.
- Membership and role administration remains governed by DD-02. This table does not approve manager invitations.
- Ownership transfer, closure and deletion require separate policy decisions and must not be treated as ordinary profile edits.

## 4. Proposed critical-settings allowlist

The following categories are recommended as owner-only for the first release:

### 4.1 Identity and business ownership
- Legal identity and registration information.
- Business ownership and ownership transfer.
- Business claim or recovery status.
- Tenant lifecycle status.

### 4.2 Financial foundations
- Base currency.
- Business timezone where it affects transaction dates, daily summaries or reporting.
- Tax configuration and tax calculation policy.
- Discount rules and financial calculation policy.
- Receipt numbering or financial document sequence configuration, if introduced.
- Payment methods, settlement policy and verification configuration.

### 4.3 Access and security
- Membership and role administration, subject to the final DD-02 decision.
- Authentication and session policy.
- Security-sensitive account recovery controls.
- Integration credentials, signing secrets, webhook configuration and API tokens.
- Any configuration capable of bypassing role enforcement or tenant isolation.

### 4.4 Data protection and lifecycle
- Backup export and restore.
- Retention periods, legal holds and deletion/anonymization controls.
- Business closure, reopening and deletion.
- Data export settings that expose shop-wide or sensitive records.

**Recommended rule:** if a setting affects ownership, money, security, tenant boundaries, retention, recovery or access to historical data, it is critical and owner-only unless a separately approved policy says otherwise.

## 5. Proposed manager-delegable settings

The following low-risk categories may be considered for manager delegation:

- Receipt footer text that does not change legal, tax or payment claims.
- Non-financial catalogue presentation, such as display order or descriptive labels.
- Operational display preferences shared by the shop, provided they do not alter pricing, inventory, tax, payment, access or historical records.

Any delegated setting should have:
- a narrowly defined field allowlist;
- validated length, format and permitted values;
- server-side role enforcement;
- audit history;
- no hidden side effects on completed transactions;
- no ability to modify an unclassified field through a broad object update.

A manager must not be able to submit an entire settings object and thereby overwrite owner-only fields alongside a permitted field. Updates should be restricted to explicitly authorized properties.

## 6. Setting-change control model

The following control model is proposed:

1. **Identify the setting:** map the requested field to a documented category and sensitivity class.
2. **Resolve the actor:** derive the authenticated user identity from the server-side session.
3. **Resolve business membership:** confirm active membership in the target business.
4. **Authorize the exact field:** check the actor's role against the field-level permission, not merely a broad “manage settings” flag.
5. **Validate the value:** enforce type, format, range, allowed values and cross-field consistency.
6. **Check dependencies:** identify whether the change affects financial calculations, reporting periods, integrations, access, or historical interpretation.
7. **Confirm high-impact changes:** require an explicit confirmation or re-authentication where the approved risk policy requires it.
8. **Apply atomically:** prevent partial changes when multiple dependent settings must move together.
9. **Record audit evidence:** preserve actor, business, field/category, old and new non-secret values or safe summaries, server timestamp and outcome.
10. **Notify where required:** ownership, security, payment, tax and lifecycle changes may require owner notification or an independent recovery channel.

This model is a proposal. Exact confirmation, re-authentication and notification requirements remain to be decided.

## 7. Historical and operational consequences

Changing a current setting must not silently alter historical facts.

Examples:

- **Timezone:** future business-day calculations may use the new timezone from a defined effective point. Historical transaction timestamps remain unchanged. Reports must state which timezone governs their date boundaries.
- **Currency:** a currency change must not reinterpret old numeric amounts as a different currency. If currency conversion is ever supported, it requires explicit conversion records and historical preservation.
- **Tax:** changing a tax rate must not recalculate completed sale lines. Each completed sale must retain its sale-time tax treatment and calculation evidence, if tax is enabled.
- **Discount policy:** new limits apply prospectively. Completed sales retain their original discount values and approval evidence.
- **Payment methods:** disabling a method must not erase old payment records or references.
- **Receipt presentation:** changing a footer must not mutate archived receipt evidence if immutable receipt snapshots are required by the final product policy.
- **Membership:** changing a role must not rewrite the actor attribution on earlier sales, expenses, stock movements or audit events.
- **Retention:** a retention-policy change must not silently delete records; legal holds and required auditability must be respected.

## 8. Audit requirements

For a setting change, the audit record should preserve, where applicable:

- business identifier;
- authenticated actor identifier;
- actor role at the time of the change;
- setting category and field identifier;
- previous value and new value, or a safe redacted summary;
- server-authoritative timestamp;
- reason or change note for high-impact changes;
- request/correlation identifier;
- result (accepted, rejected or failed);
- effective time if different from the change time.

Do not store passwords, access tokens, API secrets, private keys, invitation tokens or other credentials in audit logs. For secret rotation, record the secret identifier or configuration name and the rotation outcome, not the secret value.

Audit retention and immutability details remain subject to DD-12 and the broader retention policy.

## 9. Abuse cases and required safeguards

| Abuse or failure | Required safeguard |
|---|---|
| Staff or manager edits an owner-only field through a direct API call | Server-side field-level authorization |
| Manager updates an entire settings object to alter a hidden critical field | Explicit field allowlist and rejection of unknown/unauthorized properties |
| User changes the business ID in a request | Validate membership and tenant scope for every operation |
| Client supplies a forged role or actor ID | Derive actor and role from trusted server-side context |
| Timezone change shifts daily reports unexpectedly | Explicit effective-time rule and clear report timezone |
| Currency change reinterprets old sales | Preserve transaction currency and historical snapshots |
| Tax or discount change rewrites old sale totals | Immutable sale-time financial facts |
| Secret appears in an audit record | Redaction and secret-safe audit schema |
| New setting is added without permission classification | Default owner-only until reviewed |
| Partial update leaves payment or tax configuration inconsistent | Validate dependencies and apply atomically |
| Restore payload changes critical settings or owner identity | Enforce restore policy; never import privileged membership or secrets from untrusted backups |

## 10. DD-03 acceptance criteria

A future implementation is not acceptable unless all applicable criteria are demonstrated:

1. Staff cannot change critical settings through the UI, direct API/RPC calls, exports or alternate mutation paths.
2. Managers cannot change critical settings through the UI, direct API/RPC calls, exports or alternate mutation paths.
3. Owner-only enforcement is performed at the trusted server/data boundary.
4. A manager can change only explicitly approved delegable fields; all other fields are rejected even when bundled in the same request.
5. Unclassified settings default to owner-only.
6. A caller cannot change another business's settings by substituting a business identifier.
7. The server derives actor identity and role; client-supplied actor/role values cannot grant permission.
8. Setting values and cross-field dependencies are validated server-side.
9. Failed multi-setting changes do not leave partially applied configuration.
10. Setting changes preserve historical transaction facts and sale-time financial snapshots.
11. High-impact changes produce auditable records with safe redaction.
12. Secrets and credentials never appear in audit history, exports or user-visible error messages.
13. Restore cannot import unauthorized ownership, role, session, credential or security changes.
14. The user interface clearly distinguishes business-wide settings from personal display preferences.
15. Permission tests cover staff, manager, owner, non-member, anonymous and wrong-business contexts once testing is separately authorized.

## 11. Open questions requiring product approval

The following questions remain unresolved:

1. Should managers be allowed to edit receipt footer text?
2. Should managers be allowed to edit catalogue display order and non-financial descriptions?
3. Should business contact details be owner-only, or may managers update operational contact information?
4. Should timezone be permanently owner-only, with an effective-date workflow?
5. Should a currency change be prohibited after the first completed sale, or handled through a controlled migration/reopening process?
6. Which tax and discount controls are in scope for the first release?
7. Which changes require re-authentication, owner notification or a second approval?
8. Should some high-impact changes have a cooling-off period or delayed activation?
9. Which settings must be included in backup, and which must be reconstructed manually after restore?
10. Which settings are personal preferences rather than business-wide configuration?

## 12. Explicit decision record

**DD-03 — Critical settings and owner-only permissions**

- **Recommended starting position:** owner-only allowlist for identity, ownership, timezone, currency, tax, discount, payment, membership, security, integrations, backup/restore, retention and business lifecycle settings.
- **Proposed manager delegation:** only narrowly defined non-financial receipt/catalogue presentation fields, if expressly approved.
- **Default for unclassified settings:** owner-only.
- **Status:** OPEN — NOT APPROVED.

Recommendations are not user decisions. A later approval must identify the exact categories and any exceptions. A general instruction to continue work does not approve DD-03.

## 13. Implementation and authorization boundary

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

## 14. Review outcome

**Document outcome:** proposed DD-03 design recorded.  
**DD-03:** OPEN — NOT APPROVED.  
**Implementation readiness:** unchanged; this document does not establish implementation readiness.  
**Next documentation dependency:** resolve DD-03 and then prepare the field-level permission and audit acceptance specification without changing approved policies.
