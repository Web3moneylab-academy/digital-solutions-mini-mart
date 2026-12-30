# DIGITAL SOLUTIONS Mini-Mart Cloud — Super Admin Console

**Status:** Architecture specification only; not implemented, tested, or approved for production.  
**Branch:** `product-kit-foundation`  
**Date:** 2026-12-30

## 1. Purpose and product boundary

Provide authorized DIGITAL SOLUTIONS platform staff with a controlled operational workspace for Mini-Mart Cloud: shop onboarding, subscription administration, backup monitoring, support triage, and platform health.

The console is for the hosted Cloud edition only. It must not become a dependency of the one-time customer-hosted Reusable Kit. The kit remains independently deployable and operable without platform staff accounts, platform APIs, or Cloud billing services.

This specification does not authorize changes to the live Mini-Mart, its Supabase project, database, Edge Functions, cron, Storage, credentials, or GitHub `main` branch.

## 2. Non-negotiable security principles

1. **Separate platform identity from shop membership.** A platform operator is not an owner, manager, or cashier of every tenant.
2. Never add a global `platform_admin` role to `business_members`. That table remains exclusively for tenant-level roles: owner, manager, cashier.
3. Platform staff permissions are checked server-side on every request. Hiding controls in the browser is not authorization.
4. Default to metadata-only support. Staff do not browse customer sales, products, customer lists, receipts, or backup contents during ordinary operations.
5. No service-role key, database password, webhook secret, backup secret, or provider credential is ever sent to the browser or stored in the repository.
6. Every privileged action is attributable, reason-coded, timestamped, and auditable.
7. Use least privilege, invite-only staff provisioning, strong MFA, short sessions, and prompt revocation.
8. Fail closed when staff identity, role, tenant scope, subscription state, or audit recording is unavailable.
9. Never make silent changes to subscription, billing, backup, or tenant status.
10. Platform staff access must not bypass tenant RLS for ordinary support work.

## 3. Identity and authorization model

### A. Separate platform staff registry

Proposed table: `platform_staff` (design only).

Suggested fields:
- `user_id` UUID primary key referencing the authenticated identity.
- `status`: `invited`, `active`, `suspended`, `revoked`.
- `role_code`: controlled platform role.
- `created_at`, `created_by`, `activated_at`, `revoked_at`.
- Optional `display_name` for staff presentation; never use it for authorization.

Do not permit public self-registration into this table. Staff invitations and role changes are performed only through a separately authorized, audited provisioning path. An Auth account by itself grants no platform access.

### B. Proposed least-privilege roles

| Role | Allowed scope |
|---|---|
| Platform Owner | Manage platform staff, approve sensitive exceptions, view platform-wide operational metadata, and authorize break-glass workflows. |
| Operations Admin | Onboard shops, update approved shop metadata, initiate permitted lifecycle actions, and monitor platform health. Cannot manage platform staff or silently change billing terms. |
| Billing Admin | View subscription and payment reconciliation metadata; assign/change plan versions only through audited billing workflows. No access to operational tenant records. |
| Support Agent | View minimal shop/account metadata, subscription status labels, safe error codes and backup job status; record support cases. No tenant data browsing, restore, or entitlement override. |
| Read-only Auditor | Read platform audit events and approved aggregate metrics; cannot mutate tenants, plans, subscriptions, or staff. |

A single person may initially hold multiple roles only if explicitly assigned and audited. Prefer separate accounts for sensitive duties where practical. The UI role matrix is not authoritative; each server endpoint must enforce its own permission.

### C. Authentication requirements

- Require MFA for all platform staff; phishing-resistant MFA is preferred where supported.
- Invite-only activation; verify email and MFA enrollment before activating access.
- Short-lived access sessions and reauthentication for high-risk actions.
- Deny access when staff status is not `active`, MFA requirements are unmet, or the authorization lookup fails.
- Staff suspension/revocation must take effect on the next server authorization check; do not rely on stale browser state.
- Keep platform staff authentication logically separate from customer shop onboarding.

## 4. Console information architecture

### A. Overview dashboard

Show only platform-operational metadata:
- total shops and counts by lifecycle/subscription state;
- active, trialing, past-due, suspended and expired subscription counts;
- backup success/failure counts and oldest successful backup age;
- queued/running/failed backup jobs;
- aggregate storage usage and configured limits;
- recent platform incidents and audit events.

Do not display sales totals, inventory values, customer details, or staff personal data on the global dashboard unless a separately approved business purpose and access policy exists.

### B. Shop directory

Permitted default fields:
- business UUID (internal reference), shop display name, created date;
- owner contact identifier only where operationally necessary and access-controlled;
- shop lifecycle state;
- plan/version and subscription status labels;
- last successful backup timestamp and safe backup status;
- storage usage and entitlement utilization summaries;
- support case reference.

The directory is not a route into tenant tables. Selecting a shop opens a metadata-only operational profile by default.

### C. Shop operational profile

