# Mini-Mart Cloud — Database-to-API Mapping

**Status:** Design review only; not executable SQL, not tested, and not approved for production.  
**Branch:** product-kit-foundation  
**Date:** 2026-12-30  
**Scope:** DIGITAL SOLUTIONS-hosted Mini-Mart Cloud only.

## 1. Purpose and boundary

Map proposed Cloud provisioning API routes to database records, constraints, indexes and trusted transaction operations. Identify missing schema requirements before implementation.

Related specifications:
- docs/CLOUD-PROVISIONING-API-CONTRACTS.md
- docs/CUSTOMER-ONBOARDING-AND-PROVISIONING-WORKFLOW.md
- docs/PLATFORM-ADMIN-DATABASE-SCHEMA-BLUEPRINT.md
- docs/OWNER-ONBOARDING-DESIGN.md
- docs/SUBSCRIPTION-ENTITLEMENT-ARCHITECTURE.md

No production schema, application code, Auth settings, payment provider, secrets, invitation, tenant or subscription is changed or created by this design. Do not run proposed SQL in the existing live Mini-Mart project. Implementation and testing must begin in a disposable isolated environment.

## 2. Data ownership and trust model

| Data | Authoritative source | Browser may submit? | Browser direct write? |
|---|---|---:|---:|
| Customer identity | Verified Supabase Auth session | No identity override | No |
| Platform staff role/status | platform_staff | No | No |
| Invitation token/hash/status | platform_provisioning_requests + trusted service | Raw token only to validation endpoint | No |
| Intended customer email | Trusted invitation/delivery workflow | Authorized operator may nominate it | No table write |
| New business ID | Database/server generated | No | No |
| First owner membership | Verified Auth identity + provisioning transaction | No role/user override | No |
| Plan version | Published server-side catalogue | No entitlement override | No |
| Subscription status | Verified billing event or audited admin operation | No | No |
| Entitlements | Immutable plan version + trusted evaluator | No | No |
| Audit event | Trusted server/database operation | No | No |

Platform administration tables must not be exposed for ordinary customer browser CRUD. Platform staff are not shop members by virtue of platform role.

## 3. API-to-table mapping

### 3.1 Platform staff authorization — all platform routes

**Table:** platform_staff (proposed).

Required lookup:
- user_id equals identity derived from verified Auth JWT.
- status must be active.
- role_code must map to the exact endpoint permission in a version-controlled permission catalogue.

Constraints and indexes:
- Primary key on user_id.
- Check constraints for allowed role codes and status values.
- Optional index on (status, role_code) for staff administration; authorization lookup by primary key is sufficient.
- MFA/session assurance belongs at Auth/API layer, not in a user-editable database flag.

Trusted operation:
- A server-side authorization helper checks the current staff record and fixed permission identifier.
- Recheck staff status on every request; do not trust a long-lived frontend role cache.

### 3.2 Create invitation

**Route:** POST /api/v1/platform/provisioning-invitations  
**Tables:** platform_provisioning_requests, platform_audit_logs; recommended delivery outbox.

Minimum persisted fields:
- id, created_at, created_by, status.
- token_hash (unique; never returned to browser).
- intended_email_hash for privacy-preserving binding.
- Protected delivery destination or outbox reference. A hash alone cannot deliver email; decide whether encrypted email is held in a restricted outbox and deleted after delivery/retention.
- expires_at, reason_code, allowlisted metadata.
- idempotency key plus request digest and actor/operation scope.
- Optional selected immutable plan-version reference, validated server-side. Never store arbitrary entitlement JSON in invitation metadata.

Constraints/indexes:
- Unique token_hash.
- Unique idempotency scope such as (created_by, operation_code, idempotency_key); global uniqueness without scope can cause collisions.
- Index (status, expires_at) for expiry/queue operations.
- Index (created_by, created_at DESC).
- Check expiry is after creation.
- Check lifecycle timestamp consistency; pending rows have no claim/completion timestamps, completed rows have completion time and business reference, revoked rows have revocation actor/time.
- Constraints must support the chosen claimed-to-completed workflow and delivery failure recovery.

Transaction:
1. Verify active platform staff and shop.invite.create permission.
2. Generate random token; store only one-way hash.
3. Insert invitation, safe audit event and delivery-outbox record in one transaction.
4. Commit.
5. Delivery worker sends email outside the transaction and records delivery result. Retry must not create another invitation or expose token.

### 3.3 Resend invitation

**Route:** POST /api/v1/platform/provisioning-invitations/{id}/resend  
**Tables:** platform_provisioning_requests, platform_audit_logs, delivery outbox.

