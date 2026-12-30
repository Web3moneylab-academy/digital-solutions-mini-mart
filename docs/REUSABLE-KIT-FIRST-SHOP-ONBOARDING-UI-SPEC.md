# Reusable Kit First-Shop Onboarding UI — Implementation Specification

Status: design only; not implemented or deployed.

Target branch: `product-kit-foundation`

## Purpose

Give a newly authenticated customer with no shop membership a safe, explicit way to create their first shop in a clean customer-hosted installation. Preserve the existing sign-in, invited-staff password setup, tenant selection, cashier/owner workflows and production deployment.

This specification applies to the customer-hosted Reusable Kit first-owner flow. The Cloud invitation/provisioning flow remains governed by `CUSTOMER-ONBOARDING-AND-PROVISIONING-WORKFLOW.md`.

## Current frontend behavior observed

The current `index.html`:
- Has separate login, invited-staff password and authenticated app views.
- Calls `performBoot()` after sign-in and during session revalidation.
- Retrieves the authenticated user using `sb.auth.getUser()`.
- Loads `business_members` for the authenticated user and embeds the related business profile.
- Selects a previously saved business only if it appears in the freshly fetched membership list.
- Shows the shop picker only when the user has multiple memberships.
- On zero memberships, clears the in-memory business context and throws an access message.
- The sign-in handler currently catches boot errors and returns to the login view. This behavior must be adjusted carefully for the zero-membership case: the authenticated session must be retained and the onboarding view shown, not treated as a failed sign-in.
- A membership refresh, auth event or later sign-in must always re-check the server membership list; local storage is never proof of access.

## User experience

### State A — Signed out

Keep the existing login screen and credentials behavior unchanged.

### State B — Authenticated, membership lookup pending

Show a neutral loading state. Do not briefly show the shop creation form until the server membership query has completed successfully.

### State C — Authenticated, zero valid memberships

Show a dedicated first-shop onboarding view, not the dashboard and not the sign-in screen.

Suggested copy:
- Heading: `Create your shop`
- Explanation: `Your account is ready. Set up your first shop to start managing sales, products and expenses.`
- Required field: Shop name
- Optional fields: Phone number, shop address
- Currency defaults: `NGN` and `₦`
- Time zone default: `Africa/Lagos`
- Primary action: `Create shop`
- Secondary action: `Refresh access` (re-query membership; do not create anything)
- Sign-out action remains available.

Currency and timezone can be advanced settings later; for the initial UI, defaults should be visible and editable only if the RPC and validation contract explicitly support them.

### State D — Membership exists

Continue the current membership selection and dashboard loading path without visual or behavioral regression.

### State E — Shop creation submitted

- Disable the submit button and prevent duplicate clicks while the request is in flight.
- Display a progress message.
- Call only `supabase.rpc('create_business_with_owner', ...)`.
- Do not directly insert into `businesses`, `business_members`, or `business_settings` from the browser.
- Do not accept a role, creator ID, owner user ID, business ID, subscription status or entitlement from the form.
- Do not automatically retry a request whose outcome is unknown. The current draft RPC lacks a request-key/idempotency parameter; this must be fixed before enabling the UI.
- On success, re-run the authenticated membership query. The newly created shop must appear in that trusted query before it can become the active tenant.
- Select the verified membership, store the selected ID only as a convenience, then continue through the existing business initialization and `loadAll()` path.
- If the RPC returns success but the membership is not visible, show a recoverable message and provide a refresh action. Never trust a returned UUID as authorization.

## Required RPC contract before UI activation

The current draft `create_business_with_owner` is design-only and has not been installed or tested. Before the UI can call it, the disposable-project migration must establish and verify:

1. Authenticated-only EXECUTE; no PUBLIC or anon execution.
2. Identity derived exclusively from `auth.uid()`; caller cannot set owner or creator.
3. One transaction creates the business, owner membership, default settings and initial audit record.
4. Strict validation and length bounds for all user-supplied fields.
5. Safe currency/timezone allowlists or equivalent validation.
6. Caller-scoped idempotency key/request key with a unique constraint and stable retry result.
7. No direct browser INSERT grant/policy on tenant bootstrap tables.
8. Function ownership, SECURITY DEFINER, empty search_path, fully qualified object references and explicit grants verified.
9. Concurrent duplicate requests and lost-response retries tested.
10. The RPC returns only the newly created business identifier and a minimal status; membership re-query remains authoritative.

