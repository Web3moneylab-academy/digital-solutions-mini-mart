# Mini-Mart Cloud — Customer Onboarding and Provisioning Workflow

**Status:** Design specification only. Not implemented, tested or approved for production.  
**Branch:** `product-kit-foundation`  
**Date:** 2026-12-30  
**Applies to:** DIGITAL SOLUTIONS-hosted Mini-Mart Cloud only.

## 1. Purpose and product boundary

Define the secure customer journey from an authorized DIGITAL SOLUTIONS operator creating an invitation to a customer receiving their first usable Mini-Mart Cloud shop.

This workflow connects the platform staff and provisioning schema blueprint, first-owner onboarding design, tenant membership model, subscription/entitlement architecture, audit model and customer-facing application.

It does **not** apply to the one-time customer-hosted Mini-Mart Reusable Kit. That edition remains installable in a customer's own Supabase project and must not depend on Cloud invitations, platform staff tables, DIGITAL SOLUTIONS billing, or Cloud entitlement APIs.

No database objects, migrations, Auth settings, payment integration, Edge Functions, production records or live application code are changed by this document.

## 2. Non-negotiable trust boundaries

1. Supabase Auth, after server-side token verification, is the identity authority. Never trust a browser-supplied `user_id`, role, business UUID, subscription ID, plan, status, entitlement, payment result or provisioning status.
2. Platform staff are authorized through the separate `platform_staff` registry and permission catalogue. A shop owner is not platform staff; platform staff do not become shop members by default.
3. A provisioning invitation authorizes only the creation of one new shop for its intended customer. It cannot grant access to an existing tenant.
4. The server generates business IDs, owner membership, subscription assignment, entitlement state, invitation expiry and audit timestamps.
5. The first owner identity is derived from the verified Auth session and, where required, matched against a verified email address.
6. The customer browser receives only public/publishable credentials and narrowly scoped responses. Service-role credentials, raw invitation tokens after exchange, payment secrets and backup secrets remain server-side.
7. Shop creation and first owner membership must be atomic. A failure must not leave an orphan shop or half-created owner membership.
8. A browser payment redirect or success screen never activates a paid subscription. Only a verified, idempotently processed provider event or separately audited manual grant can do so.
9. The server checks tenant membership and subscription entitlements on every protected operation. UI visibility is not authorization.
10. All privileged operations are auditable; logs contain safe metadata, not credentials, raw tokens, payment payloads or tenant business records.

## 3. Actors and responsibilities

| Actor | Allowed responsibility | Must not be trusted to supply |
|---|---|---|
| Platform Owner / authorized Operations Admin | Create, resend or revoke an invitation; view safe provisioning status | Customer identity, resulting business ID, owner role, subscription activation |
| Customer | Accept invitation, authenticate, verify intended email, provide shop profile details | Business ID, owner user ID, role, plan entitlement, billing status |
| Supabase Auth | Authenticate identity and verify email/session | Shop authorization beyond authenticated identity |
| Provisioning API | Validate invite, bind verified identity, atomically consume invite and initiate provisioning | Client-provided authorization claims |
| Provisioning database transaction | Create shop and first owner membership; record durable state | Browser-supplied tenant or owner IDs |
| Billing provider webhook handler | Verify and process payment events | Browser redirect or unverified callback |
| Entitlement service | Determine current access from authoritative subscription and plan version | Frontend cache/local storage |
| Platform audit service | Record operator/customer/system actions | Unredacted secrets or full payloads |

## 4. Invitation lifecycle

Recommended lifecycle:

`pending → claimed → completed`

Alternative terminal or recovery states:

- `expired`: expiry passed before a valid claim.
- `revoked`: an authorized operator invalidated the invitation before completion.
- `failed`: provisioning could not complete and the failure was safely recorded; retry behavior depends on the durable idempotency state.

A claim should be treated as an atomic state transition, not a sequence of independent browser writes. Use a row lock or compare-and-set condition so only one concurrent claim can win. The same request idempotency key must return the original safe result and must never create a second business.

### Invitation creation

1. An authenticated platform operator requests a new customer invitation.
2. The server verifies the operator's current `platform_staff` status and exact permission (proposed: Operations Admin or Platform Owner).
3. The server validates the intended email and invitation purpose. Email binding should be required for the normal assisted-sales flow.
4. The server generates a high-entropy, cryptographically random, single-use token and stores only its cryptographic hash.
5. The server chooses the expiry; a proposed default is 72 hours, subject to operational approval.
6. The server creates a pending `platform_provisioning_requests` record with an idempotency key and minimal allowlisted metadata.
7. The server writes an audit event containing invitation ID, intended-email hash or safe masked representation, expiry and outcome. Never log the raw token.
8. The invitation delivery service sends the raw token to the intended address once. Resend should rotate the token hash and invalidate the previous token, or issue a separately tracked invitation under an explicitly defined policy.
9. The operator sees only a safe status such as sent, pending, claimed, completed, expired or revoked.

