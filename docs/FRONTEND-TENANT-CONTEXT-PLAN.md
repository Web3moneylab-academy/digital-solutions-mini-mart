# Frontend Tenant Context Refactor Plan

Status: first frontend foundation committed on `product-kit-foundation`; runtime acceptance tests remain outstanding.

## Current behavior found in `index.html`

- Supabase URL and public publishable key are constants near the top of the module.
- The initial frontend used a fixed `BUSINESS_ID`; this was removed in commit `474c1a980aa4d75af7e5ead58d7ecfc7eace85f6`.
- `boot()` now queries `business_members` by the authenticated user ID, derives the available shops from those memberships, and selects only from that returned list.
- `loadAll()` and the app's write/RPC/backup flows now use `activeBusinessId` rather than a compiled-in shop ID.
- Business settings, sale checkout, product operations, void-sale, backup and restore also depend on the fixed business context.

## Implemented foundation

- Added a shop selector to the authenticated header; it is shown only when the user has multiple memberships.
- The selected shop is chosen from the user's membership query result, not from arbitrary user input.
- The last selection is stored in browser local storage for convenience, then checked against the fresh membership list on each boot.
- Switching shops updates the active role/business, clears the cart and edited product state, returns to Quick Sale, and reloads the shop data.
- The Refresh control now reloads the authenticated user's memberships before refreshing shop data.
- Sign-in, token refresh and user-update auth events trigger membership revalidation; sign-out clears in-memory shop context.
- A user with no remaining shop memberships is returned to sign-in with an access message, and stale in-memory shop context is cleared.
- Concurrent boot/revalidation calls share one in-flight boot operation to avoid duplicate membership loads.
- Source-level verification confirmed the old production business UUID and `BUSINESS_ID` identifier are absent from `index.html` on this branch.
- No production database or live `main` branch changes were made.

## Target behavior

Use a single authenticated context object, for example:

- `user`: authenticated Supabase user.
- `memberships`: businesses the user is actually a member of, returned by a query filtered by `user_id = auth.uid()`.
- `activeBusinessId`: selected from those returned memberships only.
- `activeRole`: role from the selected membership.
- `business`: business profile loaded through the membership-authorized relationship.

If there is exactly one membership, select it automatically. If there are multiple memberships, require the user to choose one from the authorized list. If there are no memberships, show a safe onboarding or access-denied state; do not accept a business UUID typed by the user as proof of access.

## Refactor sequence

1. Add a customer deployment config file for the Supabase URL and publishable key. The publishable/anon key is intended for browser use; service-role keys are forbidden in this file.
2. Extract the membership discovery and active-shop selection into small testable functions; add a safe no-membership onboarding path.
3. Re-check all RPCs, especially checkout, save product, void sale and restore, with a caller-supplied business ID belonging to a different test tenant.
4. Update backup export/import metadata to use the selected business, and ensure restore validates the business ID server-side.
5. Add tests for users with zero, one and multiple memberships, including revoked membership and role changes.
6. Run a full two-tenant acceptance test in a disposable environment before any release.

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
