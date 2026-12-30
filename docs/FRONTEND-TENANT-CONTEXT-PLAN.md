# Frontend Tenant Context Refactor Plan

Status: design plan only. No application code changed by this document.

## Current behavior found in `index.html`

- Supabase URL and public publishable key are constants near the top of the module.
- A fixed `BUSINESS_ID` constant is used throughout queries, RPC calls, backup creation and restore validation.
- `boot()` queries `business_members` but filters by that fixed business ID and the authenticated user.
- `loadAll()` uses the same constant for products, sales, expenses and staff.
- Business settings, sale checkout, product operations, void-sale, backup and restore also depend on the fixed business context.

## Target behavior

Use a single authenticated context object, for example:

- `user`: authenticated Supabase user.
- `memberships`: businesses the user is actually a member of, returned by a query filtered by `user_id = auth.uid()`.
- `activeBusinessId`: selected from those returned memberships only.
- `activeRole`: role from the selected membership.
- `business`: business profile loaded through the membership-authorized relationship.

If there is exactly one membership, select it automatically. If there are multiple memberships, require the user to choose one from the authorized list. If there are no memberships, show a safe onboarding or access-denied state; do not accept a business UUID typed by the user as proof of access.

## Refactor sequence

1. Introduce a customer deployment config file for the Supabase URL and publishable key. The publishable/anon key is intended for browser use; service-role keys are forbidden in this file.
2. Add `loadMemberships()` after authentication. Query memberships by authenticated user ID only; rely on RLS for authorization.
3. Add `selectActiveBusiness()` and keep the selected business ID only in runtime state. Any persisted selection must be checked against the latest membership list after every login/session refresh.
4. Replace every `BUSINESS_ID` reference with a required `activeBusinessId` from that context.
5. Ensure every database query continues to include the active business ID as a data filter, while recognizing that RLS and RPC authorization—not the filter—are the security boundary.
6. Re-check all RPCs, especially checkout, save product, void sale and restore, with a caller-supplied business ID belonging to a different test tenant.
7. Update backup export/import metadata to use the selected business, and ensure restore validates the business ID server-side.
8. Add tests for users with zero, one and multiple memberships, including revoked membership and role changes.

## UI behavior

- One membership: load directly.
- Multiple memberships: show a shop switcher after login.
- No membership: show a clear “No shop access” state with a safe next step.
- On shop switch: clear cart, loaded records, staff selection and report filters before loading the new business.
- Re-check membership on refresh and session changes.

## Important guardrails

- Do not implement this refactor against the live production deployment.
- Do not create fake businesses/users in production to test switching.
- Do not store an arbitrary business ID in local storage and trust it.
- Do not rely on frontend role checks to protect privileged operations.
- Keep the existing production shop on `main` unchanged until a fully tested release is explicitly approved.
