# DIGITAL SOLUTIONS Retail Management Suite
## Productization plan

This branch is a productization workspace. The live Mini-Mart app on `main` remains unchanged.

## Product editions

### 1. Mini-Mart Reusable Kit
- Customer deploys a separate copy into their own hosting and Supabase project.
- Includes POS, products/inventory, expenses, staff roles, performance reports, CSV exports, backup and restore.
- Delivered with setup guide, schema/migrations, configuration template, sample data option, and licence terms.
- One-time licence; optional paid installation, customization, and support.

### 2. Mini-Mart Cloud
- DIGITAL SOLUTIONS hosts and maintains the application.
- Multiple independent businesses share the platform, but never share business records.
- Monthly or annual subscription, with plan entitlements, usage limits, support and backups.

## Current foundation inspected

- Frontend: single-page HTML application in `index.html`.
- Authentication: Supabase Auth.
- Data model: `businesses`, `business_members`, `business_settings`, `products`, `sales`, `sale_items`, `expenses`, `stock_movements`, `audit_logs`, and `profiles`.
- Business data is keyed by `business_id`.
- Existing RLS policies use `private.has_business_role(...)` for tenant membership and role checks.
- Checkout, product save and sale void use database RPCs.
- Existing application still hard-codes the original business ID in its frontend. It must be replaced with authenticated membership discovery and an explicit active-business context before becoming multi-business.
- Existing live project contains the current shop's operational data and scheduled/private backup workflows. Do not repurpose it as a public customer test environment.

## Non-negotiable safety boundaries

1. Keep the existing production Supabase project, owner account, business ID, records, scheduled backups and storage bucket intact.
2. Keep the live GitHub Pages deployment on `main` unchanged while product work is developed on `product-kit-foundation`.
3. Do not add test businesses, test sales, or test users to the production database.
4. Never expose a Supabase service-role key or backup secret in browser code, repository files, or customer kits.
5. Every tenant-owned table and privileged database function must enforce the authenticated user's membership in the requested business. Frontend filtering alone is not tenant isolation.
6. Subscription expiry and feature entitlements must be checked server-side; hiding buttons in the browser is not access control.
7. A customer's backup and restore operations must be scoped to that customer's business only.

## Proposed cloud architecture

- `businesses`: tenant/shop profile.
- `business_members`: user-to-business membership and role.
- `business_settings`: receipt and operational settings.
- `subscription_plans`: published plan definitions and feature limits.
- `business_subscriptions`: business plan, status, billing period and renewal/expiry metadata.
- `plan_entitlements`: feature and quota configuration.
- `billing_events`: verified payment-provider events and idempotency references.
- Server-side onboarding function: creates a business and owner membership safely.
- Server-side billing webhook: verifies payment-provider signatures and updates subscription state.
- Server-side entitlement helper: checks active subscription and allowed feature/usage.
- Subscription/entitlement policy and atomic usage reservations are specified in `docs/SUBSCRIPTION-ENTITLEMENT-ARCHITECTURE.md`.
- Admin console: DIGITAL SOLUTIONS support and subscription operations, with tightly restricted access. The role model, workflows, audit controls and acceptance gates are specified in `docs/SUPER-ADMIN-CONSOLE-ARCHITECTURE.md`. The proposed platform staff, audit, provisioning and approval tables, permission catalogue, RLS/grant baseline and acceptance tests are specified in `docs/PLATFORM-ADMIN-DATABASE-SCHEMA-BLUEPRINT.md`.
- Cloud customer invitation, verified identity claim, atomic shop/owner provisioning, subscription handoff, first-login checklist, recovery paths and negative acceptance tests are specified in `docs/CUSTOMER-ONBOARDING-AND-PROVISIONING-WORKFLOW.md`. This workflow is Cloud-only; the customer-hosted Reusable Kit retains its separate first-owner setup.
- Proposed versioned request/response contracts, caller authorization, idempotency, transaction boundaries, billing webhook boundary, safe error catalogue and API acceptance tests are specified in `docs/CLOUD-PROVISIONING-API-CONTRACTS.md`. These routes are design proposals only and are not deployed.
- The database-to-API mapping, per-route table/function dependencies, missing invitation delivery and claim-challenge fields, idempotency scope, checkout-attempt proposal, index catalogue, RLS/grant boundaries and disposable-environment test gates are specified in `docs/CLOUD-PROVISIONING-DATABASE-API-MAPPING.md`. This is a design gap analysis, not a migration.
- The conceptual entity-relationship diagram, domain boundaries, integrity rules, dependency-aware migration phases, release gates and migration packaging conventions are specified in `docs/CLOUD-DATABASE-RELATIONSHIP-AND-MIGRATION-SEQUENCE.md`. This is planning documentation only; no migrations have been created or run.

