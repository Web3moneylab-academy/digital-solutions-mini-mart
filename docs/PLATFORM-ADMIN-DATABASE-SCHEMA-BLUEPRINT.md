# Mini-Mart Cloud — Platform Administration Database Schema Blueprint

**Status:** Design blueprint only. Not executable SQL, not tested, and not approved for production.  
**Branch:** `product-kit-foundation`  
**Date:** 2026-12-30  
**Related design:** `docs/SUPER-ADMIN-CONSOLE-ARCHITECTURE.md`

## 1. Scope and hard boundaries

This blueprint translates the Super Admin Console architecture into a proposed relational model for four concerns:
1. platform staff identity and access;
2. append-only platform audit events;
3. single-use shop provisioning invitations;
4. dual-control approvals for sensitive actions.

It applies only to DIGITAL SOLUTIONS-hosted Mini-Mart Cloud. The one-time customer-hosted Reusable Kit must not require these tables or APIs.

No schema, policy, grant, function, Edge Function, Storage, Auth setting, production record, or live application change is authorized by this document. Do not apply it to the existing production Mini-Mart project.

The platform staff registry is separate from `business_members`. Never add a global administrator role to the shop membership table. Shop roles remain owner, manager and cashier.

## 2. Proposed relationship model

```text
auth.users
   |
   +---- platform_staff
   |          |
   |          +---- platform_audit_logs (actor)
   |          +---- platform_provisioning_requests (created_by / claimed_by)
   |          +---- platform_approvals (requested_by / approved_by)
   |
businesses (created only by trusted onboarding flow)
   |
   +---- business_members (shop owner / manager / cashier)
   +---- business_subscriptions (separate subscription design)
   +---- business_backup_jobs (separate backup design)
```

Platform staff records authorize platform operations only. They do not imply membership in any shop. Customer membership never grants platform access.

## 3. Table A — platform_staff

### Purpose
An explicit allowlist of human identities authorized to use the platform console.

### Proposed columns
| Column | Type / rule | Purpose |
|---|---|---|
| user_id | UUID, primary key, FK to auth.users(id) | Authenticated staff identity |
| status | checked text: invited, active, suspended, revoked | Immediate access state |
| role_code | checked text from approved role catalogue | Least-privilege platform role |
| display_name | nullable text, bounded length | UI label only |
| created_at | timestamptz, database default | Creation time |
| created_by | nullable UUID, FK to auth.users(id) | Inviting operator |
| activated_at | nullable timestamptz | Activation time |
| suspended_at | nullable timestamptz | Suspension time |
| revoked_at | nullable timestamptz | Revocation time |
| updated_at | timestamptz | Controlled update time |

### Constraints and rules
- No public self-registration or browser INSERT.
- An Auth account without an active row is not platform staff.
- `role_code` must be one of: `platform_owner`, `operations_admin`, `billing_admin`, `support_agent`, `read_only_auditor`.
- Display names and email addresses are presentation/contact data, never permission sources.
- A staff member's role or status changes only through a server-side operation authorized for that exact action.
- Do not allow an operator to revoke or demote the last active Platform Owner without a separately reviewed recovery process.
- Enforce MFA/session assurance at the Auth/API layer; a database role string alone cannot prove MFA.

### Access policy
- RLS enabled.
- No anon or customer-facing authenticated table access.
- No direct browser write privileges.
- Console reads should use a narrowly scoped server-side API that returns only the current operator's own safe profile and permitted staff directory fields.
- Platform Owner staff-management operations must recheck the actor's current status and permission on every request.

## 4. Table B — platform_audit_logs

### Purpose
Durable history of privileged platform activity, including denied high-risk actions.

### Proposed columns
| Column | Type / rule | Purpose |
|---|---|---|
| id | UUID primary key | Event identity |
| occurred_at | timestamptz, database-generated | Event time |
| actor_user_id | nullable UUID, FK to auth.users(id) | Human operator; null only for documented system actors |
| actor_role_code | nullable checked text | Role snapshot at event time |
| actor_type | checked text: staff, system, customer | Origin category |
| action_code | controlled text | Specific action, e.g. shop.invite.create |
| target_type | controlled text | shop, staff, subscription, backup_job, approval, provisioning |
| target_id | nullable text/UUID | Target reference |
| business_id | nullable UUID, FK to businesses(id) | Tenant scope when relevant |
| reason_code | nullable controlled text | Required for sensitive actions |
| reason_text | nullable bounded text | Concise operator explanation |
| outcome | checked text: succeeded, denied, failed, pending | Result |
| safe_error_code | nullable controlled text | Non-sensitive failure classification |
| request_id | nullable UUID/text | Correlation ID |
| before_summary | nullable JSONB | Minimal redacted metadata |
| after_summary | nullable JSONB | Minimal redacted metadata |
| approval_id | nullable UUID | Link to required approval |
| created_at | timestamptz, database-generated | Immutable insertion time |