If email delivery fails, keep the request in a recoverable pending/delivery-failed state or safely revoke and recreate it. Do not display the raw token in ordinary staff tables or logs.

### Secure invitation link

- Use HTTPS and a dedicated claim route.
- Avoid third-party analytics, images, scripts or external redirects on the token-bearing page.
- Apply a restrictive referrer policy and prevent token values from entering application logs or analytics.
- Exchange the token promptly with the server, then remove it from the visible URL/history using the supported client navigation mechanism.
- Do not persist raw tokens in local storage, session storage, cookies accessible to JavaScript, or application telemetry.
- Rate-limit invalid token attempts and return generic errors that do not reveal whether an email or invitation exists.

## 5. Customer claim and identity verification

1. Customer opens the invitation link and submits the token to the claim endpoint over HTTPS.
2. The endpoint hashes the presented token and looks up the invitation by hash. It checks status, expiry, revocation and purpose using database time.
3. The endpoint returns only the next safe step; it does not disclose invitation table rows or token hashes.
4. Customer signs in or creates an Auth account using the intended email.
5. Production policy should require verified email before claim completion. The server obtains the authenticated user ID from a verified Auth JWT and checks the verified email against the invitation's intended-email binding.
6. If the email does not match or is not verified, the claim remains incomplete. Do not silently transfer the invitation to another address.
7. The customer confirms the invitation and submits only permitted shop profile fields (for example shop name, contact phone, address and timezone).
8. The server rechecks the invitation and Auth identity inside the provisioning transaction. A prior successful validation in the browser is not sufficient.
9. The server atomically marks the invitation as claimed by the verified Auth user, subject to a single-use condition.

If the customer already has an Auth account, they may sign in with it, but the same verified-email binding and invitation checks apply. Existing membership behavior must be explicit: the standard first-shop invitation should not silently attach an unrelated existing account to another tenant. A separately reviewed multi-shop invitation flow may be added later.

## 6. Atomic shop provisioning

After a valid claim, the server performs a single transaction or an equivalent durable, idempotent workflow with clear compensation semantics:

1. Lock and revalidate the invitation row; confirm it is pending, unexpired and not revoked.
2. Derive the customer identity from verified Auth context. Never accept a user ID from the request body.
3. Confirm the invitation has not already completed and that the customer is eligible for first-shop provisioning under the Cloud policy.
4. Generate a new business UUID server-side.
5. Validate and normalize shop profile fields. Apply safe defaults for currency/timezone only from an approved configuration, not from hidden browser values.
6. Insert the `businesses` row.
7. Insert exactly one `business_members` row for the verified customer with role `owner`.
8. Create required default `business_settings` and other mandatory tenant defaults, if the final schema confirms they are required. This must be in the same transaction.
9. Create a subscription record in the approved initial state, or a pending billing/setup record, using a server-selected plan version. Do not allow the customer to set plan ID or entitlement values.
10. Mark the provisioning request completed and store the resulting business ID, claimed user ID and completion time.
11. Write platform audit event(s) for invitation claim and shop provisioning.
12. Return a minimal success response containing the new shop's safe display details. The client then re-queries memberships through the normal authenticated, RLS-protected membership query.

The exact implementation boundary (database RPC, server-side API plus database transaction, or both) must be selected after the disposable environment confirms the schema, grants, RLS and Auth behavior. Do not assume a multi-step sequence of browser table inserts is atomic.

### Failure and retry behavior

- If any required database write fails before commit, the transaction rolls back the business, membership, settings, subscription and invitation state together.
- A retry with the same idempotency key returns the existing safe result or resumes the same durable workflow; it does not create a second shop.
- A retry with a different key cannot bypass the invitation's single-use rule.
- If external email or billing-provider work is needed, use a durable outbox/job record and retry that side effect separately. Do not keep a database transaction open while waiting for an external network request.
- If an external side effect succeeds but its acknowledgement is lost, reconcile by provider/message reference before retrying.
- Record safe error codes and correlation IDs; never return raw SQL, provider payloads or secrets to the browser.

## 7. Subscription assignment and payment boundary

The invitation and shop provisioning process must not be confused with paid subscription activation.

Recommended initial policy to decide before implementation:

- Provision the shop with a server-selected `pending` subscription while the customer completes billing setup; or
- Provision a clearly defined trial subscription only if DIGITAL SOLUTIONS approves the trial duration, entitlements and abuse controls.