Atomic operation:
- Lock invitation; verify it remains eligible for resend.
- Rotate token hash and increment a token generation/version (recommended).
- Invalidate old token immediately.
- Set new expiry under approved policy.
- Insert resend audit event and outbox item.
- Commit before email delivery.

Schema gap: blueprint has one token_hash but no generation or delivery state. Add a token-version field or generation counter if resend is supported. Resend must not change intended email; address correction should revoke and create a new invitation.

### 3.4 Revoke invitation

**Route:** POST /api/v1/platform/provisioning-invitations/{id}/revoke  
**Tables:** platform_provisioning_requests, platform_audit_logs.

Lock invitation, verify staff permission, require controlled reason, transition eligible invitation to revoked, set revoked_by/revoked_at and append audit event in the same transaction. Repeated revoke returns an idempotent safe result. Completed invitations cannot be revoked as a substitute for shop suspension/deletion.

### 3.5 Read invitation status

**Route:** GET /api/v1/platform/provisioning-invitations/{id}  
**Table:** platform_provisioning_requests.

Return allowlisted metadata only: invitation ID, status, masked email, created/expiry/claim/completion timestamps, delivery state, safe error code and permitted shop display reference after completion. Never return token hash, raw token, challenge hash, unrestricted metadata, Auth profile or tenant operational records.

Authorization should use an explicit permission such as shop.invite.read; do not assume create permission automatically grants all read scopes.

### 3.6 Validate invitation token

**Route:** POST /api/v1/customer/provisioning/validate  
**Table:** platform_provisioning_requests.

Hash submitted high-entropy token, lookup by unique token_hash, and check status, expiry using database time, purpose and rate-limit policy. Validation alone must not consume invitation. Return only a short-lived opaque claim challenge.

**Schema gap:** current blueprint has token_hash but no claim-challenge representation. Choose one:
1. Add claim_challenge_hash, claim_challenge_expires_at and claim_challenge_issued_at to invitation row, allowing only one current challenge; or
2. Add a short-lived provisioning_claim_challenges table with invitation FK, challenge_hash, expiry, consumed_at and created_at.

The separate table supports multiple concurrent devices/challenges and cleaner replay history. The single-row option is simpler if one active challenge is enough. Store only challenge hashes. Do not add either design until concurrency behavior is decided.

### 3.7 Claim and provision shop

**Route:** POST /api/v1/customer/provisioning/claim  
**Tables:** platform_provisioning_requests, existing businesses, business_members, business_settings (if required), proposed business_subscriptions (if approved), platform_audit_logs and idempotency record.

Required single transaction:
1. Verify JWT with Auth service and derive user ID from verified identity.
2. Require verified email; compare normalized verified email with invitation binding.
3. Lock invitation; recheck challenge, expiry, status and revocation using database time.
4. Enforce customer eligibility and existing-membership policy.
5. Resolve plan version from trusted invitation or approved post-provisioning policy.
6. Generate business UUID server-side.
7. Insert business with allowlisted shop profile fields.
8. Insert exactly one business_members row for verified user with role owner.
9. Insert mandatory settings/defaults only after checking actual schema and triggers to avoid duplicate defaults.
10. Insert pending/trial subscription only if policy and subscription schema are approved.
11. Mark invitation completed; set claimed_by, claimed_at, completed_business_id and completed_at.
12. Insert safe audit events and durable idempotency result.
13. Commit and return minimal safe result.

Every database write above must share one transaction. If API runtime cannot provide that boundary, use one narrow transactional database function invoked by the trusted server. Never split shop and owner creation into browser table writes.

Before implementation inspect exact columns, NOT NULL constraints, defaults, FKs, triggers, RLS, grants and bootstrap restrictions for businesses, business_members, business_settings and profiles. Do not blindly reuse the customer-hosted Kit bootstrap RPC: Cloud invitation authorization is different.

### 3.8 Read own provisioning status

**Route:** GET /api/v1/customer/provisioning/me  
**Tables:** platform_provisioning_requests; optionally businesses for display name.

Query by claimed_by derived from verified Auth identity, not email or client-supplied user ID. Return only the customer's own safe records. Recommended index: (claimed_by, created_at DESC).

### 3.9 Create billing checkout session

**Route:** POST /api/v1/customer/billing/checkout-sessions  
**Tables:** business_members, business_subscriptions, subscription_plans, plan_entitlements; recommended checkout-attempt table or durable outbox.

Checks:
- Derive actor from verified Auth.
- Verify current membership in requested business and role owner.
- Read pending subscription and exact immutable plan version.
- Calculate amount/currency from server-side published price mapping.
- Create provider checkout reference bound to trusted subscription/business.
- Persist attempt idempotently and reconcile provider call failures.
- Browser receives hosted checkout URL, not payment authority.