### Constraints and rules
- No UPDATE or DELETE path for ordinary staff or browser roles.
- No secrets, passwords, tokens, raw authorization headers, full payment payloads, customer records, or backup contents.
- JSON summaries must be allowlisted and size-limited; never serialize entire database rows.
- Record successful and denied high-risk operations.
- Audit insert should be part of the same database transaction as a database mutation. For external side effects, use a durable outbox/event pattern and record request plus completion separately.
- Use database time, not a browser-supplied timestamp.
- Retention, export and tamper-evidence strategy must be decided before launch. Do not claim cryptographic immutability unless implemented and independently verified.

### Indexes
- `(occurred_at DESC)`
- `(actor_user_id, occurred_at DESC)`
- `(business_id, occurred_at DESC)`
- `(action_code, occurred_at DESC)`
- `(target_type, target_id, occurred_at DESC)`

### Access policy
- RLS enabled.
- No browser INSERT/UPDATE/DELETE.
- Read-only Auditor and Platform Owner may query approved audit views through server-side APIs.
- Other roles receive only the filtered activity needed for their permitted operational tasks.
- Denied events must not leak sensitive attempted input.

## 5. Table C — platform_provisioning_requests

### Purpose
Track shop invitations and first-owner onboarding without allowing an operator or browser to claim an existing tenant.

### Proposed columns
| Column | Type / rule | Purpose |
|---|---|---|
| id | UUID primary key | Invitation identity |
| created_at | timestamptz, database-generated | Request creation |
| created_by | UUID, FK to auth.users(id) | Authorized operator |
| status | checked text: pending, claimed, expired, revoked, completed, failed | Lifecycle |
| token_hash | bytea/text, unique, not null | Hash of random high-entropy invitation token |
| intended_email_hash | nullable bytea/text | Privacy-preserving binding, if email-bound invite is required |
| expires_at | timestamptz, not null | Server-generated expiry |
| claimed_by | nullable UUID, FK to auth.users(id) | Verified customer identity |
| claimed_at | nullable timestamptz | Claim time |
| completed_business_id | nullable UUID, FK to businesses(id) | Resulting tenant |
| completed_at | nullable timestamptz | Completion time |
| idempotency_key | text/UUID, bounded | Retry protection |
| revoked_by | nullable UUID, FK to auth.users(id) | Revoking operator |
| revoked_at | nullable timestamptz | Revocation time |
| reason_code | controlled text | Invitation purpose |
| metadata | nullable JSONB, strict allowlist | Non-sensitive invite context only |

### Constraints and rules
- Generate tokens using a cryptographically secure random source on the server. Store only a cryptographic hash; show/send the raw token once.
- Tokens must be single-use, short-lived, purpose-bound and rate-limited.
- Do not put tokens in analytics, ordinary logs, audit summaries, browser local storage or referrer-bearing URLs. Prefer a secure claim exchange that removes the token from the visible URL immediately.
- A provisioning request is not a business and does not grant access to an existing business.
- On claim, verify the customer's Auth identity and any required email binding.
- Create the business and first owner membership atomically using the reviewed first-owner onboarding contract. The customer identity must come from verified Auth, not request JSON.
- The client cannot choose business UUID, owner ID, role, subscription plan, subscription status or entitlement.
- A completed invitation is permanently non-reusable.
- Repeated requests with the same idempotency key return the original safe result; they must not create another shop.
- Enforce one successful completion per invitation and protect concurrent claims with a transaction/row lock or equivalent atomic state transition.
- If provisioning fails, record a safe failure state without leaving a half-created business or owner membership.

### Indexes
- unique `token_hash`
- unique `idempotency_key` (scope it appropriately to creator/platform)
- `(status, expires_at)`
- `(created_by, created_at DESC)`
- `(completed_business_id)`