Payment-provider integration is deliberately not selected yet. No live payment processing should be added until the provider, webhook verification, refunds, renewals and reconciliation are designed.

- The customer-hosted Reusable Kit's clean-install database scope, confirmed object inventory, migration dependency order, least-privilege/RLS requirements, RPC and backup boundaries, proposed repository layout and release gates are specified in `docs/REUSABLE-KIT-CLEAN-INSTALL-SCHEMA-SPEC.md`. Exact production catalog evidence for constraints, RLS policies and triggers is recorded in `docs/REUSABLE-KIT-CATALOG-DETAILS.md`; column/index and RPC review is in `docs/REUSABLE-KIT-FUNCTION-AND-SCHEMA-REVIEW.md`. A core table/constraint/index SQL draft is in `docs/sql/REUSABLE-KIT-CORE-SCHEMA-DRAFT.sql`. These are reconstruction artifacts only: the SQL draft has not been executed, and exact grants, helper/RPC redesign, frontend reconciliation and disposable-project tests remain release gates.

## Delivery sequence

### Phase 1 — Safe product workspace
- Keep production `main` unchanged.
- Document the current schema, RPCs, RLS policies and deployment process.
- Create a separate staging Supabase project before schema or onboarding experiments.
- Build repeatable database migrations and a clean install process.

### Phase 2 — Reusable Kit
- Replace hard-coded tenant configuration with a documented setup/configuration step.
- Add safe first-owner onboarding for a fresh customer database.
- Provide migration files, configuration example, optional demo seed, installation guide and licence.
- Test in an isolated staging project before packaging.

### Phase 3 — Cloud multi-business platform
- Add business creation and business switching.
- Audit every table, RPC, trigger, view, backup path and storage policy for tenant isolation.
- Add subscription plans, server-side entitlements and payment webhook processing.
- Add the DIGITAL SOLUTIONS super-admin console.
- Test cross-tenant access denial before any customer launch.

### Phase 4 — Commercial launch
- Publish product documentation and support terms.
- Pilot with a small number of consenting businesses.
- Validate support workload, hosting costs and pricing before public launch.

## Pricing hypotheses (not validated)

- Reusable Kit: one-time licence, with optional setup/customization.
- Cloud Basic: proposed ₦5,000/month.
- Cloud Business: proposed ₦10,000/month.
- Cloud Premium: proposed ₦20,000/month.

These are working hypotheses only. Confirm costs, included usage, support scope and market willingness to pay before publishing prices.


The security baseline design and proposed least-privilege grant matrix are documented in `docs/REUSABLE-KIT-SECURITY-BASELINE-DESIGN.md` and `docs/sql/REUSABLE-KIT-PRIVILEGE-BASELINE-DRAFT.sql`. These are design/proposal artifacts only. The production audit confirmed dangerous inherited `TRUNCATE`/`REFERENCES`/`TRIGGER` privileges and broad authenticated table grants; the Kit must use an atomic first-owner creation RPC, exact per-table grants, hardened RLS and explicit function ACLs. No production resources were changed. Disposable-project validation remains mandatory.

The current frontend's actual reads, writes and RPC calls are mapped to a narrower browser grant matrix in `docs/REUSABLE-KIT-FRONTEND-PERMISSION-MAP.md`. The security design and privilege draft have been refined to that observed usage; they remain unexecuted proposals pending full-repository review and disposable-project tests.

The proposed clean-install RLS policies and atomic first-owner onboarding RPC are drafted in `docs/sql/REUSABLE-KIT-RLS-AND-ONBOARDING-DRAFT.sql`, with security decisions, unresolved risks and disposable-project acceptance tests in `docs/REUSABLE-KIT-RLS-AND-ONBOARDING-REVIEW.md`. These files end in ROLLBACK / are design-only and have not been executed. The current frontend permission map and least-privilege grant draft remain separate inputs; reconcile them before preparing an install migration.

The customer-hosted first-shop onboarding UI behavior, zero-membership state handling, RPC requirements, idempotency safeguards and disposable-project acceptance gates are specified in `docs/REUSABLE-KIT-FIRST-SHOP-ONBOARDING-UI-SPEC.md`. This is design-only; no frontend code or database resources were changed. The UI must remain feature-flagged off until the RPC is installed and tested in a disposable Supabase project.


The first-shop creation RPC proposal now includes caller-scoped idempotency using a unique (user_id, request_key) ledger, canonical payload matching, transactional retry behavior and concurrency tests. See docs/REUSABLE-KIT-ONBOARDING-IDEMPOTENCY-DESIGN.md. The RLS/onboarding SQL remains a rollback-only draft; no database or frontend changes were deployed.