The operator may select an approved plan code during invitation creation only if the server validates the operator's permission and resolves the exact published plan version. The customer cannot override that selection during claim. If the business can choose a plan later, the choice is submitted as a request and validated server-side against the published catalogue.

Payment flow:
1. Server creates a checkout session/reference bound to the newly provisioned business and subscription.
2. Customer is redirected to the provider's hosted payment page.
3. Browser return page displays “payment processing” until server-side reconciliation confirms the outcome.
4. Webhook handler verifies provider signature, merchant/account, amount, currency, checkout reference and event identity using the provider's official current contract.
5. Unique provider event identity and an atomic state transition make processing idempotent.
6. Server updates the subscription and records a billing event transactionally where possible.
7. Entitlement service evaluates access using database time, subscription status and immutable plan version.
8. Duplicate, delayed, out-of-order, reversed, refunded and chargeback events are reconciled without duplicate activation or incorrect extension.

No provider is selected in this design. No prices, trial length, grace period or plan limits are approved here.

## 8. First-login customer experience

After provisioning succeeds:

1. Client refreshes the authenticated session if required and queries the user's authorized `business_members` memberships.
2. The new shop appears through the same membership discovery mechanism used by the multi-tenant frontend. The client must not trust the business ID returned by an old invitation page as proof of access.
3. If the customer has one shop, select it as the active business. If multiple authorized shops exist, show the shop picker.
4. Load shop profile and settings using tenant-scoped queries.
5. Display an onboarding checklist:
   - confirm shop name, phone, address and timezone;
   - configure currency and receipt details;
   - add products and opening stock;
   - invite staff through a separately authorized owner workflow;
   - record opening expenses if applicable;
   - review backup and data-export options;
   - review subscription status and support contact.
6. Provide a small guided demo or sample-data option only when explicitly chosen. Demo records must be clearly marked and removable without touching real customer data.
7. Show a clear subscription state: setup required, trial, active, payment pending, past due, suspended or expired. The UI is informational; the server enforces actual access.
8. Provide a support route and a clear data-export/closure policy before commercial launch.

Do not create default cashier accounts, sample sales, fake revenue, or staff members without the owner's explicit action.

## 9. Revocation, expiry and support operations

- An authorized operator may revoke a pending invitation with a reason code. The claim endpoint must reject it immediately.
- Expired invitations cannot be claimed. A new invitation is a new auditable record.
- A claimed-but-incomplete workflow must have a documented recovery path. Support cannot manually set an arbitrary business ID or owner ID.
- A completed invitation cannot be reused to create another shop.
- If the customer loses access to their Auth account, use the Auth account recovery process; do not transfer ownership merely by changing an email string.
- Ownership transfer is a separate high-risk workflow requiring current-owner authorization, verified recipient identity, reauthentication/approval policy and audit trail.
- Support agents may inspect safe provisioning metadata but cannot read tenant sales, products, customer records, backup contents or payment secrets by default.
- Any exceptional staff action must be permission-checked, reason-coded, audited and subject to dual control where required.

## 10. Sequence overview

```mermaid
sequenceDiagram
    actor Ops as DIGITAL SOLUTIONS Operator
    actor Customer
    participant API as Provisioning API
    participant Auth as Supabase Auth
    participant DB as Platform Database
    participant Billing as Payment Provider
    participant App as Mini-Mart Cloud

    Ops->>API: Request customer invitation
    API->>DB: Verify staff permission; store token hash and expiry
    API-->>Ops: Safe invitation status
    API-->>Customer: Deliver one-time HTTPS invitation
    Customer->>API: Present invitation token
    API->>DB: Validate hash, status, expiry, purpose
    API-->>Customer: Request sign-in / registration
    Customer->>Auth: Authenticate and verify email
    Auth-->>Customer: Verified session
    Customer->>API: Claim + permitted shop profile
    API->>Auth: Verify JWT and verified email
    API->>DB: Atomically consume invite; create business, owner membership, defaults and pending subscription
    DB-->>API: Durable provisioning result
    API-->>Customer: Safe success response
    Customer->>App: Open Mini-Mart Cloud
    App->>DB: Query authorized memberships and tenant data
    App-->>Customer: First-login checklist and subscription state
    Customer->>Billing: Complete hosted checkout (if required)
    Billing-->>API: Signed payment webhook
    API->>DB: Verify, deduplicate, update subscription and audit
    App->>DB: Request current entitlement on protected actions
    DB-->>App: Authoritative allow/deny
```

## 11. Security, privacy and operational controls