Do not call the production Supabase project to install or test this RPC.

## Frontend implementation requirements

1. Separate membership-query errors from a successful empty membership result. Network/RLS/query failures must show an error and retry option, not the onboarding form.
2. Preserve the authenticated user/session when showing onboarding.
3. Add a dedicated onboarding view with accessible labels, inline validation, `aria-live` feedback and mobile layout.
4. Keep the sign-out path available from onboarding.
5. Ensure auth `SIGNED_IN`, `TOKEN_REFRESHED` and `USER_UPDATED` revalidation can transition between onboarding and app states.
6. Ensure `SIGNED_OUT` clears onboarding state and returns to login.
7. Ensure a newly created membership is fetched from the database before setting `activeBusinessId`.
8. Keep the existing multi-shop picker and local-storage validation behavior intact.
9. Guard the UI behind an explicit build/config feature flag until the verified RPC migration is installed. Default the flag to off.
10. Do not expose service-role credentials or add direct table writes.

## Acceptance tests (disposable Supabase project only)

- Signed-out visitor sees login, not onboarding.
- Authenticated user with no membership sees onboarding only after a successful empty membership query.
- Membership query error shows retry/error state, never onboarding.
- Existing owner with one shop enters the current dashboard.
- Existing staff/cashier with membership enters the current dashboard with current role restrictions.
- User with multiple memberships sees the existing picker.
- Forged local-storage business ID is ignored.
- Submit button blocks duplicate clicks.
- Invalid/blank shop name is rejected client-side and server-side.
- RPC rejects unauthenticated callers and ignores forged creator/owner fields.
- Caller cannot create another user's owner membership.
- Repeated request key returns the same shop without duplicate creation.
- Concurrent requests cannot create duplicate shops for the same idempotency key.
- Successful RPC followed by membership re-query selects only the verified membership.
- RPC success with delayed membership visibility shows recoverable state.
- Network failure does not silently retry the creation RPC.
- Sign-out clears onboarding state.
- Auth token refresh preserves/revalidates correct state.
- Existing shop switching, cashier sale flow, reports and owner functions remain unchanged.

## Release gate

The onboarding view must remain disabled until:
- the complete SQL/RPC migration has been reviewed against the clean-install schema and grants;
- it has been executed in a disposable Supabase project;
- all relevant security and acceptance tests pass;
- the RPC contract and idempotency behavior are final;
- the full frontend is tested against that disposable project.

No production database changes, production app deployment, branch merge or customer release are authorized by this specification.


## Idempotency requirement

The RPC call must include p_request_key (UUID). The browser generates the key once per logical attempt using a cryptographically secure UUID generator and retains it for all retries while the outcome is uncertain. It must reuse the same key only with the same normalized payload. If the user changes shop details, the client must first resolve the prior attempt; it must not silently switch to a new key while the earlier result is unknown. The database returns the original business ID for same-user/same-key/same-payload retries and rejects payload mismatch. See docs/REUSABLE-KIT-ONBOARDING-IDEMPOTENCY-DESIGN.md.

Do not implement persistent browser storage of personal shop details or request keys without a separate privacy/storage review. A page reload with an unknown outcome should first re-fetch memberships and provide a safe resolution path rather than blindly generating a new key.


## Frontend implementation checkpoint — 2026-12-30

The customer-hosted branch now contains a guarded onboarding view:
- A successful membership query returning zero valid memberships shows the onboarding view while preserving the authenticated session.
- A membership-query error shows a recoverable access-check message and a Refresh access action; it is not treated as an empty membership result.
- The view includes shop name, optional phone/address, NGN and Africa/Lagos defaults, refresh and sign-out controls.
- The Create shop control remains disabled by the explicit `ENABLE_FIRST_SHOP_CREATION=false` feature flag.
- No onboarding RPC is called and no browser INSERT to tenant bootstrap tables was added.
- Existing members continue through the verified membership list, existing multi-shop picker and existing dashboard initialization.

This is UI groundwork only. The RPC, request-key ledger, migration, grants and disposable-project security tests remain unimplemented/unverified. The feature flag must remain false until the full release gate in this document passes. Do not infer that the form can create a shop, and do not merge or deploy this branch.