### Access policy
- RLS enabled.
- No customer or browser direct table writes.
- Staff may create/revoke only through server-side endpoints with Operations Admin permission.
- The customer claim endpoint may exchange a valid token for a narrowly scoped onboarding operation; it must not expose invitation directory data.
- Never return token hashes or raw tokens in reads.

## 6. Table D — platform_approvals

### Purpose
Require a separate authorized operator to approve selected high-impact changes.

### Proposed columns
| Column | Type / rule | Purpose |
|---|---|---|
| id | UUID primary key | Approval request |
| action_code | controlled text | Exact proposed operation |
| target_type | controlled text | Target category |
| target_id | nullable text/UUID | Exact target |
| business_id | nullable UUID, FK to businesses(id) | Tenant scope |
| requested_by | UUID, FK to auth.users(id) | Requesting operator |
| requested_at | timestamptz, database-generated | Request time |
| expires_at | timestamptz, server-generated | Approval expiry |
| status | checked text: pending, approved, rejected, expired, executed, cancelled | State |
| reason_code | controlled text | Required reason |
| reason_text | bounded text | Explanation |
| proposed_change | JSONB, strict allowlist | Exact proposed values |
| approved_by | nullable UUID, FK to auth.users(id) | Second operator |
| approved_at | nullable timestamptz | Approval time |
| rejection_reason | nullable bounded text | Rejection explanation |
| executed_at | nullable timestamptz | Completion time |
| execution_result_code | nullable text | Safe result |
| idempotency_key | unique bounded text | Prevent duplicate execution |

### Constraints and rules
- Requester and approver must be different identities.
- Approval is bound to the exact action, target, reason and proposed values; any change requires a new approval.
- Approval expires after a short server-defined period.
- Approval does not itself execute the operation. A separate execution endpoint rechecks current permissions, target state, approval status, expiry and exact proposal.
- Use an atomic state transition to prevent duplicate execution or approval races.
- Record request, approval/rejection and execution as separate audit events.
- Do not use approvals for routine low-risk reads.
- Define a recovery procedure for loss of Platform Owner access; do not create an undocumented bypass.

### Access policy
- RLS enabled.
- No browser writes.
- Requesters can see their own pending requests through a filtered API.
- Authorized approvers can view requests within their approval scope.
- Only server-side endpoints may approve, reject, cancel or execute.
- Do not permit self-approval, even if the requester holds both relevant roles.

## 7. Permission catalogue and enforcement

For the first release, keep a small, version-controlled permission catalogue in server-side code rather than creating a UI-editable role-permission table.

Suggested permission identifiers:
- `platform.dashboard.read`
- `platform.shop_directory.read`
- `platform.shop_profile.read_metadata`
- `platform.shop.invite.create`
- `platform.shop.invite.revoke`
- `platform.shop.lifecycle.change`
- `platform.subscription.read`
- `platform.subscription.plan_change.request`
- `platform.subscription.manual_adjust.request`
- `platform.backup.metadata.read`
- `platform.backup.retry.request`
- `platform.support.case.write`
- `platform.staff.read`
- `platform.staff.invite`
- `platform.staff.role_change`
- `platform.audit.read`
- `platform.approval.review`

Each endpoint maps to one or more permissions and checks the current staff record. The browser never submits a permission name to authorize itself. Role-to-permission mappings are explicit, tested and changed only through reviewed code releases.

## 8. RLS, grants and function boundaries

### Required baseline
- Enable RLS on every platform table exposed through the Data API.
- Revoke all table privileges from `PUBLIC` and `anon`.
- Do not grant browser roles `TRUNCATE`, `REFERENCES` or `TRIGGER`.
- Prefer no direct table privileges for `authenticated` on platform administration tables; use narrow server-side endpoints.
- Do not use blanket `GRANT ALL`.
- Revoke function EXECUTE from `PUBLIC` and `anon` by default. Grant only to the intended server-side role or authenticated staff endpoint where explicitly justified.
- Use SECURITY INVOKER unless a reviewed operation demonstrably needs SECURITY DEFINER.
- For SECURITY DEFINER functions: fixed safe `search_path`, fully qualified objects, minimal body, strict caller authorization and explicit EXECUTE grants.
- Never treat a service-role key as a browser credential.
- Inspect effective privileges, inherited role memberships, schema USAGE, sequence privileges and default ACLs for every object-creating role.
- Supabase Data API exposure must be explicitly reviewed; RLS and SQL grants are separate controls.

