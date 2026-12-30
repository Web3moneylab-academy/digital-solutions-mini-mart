# Mini-Mart Cloud — Subscription and Entitlement Architecture

**Status:** Design proposal only; not implemented or tested.  
**Branch:** `product-kit-foundation`  
**Date:** 2026-12-30

## 1. Purpose

Define how DIGITAL SOLUTIONS decides which hosted shops may use Mini-Mart Cloud features, how usage limits are enforced, and what happens when a subscription changes state.

This design applies only to the hosted Mini-Mart Cloud edition. The one-time customer-hosted Reusable Kit must not depend on DIGITAL SOLUTIONS subscription tables or phone-home entitlement checks.

No plan prices, quotas or retention promises are approved in this document. The previously discussed ₦5,000 / ₦10,000 / ₦20,000 monthly figures remain unvalidated pricing hypotheses.

## 2. Core security principles

1. Entitlements are enforced server-side. Hiding a button in the frontend is not access control.
2. A browser may request an operation but cannot supply its plan, subscription status, quota, expiry date or entitlement values.
3. The tenant is derived from a verified user membership or trusted worker job row.
4. Subscription status is read from the authoritative subscription record, not user metadata, browser storage, JWT custom claims or a cached frontend object.
5. Payment status changes only after a verified payment-provider event or an audited manual admin action.
6. A payment webhook is idempotent and cannot let a customer choose another tenant's subscription.
7. Plan changes are versioned. Existing subscriptions retain a known plan version until explicitly migrated.
8. Every billing and entitlement change is auditable.
9. Customer-hosted Reusable Kit installations remain independently operable and do not lose features if DIGITAL SOLUTIONS Cloud billing services are unavailable.

## 3. Recommended data model

### A. `subscription_plans`

Published plan catalogue controlled by DIGITAL SOLUTIONS.

Suggested fields:
- `id` UUID primary key.
- `code` stable unique code (for example `cloud_basic`).
- `name` display name.
- `version` positive integer.
- `description`.
- `is_published` boolean.
- `created_at`, `updated_at`.

Plan versions should be immutable after assignment to a subscription. A price change or entitlement change creates a new version rather than silently changing the terms of existing customers.

### B. `plan_entitlements`

One row per plan-version feature or limit.

Suggested fields:
- `plan_id` foreign key to the exact plan version.
- `entitlement_key` controlled key, such as `backup.enabled`, `backup.frequency_hours`, `backup.retention_days`, `backup.manual_requests_per_period`, `backup.max_bytes`, `staff.max_active`, `support.level`.
- `value_json` JSONB with strict type and range validation by a controlled catalogue.
- composite primary key (`plan_id`, `entitlement_key`).

Do not accept arbitrary entitlement keys or values from the browser. The application should use a versioned allowlist of known keys and validate the expected type and bounds for each key.

### C. `business_subscriptions`

The current and historical subscription assignment for a business.

Suggested fields:
- `id` UUID primary key.
- `business_id` foreign key.
- `plan_id` foreign key to a specific immutable plan version.
- `status`: `pending`, `trialing`, `active`, `past_due`, `grace_period`, `suspended`, `cancelled`, `expired`.
- `billing_provider` nullable provider code.
- `provider_customer_ref` and `provider_subscription_ref` nullable opaque references (never store secret credentials).
- `current_period_start`, `current_period_end`.
- `trial_ends_at`, `grace_ends_at`, `cancel_at_period_end`, `cancelled_at`.
- `created_at`, `updated_at`.

A business should have at most one effective current subscription at a time. Historical subscriptions remain available for reconciliation and audit; use a reviewed partial unique index or an explicit current-subscription pointer rather than relying on application-side filtering.

### D. `billing_events`

Append-only record of provider webhook events and audited admin adjustments.

Suggested fields:
- `id` UUID primary key.
- `provider`, `provider_event_id` (unique together).
- `business_id` nullable until safely resolved.
- `subscription_id` nullable until safely resolved.
- `event_type`.
- `received_at`, `processed_at`.
- `processing_status`: `received`, `processed`, `ignored`, `failed`.
- `safe_error_code`.
- `payload_digest` (hash only) and minimal redacted metadata.

Do not store full payment card data, provider secrets, webhook signing secrets, raw authorization headers, or unnecessary personal data. If a provider payload must be retained for reconciliation, store it in a separately protected, access-controlled location with an explicit retention policy.

## 4. Subscription state and feature access

The subscription status is not itself the entitlement. The server evaluates both status and the plan's feature limits.

Recommended default access policy (must be approved before launch):

