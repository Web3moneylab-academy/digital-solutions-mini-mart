# Mini-Mart Cloud — Database Relationships and Migration Sequence

**Status:** Architecture blueprint only; no executable migration and no production approval.  
**Branch:** product-kit-foundation  
**Date:** 2026-12-30  
**Scope:** DIGITAL SOLUTIONS-hosted Mini-Mart Cloud.

## 1. Purpose and non-negotiable boundary

This document consolidates the proposed Cloud platform data model into a relationship view and a dependency-aware migration sequence. It follows the API mapping, platform schema, onboarding, subscription, backup and security reviews.

The diagram is conceptual. It does not assert that every proposed table or column already exists. Existing shop tables are known from read-only inspection; most platform, billing and multi-tenant backup objects remain proposals.

**No production SQL, migration, policy, grant, function, trigger, Edge Function, Auth setting, payment integration or data change is made or authorized here.** Do not use the existing live Mini-Mart Supabase project as a test environment. The customer-hosted Reusable Kit must remain independent of Cloud platform, subscription and backup services.

## 2. Conceptual entity relationship diagram

~~~mermaid
erDiagram
    AUTH_USERS ||--o| PROFILES : "profile"
    AUTH_USERS ||--o{ BUSINESS_MEMBERS : "shop membership"
    BUSINESSES ||--o{ BUSINESS_MEMBERS : "has members"
    BUSINESSES ||--o| BUSINESS_SETTINGS : "has settings"
    BUSINESSES ||--o{ PRODUCTS : "owns"
    BUSINESSES ||--o{ SALES : "owns"
    SALES ||--|{ SALE_ITEMS : "contains"
    BUSINESSES ||--o{ SALE_ITEMS : "tenant scope"
    BUSINESSES ||--o{ EXPENSES : "owns"
    BUSINESSES ||--o{ STOCK_MOVEMENTS : "owns"
    BUSINESSES ||--o{ AUDIT_LOGS : "owns"

    AUTH_USERS ||--o| PLATFORM_STAFF : "may be platform staff"
    AUTH_USERS ||--o{ PLATFORM_AUDIT_LOGS : "acts"
    AUTH_USERS ||--o{ PLATFORM_PROVISIONING_REQUESTS : "creates or claims"
    PLATFORM_PROVISIONING_REQUESTS }o--o| BUSINESSES : "completes into"
    AUTH_USERS ||--o{ PLATFORM_APPROVALS : "requests or approves"

    BUSINESSES ||--o{ BUSINESS_SUBSCRIPTIONS : "subscription history"
    SUBSCRIPTION_PLANS ||--o{ PLAN_ENTITLEMENTS : "defines"
    SUBSCRIPTION_PLANS ||--o{ BUSINESS_SUBSCRIPTIONS : "assigned version"
    BUSINESS_SUBSCRIPTIONS ||--o{ BILLING_EVENTS : "billing history"
    BUSINESS_SUBSCRIPTIONS ||--o{ BILLING_CHECKOUT_ATTEMPTS : "checkout attempts"
    BUSINESSES ||--o{ BUSINESS_BACKUP_JOBS : "backup history"
    AUTH_USERS ||--o{ BUSINESS_BACKUP_JOBS : "manual requester"
    PLATFORM_OUTBOX ||--o{ PLATFORM_AUDIT_LOGS : "separate event trail"
~~~

**Interpretation notes**
- AUTH_USERS represents Supabase Auth identity, not a table DIGITAL SOLUTIONS should recreate.
- Profiles and business membership belong to the shop application. Platform staff is a separate authorization domain.
- The diagram includes optional proposed entities (PLATFORM_OUTBOX, BILLING_CHECKOUT_ATTEMPTS) to make delivery and payment reconciliation explicit. Their final schemas are undecided.
- PLATFORM_PROVISIONING_REQUESTS is the invitation/onboarding record. It is not itself a shop and does not grant access to an existing shop.
- A completed invitation references the newly created business; a single invitation must not provision multiple businesses.
- A business can have subscription history, but at most one effective current subscription under the eventual approved state model.
- Backup jobs are tenant-scoped. Storage objects are private and are not represented as relational entities here.
- Sale-item and product references require tenant-consistency enforcement; a normal foreign key to product ID alone may not prove same-business ownership.

## 3. Domain boundaries

| Domain | Core objects | Security authority |
|---|---|---|
| Identity | auth.users, profiles | Supabase Auth; profile is not authorization |
| Shop tenancy | businesses, business_members, business_settings | Verified identity + current membership + RLS |
| Shop operations | products, sales, sale_items, expenses, stock_movements, audit_logs | Tenant RLS and narrowly scoped RPCs |
| Platform administration | platform_staff, platform_audit_logs, platform_approvals | Server-side staff permission checks |
| Customer onboarding | platform_provisioning_requests, claim challenge, delivery outbox | Verified invitation + verified Auth identity + atomic provisioning |
| Billing | subscription_plans, plan_entitlements, business_subscriptions, billing_events, checkout attempts | Verified provider webhook + server-side entitlement evaluation |
| Backups | business_backup_jobs, private Storage objects | Trusted scheduler/worker; owner authorization for manual requests/downloads |

No global administrator role should be added to business_members. No customer-facing browser should receive platform table write privileges or a service-role key.

## 4. Proposed relationship and integrity rules

### Identity and platform staff
- platform_staff.user_id references auth.users.id and is the only platform staff identity anchor.
- Platform staff role/status never derives from profile fields or business membership.
- platform_audit_logs.actor_user_id references auth.users where applicable; system events need an explicit actor_type/system identity convention.
- platform_approvals.requested_by and approved_by reference Auth identities; requester and approver must differ.

### Invitations and provisioning
- platform_provisioning_requests.created_by and claimed_by reference Auth identities.
- token_hash is unique; only a hash is stored.
- completed_business_id references businesses.id and is unique where one invitation must create at most one shop.
- Invitation state and timestamps must be mutually consistent.
- A claim challenge, if separate, references one invitation and is single-use, hashed, expiring and consumed in the same transaction as provisioning.
- Email destination delivery needs a protected outbox or provider handoff. An email hash alone cannot send an invitation.
- New business, owner membership, mandatory settings, invitation completion and audit event must commit or roll back together.

### Subscription and billing
- plan_entitlements references an immutable plan version; use a stable plan-version key, not a mutable display label.
- business_subscriptions.business_id references businesses.id; plan reference points to exact version.
- business_subscriptions has an explicit rule for at most one effective current subscription per business.
- billing_events has unique (provider, provider_event_id).
- Checkout attempts bind provider checkout reference, subscription, business, amount snapshot and currency. Amount/currency are server-derived.
- Webhook signature verification occurs in trusted API runtime; DB transaction records verified event and applies an allowed state transition.
- Entitlements fail closed if subscription or plan-version data is missing or ambiguous.

### Backups
- business_backup_jobs.business_id references businesses.id.
- requested_by references auth.users for owner_manual jobs; scheduled jobs may have no human requester.
- Worker claim fields, leases, retry state, artifact path, checksum and retention constraints follow the revised backup ledger proposal.
- Storage path is generated from trusted job/tenant data, never browser input.
- Backup exports must use a documented allowlist and consistent snapshot strategy.

## 5. Dependency-aware migration sequence

This is the recommended order for a clean, disposable Cloud database. It is not an instruction to run migrations against production.

### Phase 0 — Establish a clean test baseline

1. Create or obtain an isolated disposable Supabase project only when an approved no-cost test environment is available.
2. Record PostgreSQL/Supabase versions, extensions, Auth configuration, API exposure, object-creating roles, default ACLs and schema ownership.
3. Build a clean baseline migration for the existing shop schema from reviewed definitions; do not copy live customer records or secrets.
4. Reconcile all current tables, FKs, indexes, triggers, RLS policies, grants and RPC definitions.
5. Confirm the first-owner bootstrap path and tenant membership discovery in a clean install.

**Gate:** clean install succeeds, existing POS/RPC behavior is preserved, and all grants/RLS are understood. If an isolated environment is not available without new cost, stop at documentation and static review.

### Phase 1 — Common security foundation

1. Create private helper schemas and narrowly scoped permission helpers as required.
2. Establish safe object ownership and default privileges for every migration/object creator role.
3. Define controlled status/role/action catalogues and timestamp conventions.
4. Create platform_staff and its minimal server-only access boundary.
5. Create platform_audit_logs with append-only semantics, indexes and metadata allowlist.
6. Create platform_approvals only if dual-control actions are included in the first release.
7. Verify RLS, grants, function EXECUTE ACLs, sequence privileges and effective privileges.

**Gate:** no anon/customer browser access to platform administration tables; no TRUNCATE/REFERENCES/TRIGGER to browser roles; staff permission tests pass.

### Phase 2 — Invitation and onboarding foundation

1. Finalize delivery provider, protected destination handling, token lifetime and retention.
2. Create platform_provisioning_requests with state/timestamp constraints, token hash uniqueness and scoped idempotency.
3. Create transactional outbox/notification jobs if required by chosen delivery architecture.
4. Add token generation/version for resend and define delayed-delivery behavior.
5. Add claim challenge storage (single-row fields or dedicated table) according to concurrency policy.
6. Implement invitation create, rotate/resend, revoke, validate and status operations.
7. Implement customer_claim_and_provision transaction against the reconciled businesses, business_members and business_settings schema.
8. Add customer provisioning status query and safe audit events.

**Gate:** token rotation, expiry, replay denial, verified-email binding, concurrent claims, rollback and idempotent retry all pass. One invitation creates exactly one new shop and one owner membership.

### Phase 3 — Subscription catalogue and entitlements

1. Create immutable subscription_plans versions.
2. Create plan_entitlements with controlled keys, typed value validation and version linkage.
3. Create business_subscriptions and enforce one effective current subscription per business.
4. Create subscription state transition rules and server-side entitlement evaluator.
5. Add subscription usage ledger only for quotas that require atomic consumption.
6. Add audit events for every plan/subscription/entitlement change.

**Gate:** entitlement checks are server-side, database-time-based and fail closed. The customer-hosted Reusable Kit remains functional without these objects.

### Phase 4 — Billing integration

1. Select provider only after reviewing supported checkout, webhook signature verification, event ordering, refunds, renewals and reconciliation.
2. Create billing_checkout_attempts (or approve an equivalent durable mapping design).
3. Implement server-side checkout creation using owner membership and server-derived plan price/currency.
4. Create billing_events with provider-event uniqueness and safe redacted metadata.
5. Implement raw-body signature verification in the API runtime.
6. Apply verified events through one idempotent transactional operation.
7. Add retry/reconciliation jobs and audited manual correction with dual control where required.

**Gate:** duplicate, invalid, replayed, delayed and out-of-order webhooks cannot activate or mutate the wrong tenant/subscription. Browser redirects never activate subscriptions.

### Phase 5 — Tenant-aware backup service

1. Reconcile the existing backup design with final subscription entitlements and business schema.
2. Create business_backup_jobs using the revised complete ledger proposal, including claim token, lease generation, hard deadline, retry and artifact constraints.
3. Apply tenant-scoped history read policy and server-only write grants.
4. Implement atomic claim/heartbeat/complete/fail/expire operations.
5. Implement scheduler discovery from eligible businesses; never accept arbitrary tenant IDs from scheduler payload.
6. Implement owner request and owner-authorized short-lived download path.
7. Configure private Storage paths, retention and cleanup.
8. Implement consistent snapshot export, allowlisted tables, checksum/manifest and restore workflow.
9. Run two-tenant isolation, retry, concurrency, retention and restore acceptance tests.

**Gate:** Tenant A cannot discover, download, restore or alter Tenant B backup jobs or objects. Worker cannot complete a stale lease. Restore is owner-authorized and tenant-safe.

### Phase 6 — Platform console and customer app integration

1. Build platform console views on narrow server-side APIs, not direct platform table access.
2. Implement staff lifecycle, invitation management, subscription views, backup metadata/retry and approval workflows.
3. Integrate customer provisioning status and shop onboarding into frontend.
4. Integrate entitlement summaries for display, while keeping server enforcement at each operation.
5. Complete end-to-end cross-tenant and role matrix tests.
6. Run accessibility, mobile usability, logging/privacy and operational recovery checks.

**Gate:** full acceptance suite passes in disposable environment; no unresolved critical/high security findings.

### Phase 7 — Pilot and controlled production release

1. Freeze schema and migrations with checksums and rollback/forward-fix plan.
2. Complete data-protection, customer terms, retention, support and incident response review.
3. Measure hosting, storage, email, payment and support costs before approving prices.
4. Run a consenting pilot using separate Cloud infrastructure and explicit customer authorization.
5. Verify monitoring, backups, restore drills and operator access reviews.
6. Obtain explicit approval for production provisioning and deployment.

**Gate:** written launch approval, tested recovery, verified cost model and operational ownership.

## 6. Migration packaging conventions

When migrations are eventually authored:
- Use sequential, immutable migration filenames with clear domain prefixes and timestamps/sequence numbers.
- Each migration must be independently reviewable, deterministic and safe to rerun only where the migration framework explicitly supports it.
- Separate schema creation from seed data; never seed production-like personal or sales records.
- Keep platform tables, billing, backup and shop application changes in logically separate migrations.
- Add constraints/indexes only after validating actual data shape in disposable staging.
- Avoid broad grants and blanket default privileges. Verify the exact object-creating role.
- Include post-migration verification SQL and negative authorization tests.
- Provide rollback only where rollback is safe; for irreversible data transitions prefer forward fixes and documented recovery.
- Never put credentials, production UUIDs, customer data or webhook secrets in migration files.
- Record schema version and deployment commit; require backup and restore drill before risky schema changes.

## 7. Critical sequencing decisions

Do not implement in a different order without documenting the dependency:
- Do not create customer invitations before email delivery and claim-token handling are settled.
- Do not provision a business until existing shop table constraints/triggers and atomic owner bootstrap are understood.
- Do not create checkout endpoints before immutable plans and subscription lifecycle rules exist.
- Do not process billing events before provider checkout mapping and signature verification are specified.
- Do not enable subscription-based backup scheduling before entitlement evaluation and backup job ledger are tested.
- Do not expose a platform console before staff permission and audit foundations are in place.

## 8. Explicitly deferred or optional

- Dual-control approval tables may be deferred for low-risk MVP operations, but high-risk billing adjustments, staff role changes and break-glass actions need an approved alternative control.
- Claim challenge table may be omitted if single active challenge per invitation is a deliberate, tested policy.
- Separate outbox and checkout-attempt entities may be combined only if durability, retry, secrecy, idempotency and audit guarantees remain equivalent.
- Optional customer entitlement-summary and shop-summary APIs are not required if existing RLS-protected queries and server-side checks are sufficient.
- Payment provider, invitation delivery provider, trial policy, plan prices, quotas, retention promises and legal terms remain undecided.

## 9. Release status

The diagram and migration sequence are conceptual planning artifacts only. No migration has been written or executed. No new Supabase project/branch has been created. No production resource, customer data, live application, scheduled backup or main branch has been changed. The next technical prerequisite is a disposable, clean Supabase environment and a schema reconciliation pass before executable migrations are drafted.