Schema gap: subscription design stores provider references on business_subscriptions but does not define checkout-attempt history. A separate billing_checkout_attempts table is recommended if provider session IDs, expiry, amount/currency snapshot, idempotency, retry and reconciliation history must be retained without overwriting subscription state.

### 3.10 Billing webhook

**Route:** POST /api/v1/webhooks/billing/{provider}  
**Tables:** billing_events, business_subscriptions, platform_audit_logs or dedicated billing audit trail.

Constraints:
- Unique (provider, provider_event_id).
- Provider code constrained to configured values.
- Controlled event and processing status values.
- Payload digest and minimal redacted metadata only.
- Index (processing_status, received_at) for retries and (subscription_id, received_at DESC) for history.

Transaction:
1. Verify signature against raw request bytes before trusting event fields.
2. Validate merchant, amount, currency, checkout reference and event identity.
3. Resolve business/subscription through server-owned checkout mapping.
4. Insert unique billing event; duplicate returns safe acknowledgement without reapplying state.
5. Apply allowed subscription transition and audit it in the same transaction.
6. Commit durable processing state; reconcile transient provider states asynchronously.

Never activate from browser redirect or unverified payload. Do not store signing secrets in database rows.

### 3.11 Read entitlements (optional)

**Route:** GET /api/v1/customer/shops/{business_id}/entitlements  
**Tables:** business_members, business_subscriptions, subscription_plans, plan_entitlements.

Verify current membership in requested business, apply visibility policy, evaluate status and period using database time, resolve exact immutable plan version and fail closed if data is missing or ambiguous. Return safe feature summary only. Entitlement enforcement must also occur at each protected operation; this display route alone is not authorization.

## 4. Schema gaps and recommended additions

These are design recommendations, not approved migrations.

| Area | Existing proposal | Gap / recommendation | Priority |
|---|---|---|---|
| Invitation delivery | token hash + email hash | Protected delivery destination/outbox; hash alone cannot send email | Required before email invites |
| Token rotation | One token hash | Token generation/version and atomic rotation policy | Required for resend |
| Claim exchange | No challenge fields/table | Hashed short-lived challenge or dedicated challenge table | Required if validate/claim remain separate |
| Email binding | Email hash | Define normalization and verified Auth email comparison | Required |
| Invitation plan | Metadata only | Exact immutable plan-version reference if plan chosen at invite | Conditional |
| Idempotency | One key | Scope by actor + operation; store request digest and safe result | Required |
| Delivery reliability | Not defined | Transactional outbox and retry state | Required |
| Checkout attempts | Provider refs on subscription | Separate checkout-attempt/mapping record | Recommended before billing |
| Subscription history | Effective current subscription | Unique current/effective subscription rule and explicit transitions | Required before billing |
| Customer status lookup | claimed_by available | Index (claimed_by, created_at DESC) | Recommended |
| Audit | Audit table | Allowlisted metadata and append-only policy | Required |

### Optional proposed entities

**platform_outbox / platform_notification_jobs**
- ID, event type, aggregate type/ID, protected destination reference, minimal payload reference, status, attempts, next_attempt_at, sent_at, safe error code and created_at.
- Unique event/idempotency key.
- Server/worker-only access.
- Invitation token material must be short-lived and deleted after delivery/expiry. Do not store raw token in ordinary outbox JSON or logs. Choose secure delivery design first.

**provisioning_claim_challenges**
- ID, invitation_id, challenge_hash unique, expires_at, consumed_at, created_at.
- Index by invitation and expiry/status.
- Challenge consumption in same transaction as invitation claim.

**billing_checkout_attempts**
- ID, subscription_id, business_id, provider, provider_checkout_ref unique per provider, amount_minor, currency_code, status, idempotency scope/key, created_at, expires_at, completed_at, safe_error_code.
- Amount/currency are server snapshots from published price; never browser-supplied.
- Server-only writes; owner may see filtered safe status.

Do not add entities until delivery provider, billing provider, claim concurrency and operations needs are chosen.

## 5. Constraint and index catalogue

Platform:
- platform_staff.user_id primary key.
- platform_provisioning_requests.token_hash unique.
- Invitation idempotency unique over actor + operation + key.
- Invitation queue index (status, expires_at).
- Invitation admin history index (created_by, created_at DESC).
- Invitation customer history index (claimed_by, created_at DESC).
- platform_audit_logs indexes for occurred_at, actor/time, business/time and action/time.
- platform_approvals idempotency and status/expiry/requester/approver indexes.