| Status | Core POS / records | New manual backups | Scheduled backups | Download retained backups |
|---|---|---|---|---|
| pending | No hosted access except payment/setup | No | No | No |
| trialing | Trial entitlements only | If trial allows | If trial allows | Yes, while valid |
| active | Plan entitlements | Plan quota | Plan frequency | Yes, while retained |
| past_due | Existing access during configured short grace only | No new paid usage by default | Pause or limited policy | Yes, during retention |
| grace_period | Existing access according to grace policy | Normally no | Normally pause | Yes, during retention |
| suspended | Read-only or blocked per documented policy | No | No | Allow owner export during defined recovery window |
| cancelled | Access until paid-through period end if cancel-at-period-end | Until paid-through date, policy permitting | Until paid-through date | Yes, until retention expiry |
| expired | No hosted operational access | No | No | Time-limited owner export only if policy permits |

Do not immediately delete customer data or backups on payment failure. Define a transparent notice, grace period, export window and final deletion policy. Legal, consumer and data-protection obligations must be reviewed before launch.

A billing cancellation scheduled for period end is not the same as immediate cancellation. The effective access end is determined server-side from the subscription dates and status.

## 5. Entitlement evaluation contract

Implement one trusted server-side entitlement service/helper used by all privileged endpoints.

Inputs:
- verified Auth user ID (for human actions);
- business ID derived from a verified membership or trusted job;
- controlled entitlement key;
- optional requested usage amount.

Evaluation sequence:
1. Verify caller identity for human actions.
2. Verify current business membership and required role.
3. Fetch the authoritative current subscription for the business.
4. Evaluate status and period dates using database time.
5. Resolve the exact immutable plan version and entitlement key.
6. Apply status-specific policy (active, trial, grace, suspended, etc.).
7. Check quota/size/frequency against authoritative usage records.
8. Return a minimal allow/deny result and validated limit; do not expose billing internals unnecessarily.

The helper must fail closed if the subscription, plan version or entitlement is missing, ambiguous, expired or malformed. A trusted emergency admin override must be separate, time-limited, reason-coded and audited.

Do not duplicate subscription logic independently in every Edge Function. The backup request endpoint, scheduled worker, download endpoint, restore endpoint and future paid features must use the same reviewed entitlement contract.

## 6. Backup quota and retention enforcement

### Manual backup quota

- Count only successful or accepted manual backup requests according to an explicitly chosen quota rule.
- Define whether failed attempts consume quota. Recommended initial policy: a request consumes a quota slot when accepted; transient worker retries do not consume additional slots.
- Scope usage to the subscription billing period, using server/database time.
- Enforce quota atomically with job creation. A read-count-then-insert sequence is race-prone under concurrent requests.
- Idempotent retries of the same request must not consume another slot.
- Scheduled backups use a separate entitlement and do not consume manual request quota unless the plan explicitly says otherwise.
- If quota is exhausted, return a clear safe response and the next reset date; do not create a job.

### Retention

- Compute `retention_until` server-side from the plan version and successful completion timestamp.
- Never accept a retention date from the browser or worker request body.
- A plan change must not silently shorten an already-promised retention period. Recommended default: preserve each existing artifact's committed retention deadline; new backups use the new plan version.
- A downgrade may affect future backups and future retention windows, but existing artifacts follow the published downgrade/export policy.
- Retention deletion is a separate workflow from orphan cleanup and must check holds, job linkage, exact object path, and audit requirements.

### Storage limits

- Enforce maximum uncompressed and compressed export sizes server-side.
- Fail safely before signing or uploading beyond configured limits.
- Monitor actual bytes per business and total platform storage.
- Avoid pricing plans until real backup size distributions and storage/egress costs are measured.

## 6A. Atomic usage reservation ledger

Counting backup-job rows at request time is not sufficient to enforce a quota safely under concurrent requests. Use a dedicated period-usage ledger or equivalent transactional counter.

Suggested table: `subscription_usage_periods`:
- `id` UUID primary key.
- `subscription_id` foreign key.
- `entitlement_key` controlled metric key (for example `backup.manual_requests`).
- `period_start`, `period_end` timestamps copied from the authoritative subscription billing period.
- `used_count` non-negative integer.
- `updated_at`.
- Unique key on (`subscription_id`, `entitlement_key`, `period_start`).

A trusted server-side transaction/RPC must:
1. Lock or atomically upsert the period counter.
2. Confirm the subscription is still eligible and the period has not ended.
3. Check the plan limit against the current counter.
4. Create the backup job and increment the counter in the same transaction.
5. Record the request idempotency identity so a retry returns the original job without incrementing again.
6. Roll back both job and usage reservation if either operation fails.

