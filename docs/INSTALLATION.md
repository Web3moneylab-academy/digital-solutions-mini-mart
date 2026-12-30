# Mini-Mart Reusable Kit — Installation Guide (Draft)

> Status: preparation draft. This is not yet a customer-ready installer. Do not deploy this branch as a live shop.

## 1. What you need

- A separate Supabase project owned by the customer.
- A GitHub account or another static hosting provider.
- Access to the customer's Supabase project settings and SQL editor.
- A modern browser and an email address for the first shop owner.

## 2. Important separation rule

Each customer installation must use its own Supabase project and its own authentication users, database, storage and backup secrets. Never point a customer installation at the DIGITAL SOLUTIONS demonstration/production project.

The existing production project and its business records are not part of this kit.

## 3. Planned installation sequence

1. Create a new Supabase project for the customer.
2. Apply the reviewed database migrations supplied with the final kit.
3. Configure the customer-specific Supabase project URL and publishable/anon key in the app's public configuration.
4. Complete secure first-owner onboarding. The owner account must be created through Supabase Auth and linked to the new business by a server-side onboarding flow.
5. Deploy the app to the customer's hosting account.
6. Sign in as the owner and verify business profile, products, staff roles, sales, expenses and reports.
7. Configure private backups for that customer project and verify a restore procedure before real trading.

## 4. Configuration requirements

The current prototype still contains a fixed Supabase project URL and a fixed business ID. These must be removed from the reusable build.

The finished kit will use:
- Customer-specific Supabase URL.
- Customer-specific publishable/anon key (never a service-role key in browser code).
- Authenticated membership discovery to determine which business the signed-in user may access.
- A server-validated active-business context.

Do not manually replace only the business ID and assume the app is multi-tenant safe.

## 5. Security checklist before launch

- [ ] Every tenant-owned table has verified row-level security.
- [ ] Every RPC checks authenticated membership and role server-side.
- [ ] No customer can read or modify another customer's records.
- [ ] First-owner onboarding cannot let a user claim an existing business.
- [ ] Service-role keys and backup secrets remain server-side.
- [ ] Storage policies scope files to the correct customer/business.
- [ ] Backup and restore operations are scoped to the customer's own project/business.
- [ ] Staff permissions are tested with a non-owner account.
- [ ] Cross-business access-denial tests pass.
- [ ] A backup restore has been tested in an isolated environment.

## 6. Current readiness

The existing Mini-Mart features are a starting point, not proof of a reusable or multi-tenant release. The application and database security model must be reviewed and adapted before the kit is sold or used for customer operations.

## 7. Support and release policy

This draft does not promise installation support, uptime, data recovery, payment processing or subscription billing. Those terms will be published only after the delivery model and support limits are agreed.