### Important environment-specific warning
The existing production review found broad effective table privileges and creator-specific default ACL behavior, including TRUNCATE exposure that RLS does not stop. Those findings must not be copied into the new platform schema. The current migration role also cannot alter another privileged role's default ACLs without the required authority. Do not elevate role membership to bypass that boundary. Verify the exact role/ownership model in the disposable target environment first.

### Service-side authorization sequence
For every console mutation:
1. Verify the Auth JWT with the Auth service.
2. Derive actor user ID from the verified identity.
3. Load current `platform_staff` row from trusted storage.
4. Require `status = 'active'` and an allowed role/permission.
5. Enforce MFA/session assurance and reauthentication where required.
6. Validate target, reason, proposed values, idempotency and approval requirements.
7. Execute one narrowly scoped transaction.
8. Append the audit event transactionally or through a durable outbox.
9. Return minimal safe output.

A platform staff role must not become a general bypass of tenant RLS. If a platform operation requires privileged access to a tenant-scoped record, design a dedicated narrowly scoped endpoint with explicit purpose and audit; never expose arbitrary SQL/table access.

## 9. Data lifecycle and privacy decisions still required

Before implementation, decide:
- staff invitation and account recovery process;
- MFA enforcement mechanism and assurance claims available from the chosen Auth provider;
- audit retention, export and tamper-evidence requirements;
- provisioning token lifetime, email binding and customer consent language;
- approval expiry and which actions require dual control;
- staff notes retention and access rules;
- customer notification requirements for suspension, plan changes and assisted recovery;
- legal/data-protection review for operational metadata and contact information.

## 10. Required acceptance tests

Run only in a disposable isolated Cloud environment with at least two shops, separate owners, and staff identities for each role.

### Staff identity and privilege
1. Anonymous user cannot read or write any platform table.
2. Customer owner, manager and cashier cannot access console APIs.
3. Auth user with no platform_staff row is denied.
4. invited, suspended and revoked staff are denied.
5. Support Agent cannot call billing, staff-management or lifecycle mutation endpoints.
6. Billing Admin cannot retrieve tenant records or backup contents.
7. Browser-supplied actor IDs, role codes and permission names do not affect authorization.
8. MFA failure or missing assurance denies high-risk operations.
9. Revocation takes effect on the next server authorization check.

### Audit integrity
10. Ordinary roles cannot update or delete audit events.
11. Successful privileged mutations create audit records.
12. Denied high-risk attempts create safe audit events.
13. Audit failure causes a database mutation to roll back, or a durable outbox guarantees eventual recording for external effects.
14. Audit payloads contain no secrets, tokens or tenant row contents.

### Provisioning
15. Expired, revoked, malformed and already-claimed tokens are rejected.
16. Token hash is stored; raw token is not retrievable after creation.
17. Concurrent claims cannot create duplicate shops or owner memberships.
18. Customer cannot set business UUID, owner identity, role, plan or entitlement.
19. Invitation cannot be replayed to claim a second tenant.
20. Failure during onboarding rolls back business and membership creation together.

### Dual control
21. Requester cannot approve their own request.
22. Approval for one target/action/value cannot authorize a modified request.
23. Expired or cancelled approvals cannot execute.
24. Concurrent execution attempts result in at most one successful mutation.
25. The approval, execution and final outcome are audited.

### Database security
26. Verify effective anon/authenticated privileges for every platform table, sequence and function.
27. Verify browser roles have no TRUNCATE, REFERENCES or TRIGGER on platform tables.
28. Verify default ACLs for each role that creates platform objects.
29. Verify RLS and Data API exposure independently.
30. Cross-tenant negative tests prove platform staff APIs return only allowlisted metadata and do not expose tenant records.

## 11. Implementation order

1. Confirm Cloud database environment and object-creation roles; do not use the current live Mini-Mart project.
2. Finalize the role/permission matrix and MFA implementation.
3. Implement `platform_staff` and server-side authorization checks first.
4. Implement `platform_audit_logs` and prove append-only behavior.
5. Implement provisioning request lifecycle and atomic first-owner onboarding.
6. Implement approval workflow only after the action catalogue is stable.
7. Add read-only metadata APIs and test data minimization.
8. Add one privileged workflow at a time with negative tests.
9. Run all 30 acceptance tests and independent security review.
10. Obtain explicit approval before any production deployment.

## 12. Current state

All four tables and their policies are proposals only. No SQL migration has been executed, no platform staff has been created, no approval or invitation has been issued, and no production database or live app has been changed.