Sections:
1. **Overview:** shop identity, lifecycle status, plan version, subscription status, key dates.
2. **Members summary:** counts by role only. Do not reveal member lists or personal details to support by default.
3. **Subscription:** provider reference suffix/opaque reference, current plan version, period dates, payment state, recent billing event status and safe error codes.
4. **Backups:** job history, status, duration, size, checksum/manifest summary, safe error code, retention deadline.
5. **Usage:** entitlement limits and current usage summaries.
6. **Support history:** staff notes and customer-visible case status, with sensitive notes separated and access-limited.
7. **Audit trail:** actions affecting this shop, operator, timestamp, reason and outcome.

### D. Platform health

Show service-level metadata: API health, worker heartbeat, queue depth, backup age, error rates, storage capacity and webhook processing lag. Avoid exposing secrets, raw request headers, full provider payloads or tenant row contents.

## 5. Permitted workflows and control boundaries

### A. Shop onboarding

- Console may initiate an onboarding invitation or provisioning request.
- Server verifies the operator's platform role and creates a short-lived, single-use provisioning record.
- The customer completes owner identity verification and shop setup.
- The server creates the business and owner membership atomically using the owner-onboarding contract.
- The browser cannot choose business UUID, owner user ID, role, subscription status, plan entitlement or storage path.
- Provisioning tokens are random, hashed at rest, scoped, expiring, single-use and never written to ordinary logs.
- Duplicate/replayed requests are idempotent and cannot create duplicate shops.
- Record operator, customer invitation reference, outcome and reason in the platform audit log.

Do not create customer businesses by inserting arbitrary membership rows from the console browser.

### B. Plan and subscription administration

- Plan definitions are versioned and immutable once assigned.
- Billing Admin may select an existing published plan version through a server-side workflow.
- A plan change creates a new subscription/assignment event; it does not silently rewrite historical terms.
- Payment state normally changes only through verified provider webhooks and reconciliation.
- Manual grants, comped periods, corrections, refunds or overrides require a reason, target, effective dates, operator identity and (for high-impact exceptions) a second approver.
- Never activate a subscription based only on a browser redirect, screenshot, customer claim or unverified payment reference.
- Show a preview of the exact change and its effects before confirmation.
- Preserve billing history and append an immutable audit event.

### C. Suspension and restoration

- Distinguish account access suspension, subscription suspension and a temporary security hold.
- Require a controlled reason code plus explanatory note, affected scope, start time and review/expiry time.
- Show the customer-impact summary before confirmation.
- Prefer reversible status changes; do not delete business data or backups as a suspension action.
- Restoration requires an authorized operator, reason and audit event.
- High-impact suspension or restoration may require dual approval according to the final operational policy.

### D. Backup operations

- Support staff may inspect backup job metadata, queue state, safe error codes and worker health.
- A retry is allowed only through the reviewed atomic worker claim/retry protocol; the console must not edit job status or claim tokens directly.
- Do not let staff browse, download, or inspect backup payloads by default.
- Owner downloads use the separate owner-authorized endpoint and current membership/entitlement checks.
- Restore remains owner-authorized by default. Platform-assisted restore, if ever offered, must be a distinct, time-limited, consented workflow with explicit scope, pre-restore backup, reason, customer notification and immutable audit trail.
- No direct Storage console links or long-lived signed URLs are exposed to support staff.
- Staff cannot change a backup object's path, tenant ID, retention deadline or checksum from the console.

### E. Customer support

- Support agents can view operational metadata and add case notes.
- Customer-provided screenshots or records remain customer-supplied evidence; they do not grant access to the underlying tenant.
- Default policy: no impersonation and no hidden “login as customer” capability.
- If a future assisted-access feature is justified, it must require explicit customer consent, a narrowly scoped time window, read-only access, visible customer notification, a separate session identity, and full audit. It must not bypass tenant RLS or expose credentials.
- Support notes must avoid unnecessary sensitive personal data and have a defined retention policy.

## 6. Platform audit log

Proposed append-only table: `platform_audit_logs` (design only).

Minimum event fields:
- event UUID and database-generated timestamp;
- actor user ID and role snapshot;
- action code and target type/ID;
- reason code and concise reason text;
- before/after summary containing only necessary metadata;
- request/correlation ID;
- outcome and safe error code;
- optional approval event reference.

Controls:
- No browser INSERT, UPDATE or DELETE.
- Server-side append only; no ordinary staff ability to rewrite or delete history.
- Restrict read access to Platform Owner and Read-only Auditor, with narrower filtered views for operational roles.
- Do not store secrets, tokens, full payment payloads, customer records or backup contents.
- Consider tamper-evident chaining or external log export after the initial platform is operational; do not claim immutability beyond the actual controls implemented.
- Log denied high-risk actions as well as successful changes, without leaking sensitive request data.

## 7. Server-side API boundary

All console operations pass through dedicated server-side endpoints or narrowly scoped database RPCs.