Do not expose direct browser writes to usage counters. Reconcile counters against accepted job requests periodically and alert on drift. Define a safe correction procedure with an audit event; do not silently reset counters.

## 7. Payment provider boundary

Provider selection is not made yet.

When selected:
1. Create checkout/payment requests server-side using the provider's supported API.
2. Bind the checkout reference to a server-created business/subscription record.
3. Verify webhook signatures using the provider's current official documentation.
4. Validate event identity, amount, currency, merchant account and checkout reference.
5. Deduplicate using the provider event ID and a unique constraint.
6. Reconcile provider state before activating or extending a subscription.
7. Update subscription state and append the billing event transactionally where possible.
8. Handle out-of-order, duplicate, delayed and failed webhook deliveries.
9. Support refunds, chargebacks, reversals, renewals and manual reconciliation.
10. Never activate a plan from a browser redirect or client-side success message alone.

Manual admin grants must record the operator, reason, target business, plan version, start/end dates and audit timestamp. Admin access must use a separate privileged role and strong authentication; normal shop owner/manager roles cannot grant themselves entitlements.

## 8. Product separation

### Reusable Kit (one-time customer-hosted licence)
- Runs in the customer's own hosting and Supabase project.
- No recurring Cloud subscription dependency.
- Customer controls its own data and backup configuration.
- Optional paid installation/support is a separate service contract.
- Licence terms govern permitted use; do not disable customer POS access through a remote billing check.

### Mini-Mart Cloud (hosted subscription)
- DIGITAL SOLUTIONS controls platform hosting and plan catalogue.
- Subscription status and entitlements are server-authoritative.
- Data export and offboarding are defined before charging customers.
- Billing provider integration is isolated from the POS transaction path.

## 9. Commercial decisions still required

Do not invent or publish values yet. Validate these from hosting costs, storage measurements, support workload and customer interviews:
- plan names and monthly/annual prices;
- backup frequency per plan;
- retention days / restore points;
- manual backup requests per billing period;
- maximum export size and storage allocation;
- staff seats and branch limits;
- support response commitments;
- trial length and eligibility;
- grace period and export window;
- refund, cancellation and downgrade policy.

The previously discussed ₦5,000 / ₦10,000 / ₦20,000 monthly prices are unvalidated hypotheses, not approved plan prices.

## 10. Required acceptance tests

| ID | Scenario | Expected result |
|---|---|---|
| ENT-01 | Browser sends a forged plan or status | Ignored/rejected; server record wins |
| ENT-02 | User changes local storage/JWT user metadata to premium | No entitlement change |
| ENT-03 | Business has no subscription | Paid features fail closed |
| ENT-04 | Subscription is active and entitlement exists | Feature allowed within limits |
| ENT-05 | Subscription period has ended | Access follows server-defined expiry policy |
| ENT-06 | Payment webhook has invalid signature | No billing/subscription change |
| ENT-07 | Duplicate provider event delivered | Processed once |
| ENT-08 | Out-of-order payment events | Reconciliation prevents incorrect downgrade/activation |
| ENT-09 | Owner A attempts to read/change B subscription | Denied |
| ENT-10 | Two simultaneous manual backup requests at quota boundary | Atomic quota prevents overuse |
| ENT-11 | Same request retried with same idempotency key | One logical job and one quota consumption |
| ENT-12 | Backup worker retries a failed attempt | No extra manual quota consumed |
| ENT-13 | Scheduled backup runs | Uses scheduled entitlement, not manual quota |
| ENT-14 | Retention date is forged by browser | Ignored; server computes it |
| ENT-15 | Plan downgrade occurs | Existing artifact retention follows published grandfathering policy |
| ENT-16 | Subscription expires | Customer data is not immediately deleted; export/grace policy applies |
| ENT-17 | Reusable Kit runs without Cloud billing service | Core customer-hosted app remains operational |
| ENT-18 | Admin grants temporary entitlement | Reason, operator, scope and expiry are audited |

## 11. Implementation sequence and production boundary

1. Approve commercial policy and state access matrix.
2. Inspect current schema and ACLs in a disposable project.
3. Design migrations, RLS and immutable plan version rules.
4. Implement server-side entitlement helper and unit tests.
5. Implement atomic quota reservation integrated with owner backup job creation.
6. Implement signed download/retention checks against the same helper.
7. Add provider checkout/webhook only after provider selection and signature-verification review.
8. Test two tenants, race conditions, event replay, cancellation and downgrade.
9. Obtain explicit approval before any production deployment.

This document is a design proposal. No subscription tables, payment integration, billing webhook, entitlement RPC, production database, Edge Function, or live application code has been changed.