- Invitation token entropy must be generated by a cryptographically secure server-side source; store only a one-way hash and compare safely.
- Enforce token expiry, one-time use, purpose binding, email binding, rate limits and generic failure responses.
- Use HTTPS, restrictive referrer policy, no third-party scripts on claim pages, and avoid token leakage in logs/analytics.
- Keep invitation delivery credentials, service-role credentials and payment secrets in server-side secret storage.
- Use database time for expiry and subscription periods.
- Use transaction locks/unique constraints for claim, idempotency and single active subscription rules.
- Restrict platform tables from customer-facing browser access. No direct browser writes to provisioning, staff, audit, approval, billing or usage-ledger tables.
- Apply RLS and SQL grants as separate controls; explicitly review default privileges for the actual object-creating database role.
- Add request correlation IDs and safe operational metrics for invite delivery, claim failures, provisioning latency, duplicate attempts and billing reconciliation.
- Define invitation, audit, billing-event and customer-data retention periods before launch.
- Never expose tenant business data to support operators merely to resolve onboarding issues.

## 12. Acceptance test plan

All tests must run in a disposable, isolated Cloud-like environment with at least two platform operators, two customer identities and two tenant businesses. Do not use the production Mini-Mart project.

### Invitation and staff authorization
1. Unauthenticated caller cannot create an invitation.
2. Authenticated user without an active platform staff record is denied.
3. Support Agent cannot create or revoke invitations unless explicitly granted that permission.
4. Authorized Operations Admin can create an invitation and only the token hash is stored.
5. Raw token does not appear in application logs, analytics, audit summaries or staff list responses.
6. Expired, revoked, malformed and unknown tokens are rejected with non-enumerating responses.
7. Re-sending an invitation invalidates the old token according to the approved resend policy.
8. Rate limits prevent practical token guessing and repeated claim abuse.

### Identity and atomic provisioning
9. Unverified email cannot complete a claim where verification is required.
10. A verified but mismatched email cannot claim an email-bound invitation.
11. Browser-supplied user ID, role, business ID, plan ID, status and entitlement are ignored or rejected.
12. Anonymous caller cannot provision a shop.
13. A valid invitation creates exactly one business and exactly one owner membership for the verified Auth user.
14. Required settings/default rows are created atomically with the shop.
15. A forced failure during any required insert leaves no partial business, membership, settings or subscription.
16. Two concurrent claims of the same invitation result in exactly one successful provisioning.
17. Repeating the same idempotency key returns the original result and does not duplicate the shop.
18. A different idempotency key cannot reuse a completed invitation.
19. A customer with an unrelated existing membership cannot use the first-shop flow to claim another tenant.
20. Customer A cannot read or modify Customer B's business, products, sales, expenses, members or settings.

### Subscription and billing
21. Customer cannot choose or modify a plan version or entitlement through browser input.
22. Pending payment or browser “success” redirect does not activate a paid subscription.
23. Invalid webhook signature, wrong amount/currency/reference or unknown event is rejected or quarantined.
24. Duplicate webhook event is processed once.
25. Out-of-order payment events do not incorrectly activate, extend or cancel a subscription.
26. Entitlement checks fail closed when subscription or plan data is missing, ambiguous or expired.
27. A valid trial (if approved) receives only its approved trial entitlements and ends using database time.

### Operations and recovery
28. Revoked invitation immediately fails even if the customer still has the old link.
29. Support Agent cannot view tenant transaction data or backup contents by default.
30. Ownership recovery/transfer cannot be performed by changing an email or supplying a user ID.
31. Every invitation creation, resend, revoke, claim, provisioning result and privileged recovery action has a safe audit event.
32. Customer can complete first login, configure shop profile and begin normal use without any test data being inserted automatically.

## 13. Implementation gates and dependencies

Before implementation:
1. Reconcile this flow with `docs/OWNER-ONBOARDING-DESIGN.md` and inspect the exact current `businesses`, `business_members`, `business_settings`, `profiles` schema, constraints, triggers, grants and RLS policies.
2. Reconcile invitation fields and lifecycle with `docs/PLATFORM-ADMIN-DATABASE-SCHEMA-BLUEPRINT.md`.
3. Finalize email binding, expiry, resend, trial/pending policy, plan selection and account-with-existing-membership policy.
4. Decide the transactional boundary and outbox strategy; prove atomicity and idempotency in a disposable environment.
5. Select a payment provider only after reviewing supported payment methods, webhook verification, refunds, reversals and reconciliation.
6. Build repeatable migrations and automated negative tests; verify effective grants, RLS and default ACLs.
7. Conduct a privacy/security review and a controlled pilot with consenting test customers.
8. Obtain explicit approval for any production deployment separately.

The current production Supabase project and live `main` branch remain untouched. No migrations were executed, no invitations were sent, no customer businesses were created, no payment provider was selected, and no subscription was activated.