Each endpoint must:
1. Verify the authenticated staff identity with the Auth service.
2. Load the current `platform_staff` row and require `status = 'active'`.
3. Enforce MFA/session assurance for the action's risk level.
4. Check the exact platform permission and target scope.
5. Validate all inputs against allowlists and strict bounds.
6. Derive trusted tenant, plan and billing state from authoritative records.
7. Perform the operation transactionally where possible.
8. Append the audit event in the same transaction for database changes, or use a durable outbox if an external side effect prevents atomic logging.
9. Return only the minimum safe response.
10. Apply rate limits and idempotency to provisioning, billing and lifecycle actions.

The browser may submit a business selector, plan version selector, reason and idempotency key. These are request parameters, not proof of authorization. It must never submit trusted actor identity, role, payment status, entitlement values, job claim tokens or arbitrary storage paths.

## 8. High-risk actions and dual control

Require fresh reauthentication and a reason for:
- changing platform staff roles or revoking another Platform Owner;
- manual subscription activation/extension or entitlement override;
- suspending or restoring a shop;
- initiating a platform-assisted restore;
- changing global plan definitions or operational limits.

Require a second authorized approver for especially sensitive actions where feasible, including manual billing exceptions, broad tenant suspension, and any future platform-assisted restore. The requester cannot approve their own request. Approval must expire and be bound to the exact proposed action and target.

Break-glass access is not a normal support role. If implemented:
- time-limited and target-scoped;
- requires a documented incident/reason and fresh MFA;
- read-only by default;
- separately approved for data-changing access;
- generates immediate audit/alert events;
- expires automatically and cannot be silently renewed.

## 9. Proposed implementation components

Design only; names may change after schema review:
- `platform_staff` — staff identity, role and status.
- `platform_audit_logs` — append-only privileged action history.
- `platform_provisioning_requests` — single-use, expiring shop onboarding invitations.
- `platform_approvals` — dual-control requests and approvals for sensitive operations.
- Server-side console API / Edge Functions with per-action authorization.
- A read-only operational view or API for aggregate shop, subscription and backup metadata.

Do not create a generic “admin can do everything” RPC. Prefer one endpoint per business capability with explicit authorization and input contract. Keep billing, backup worker and owner download authorization as separate bounded services.

## 10. Acceptance test plan

Run only in a disposable isolated environment with at least two shops, separate owners and multiple platform staff test roles.

### Identity and role controls
1. Customer owner, manager and cashier cannot access any platform console endpoint.
2. Authenticated user without a `platform_staff` row is denied.
3. Invited, suspended and revoked staff are denied.
4. Support Agent cannot invoke Billing Admin or Operations Admin actions.
5. Billing Admin cannot access tenant records or backup payloads.
6. Browser role tampering and forged actor IDs do not change authorization.
7. Missing MFA assurance denies high-risk operations.
8. Staff revocation takes effect on the next server-side authorization check.

### Tenant and data minimization
9. Shop A support profile reveals no Shop B data.
10. Metadata APIs return only allowlisted fields.
11. No endpoint allows arbitrary table queries or tenant record browsing.
12. No staff endpoint returns service-role credentials, provider secrets, raw webhook headers, backup content or long-lived signed URLs.
13. Platform staff cannot use their platform role to bypass tenant RLS through the customer application.

### Provisioning, billing and lifecycle
14. Provisioning tokens expire, are single-use and cannot be replayed or scoped to an existing tenant.
15. Concurrent/retried onboarding requests do not create duplicate shops.
16. A plan change references an existing immutable plan version and is audited.
17. Unverified payment evidence cannot activate a subscription.
18. Manual billing changes require permission, reason and required approval.
19. Suspension/restoration requires an authorized reason-coded action and never deletes customer data.
20. Self-approval of a dual-control action is denied.

### Backup and audit
21. Support can view safe backup metadata but cannot retrieve backup payloads.
22. Retry uses the atomic worker protocol; staff cannot mutate claim tokens/status directly.
23. Owner download/restore authorization remains separate and is rechecked at action time.
24. Every successful privileged change creates an audit event.
25. Denied high-risk actions are recorded safely.
26. Ordinary staff cannot update/delete audit events.
27. Break-glass scope and expiry are enforced; expired access stops working.

## 11. Delivery sequence and release gates

1. Approve the role matrix, staff authentication/MFA policy and support boundaries.
2. Review existing Supabase schema, Auth configuration, grants, RLS and server-side function patterns in an isolated project.
3. Design exact schemas and migration rollback plan.
4. Implement staff identity and authorization checks before any console UI.
5. Implement append-only audit logging and test failure behavior.
6. Implement read-only metadata APIs and verify data minimization.
7. Add onboarding, billing, lifecycle and backup workflows one capability at a time.
8. Run all acceptance tests, including cross-tenant negative tests and staff revocation.
9. Pilot with internal staff and consenting test shops.
10. Obtain explicit approval before any production deployment.

## 12. Current implementation status

This document is an architecture specification only. No platform staff table, audit table, provisioning table, approval table, admin API, console UI, role assignment, payment workflow or production database change has been created. The live Mini-Mart production project and `main` branch remain outside this work.