Tenant and billing:
- business_members unique membership per (business_id, user_id), if compatible with actual schema.
- business_subscriptions at most one effective current subscription per business, via reviewed partial unique index or explicit current pointer.
- billing_events unique (provider, provider_event_id).
- billing_events indexes for processing_status/received_at and subscription_id/received_at.
- plan_entitlements unique or primary key (plan_id, entitlement_key).
- Tenant consistency across business/subscription/checkout references may need composite constraints or trusted functions.

Avoid duplicating existing PK/unique indexes. Confirm query plans in disposable staging.

## 6. Trusted database operations

Proposed operation names are illustrative:
- platform_create_invitation: verify trusted staff permission, create invitation + audit + outbox atomically.
- platform_rotate_invitation_token: lock invitation, rotate hash/generation, invalidate old token, audit + outbox.
- platform_revoke_invitation: atomic state transition + audit.
- platform_validate_invitation_token: token hash lookup and challenge issue; no invitation consumption.
- customer_claim_and_provision: consume challenge/invitation and create business + owner membership + required defaults + optional subscription placeholder + audit in one transaction.
- billing_record_verified_event: deduplicate verified event and apply approved subscription transition atomically.
- entitlement_check: authoritative current entitlement check for authenticated member and business.

Names do not prescribe SECURITY DEFINER. Prefer SECURITY INVOKER unless elevated privileges are demonstrably required. If SECURITY DEFINER is necessary, use fixed safe search_path, fully qualified objects, minimal body, strict authorization and explicit EXECUTE grants restricted to trusted server role. Verify function owner, grants and default ACLs in disposable Supabase project.

Provider signature verification should occur in the API runtime against raw request bytes, then call a narrow trusted DB operation. Do not assume a database function can safely verify a provider's raw-body signature.

## 7. RLS and grants mapping

- Platform tables: RLS enabled; no direct anon/authenticated browser CRUD; trusted server-side access only.
- Customer tenant tables: retain membership-based RLS; do not weaken policies to simplify provisioning.
- Provisioning service creates business and owner membership through one transactional boundary.
- Do not grant browser TRUNCATE, REFERENCES or TRIGGER.
- Do not use blanket GRANT ALL.
- Inspect effective table/function/sequence privileges and default ACLs for every object-creating role.
- Service role bypasses RLS; endpoint authorization and tenant derivation must therefore be proven.
- Do not elevate production roles or change production grants to work around privilege restrictions.

## 8. Decisions required before schema freeze

1. Invitation delivery provider and protected storage/deletion approach for destination and token delivery.
2. One active claim challenge per invitation or multiple concurrent challenges.
3. Generic idempotency table versus scoped per-operation keys/results.
4. Plan selected by operator at invite time or by customer after provisioning through server-side catalogue.
5. Whether an existing Auth account with another shop membership may accept another Cloud invitation.
6. Initial subscription state: pending checkout or trial.
7. Billing provider and its signature, event ordering, refunds, renewal and reconciliation contract.
8. Dedicated checkout-attempt table versus provider refs on subscription plus durable outbox.
9. Audit retention, export and tamper-evidence requirements.
10. Explicit staff read/resend/revoke permission mapping.
11. API runtime and trusted database role.
12. Actual schema reconciliation: inspect real definitions and produce clean customer-safe migrations; exclude production IDs, records and secrets.

## 9. Disposable-environment test gates

1. Platform authorization checks current staff status and exact permission on every route.
2. Customer/browser roles cannot read or write platform administration tables.
3. Invitation create transaction includes audit and outbox; delivery retry does not duplicate invite.
4. Token rotation invalidates old token; only new token validates.
5. Expired/revoked/unknown tokens cannot issue valid challenges.
6. Claim challenge is hashed, short-lived, single-use and cannot be replayed.
7. Unverified or mismatched email cannot claim.
8. Concurrent claims produce exactly one business and one owner membership.
9. Failure after business insert rolls back business, membership, settings, subscription and invitation state.
10. Same idempotency key does not duplicate provisioning; changed request digest conflicts.
11. Existing-member eligibility follows approved policy.
12. Tenant A cannot access Tenant B records even if B's business UUID is submitted.
13. Browser cannot assign plan, role, status, entitlement, amount or owner ID.
14. Checkout binds to correct pending subscription and server-derived amount/currency.
15. Invalid, duplicate or out-of-order webhook events cannot activate or mutate wrong subscription.
16. Missing/ambiguous subscription or plan fails closed.
17. Audit records are append-only for ordinary roles and contain no raw tokens/secrets.
18. Effective grants, RLS, SECURITY DEFINER owner/search_path and default ACLs are verified for all new objects.

## 10. Release status

This is a mapping and gap analysis, not a migration. API routes remain proposals. No table, column, index, function, trigger, policy, secret, invitation, checkout session or subscription has been created. No payment provider has been selected. Existing production Supabase project, scheduled backups, live application and main branch remain unchanged.
