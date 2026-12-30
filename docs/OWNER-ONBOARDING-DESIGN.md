# First-Owner Onboarding — Architecture Specification

Status: design specification only. Not an executable migration and not yet customer-ready.

## Goal

A customer can create the first shop in a fresh, customer-owned Supabase project. The first authenticated account becomes the owner of that newly created business. The browser never supplies a trusted business ID and never receives a service-role credential.

## Trust boundaries

- Supabase Auth establishes the caller identity. The server obtains the caller from `auth.uid()`; it does not trust a user ID supplied in request JSON.
- The browser may submit business profile fields (for example shop name and contact details), but cannot choose the new business UUID, owner user ID, role, subscription entitlement, or existing tenant.
- A server-side database function performs the business and membership writes in one transaction.
- The function is executable only by authenticated users and rejects anonymous calls.
- The function cannot be used to add an owner to an existing business or to change an existing member's role.
- The public client uses only the project's publishable/anon key. Service-role keys remain server-side and are not required for the database onboarding function.

## Proposed flow

1. Customer creates a new Supabase project under their own account and applies the reviewed kit migrations.
2. Customer registers through Supabase Auth. Email verification should be enabled for production deployments.
3. After sign-in, the app queries `business_members` for rows belonging to `auth.uid()`. It does not query using a hard-coded business ID.
4. If one or more memberships exist, normal membership selection runs and onboarding is not offered as a way to claim another business.
5. If no membership exists, the app displays a first-shop setup form.
6. The app calls a narrowly scoped onboarding RPC with validated business profile fields.
7. The RPC derives the user ID from `auth.uid()`, verifies the user is authenticated, confirms the caller has no existing owner bootstrap membership under the kit's bootstrap policy, creates a new business UUID, inserts the business, and inserts the caller's owner membership atomically.
8. The app reloads memberships from the database and proceeds only when the new membership is returned by the normal RLS-protected query.
9. The app loads the business profile through the authorized membership relationship.

## RPC contract (proposed)

Function name: `public.create_first_business(p_name text, p_phone text default null, p_address text default null)`

Return: the newly created business UUID and display name, or a structured error.

The final implementation must:
- Be `SECURITY DEFINER` only if required for the initial insert path, with a fixed safe `search_path`.
- Use `auth.uid()` as the sole source of the owner identity.
- Reject `auth.uid() IS NULL`.
- Validate and normalize the business name and enforce reasonable length limits.
- Generate the business ID on the server using `gen_random_uuid()`.
- Insert the business row and owner membership in the same transaction.
- Never accept a business ID, user ID, role, or plan from the client.
- Enforce one-time bootstrap rules without relying on a client-side check.
- Be revoked from `PUBLIC` and `anon`, and granted only to `authenticated`.
- Avoid exposing internal SQL errors or other tenant data in returned messages.
- Be idempotent or safely reject retries without creating duplicate businesses.
- Be tested against concurrent requests to prevent duplicate first-owner creation.

## Bootstrap policy decision

For the initial kit edition, the simplest safe policy is: one owner account creates one business in its fresh installation. If the owner needs multiple shops later, that should be an explicit owner-authorized “create another business” feature with separate checks—not a loophole in first-owner onboarding.

For a hosted multi-tenant edition, the bootstrap rule must instead be tied to a server-verified purchase/invitation or provisioning token. Never allow any authenticated user to claim an arbitrary existing tenant.

## Database prerequisites to verify before writing SQL

The current production schema has not yet been exported as a clean, complete migration set. Before implementation, inspect and document:
- Exact columns, defaults, constraints and foreign keys for `businesses`, `business_members` and `profiles`.
- Existing `handle_new_user()` trigger behavior and profile creation assumptions.
- `private.can_bootstrap_owner(uuid)` definition and grants.
- Existing RLS policies for business creation and membership insertion.
- All function EXECUTE grants and function search paths.
- Whether business creation triggers create settings or other dependent rows.

Do not copy production-only IDs, data, secrets, scheduled jobs, or the fixed-tenant backup function into the kit.

## Required acceptance tests

Use a disposable isolated Supabase project with two test users and two businesses. Do not run these tests in the live Mini-Mart project.

- Anonymous caller cannot create a business.
- Authenticated user can create the first business and receives exactly one owner membership.
- Client-supplied user ID, business ID, role, or plan fields are ignored/rejected because they are not part of the RPC contract.
- A user with an existing membership cannot use first-owner onboarding to claim another business.
- Two simultaneous first-owner calls do not create duplicate businesses.
- A second user cannot read or modify the first user's business or records.
- A user cannot insert an owner membership into an existing business through direct table access.
- A revoked/non-member user loses access after membership removal.
- The new owner can complete normal sign-in, load the shop, and perform owner-authorized operations.

## Release gates

This design is not a release approval. Implementation must wait until the exact schema, trigger, RLS and grants have been reviewed from a clean customer-like environment. Then create a repeatable migration, add automated negative tests, and review the diff before any deployment.


## Findings from the read-only production schema inspection

The production schema was inspected to inform this design; no database writes were made.

- `businesses` has: `id` (generated UUID), `name`, `currency_code`, `currency_symbol`, `timezone`, `created_by`, timestamps, optional `phone` and `address`.
- `business_members` has: generated `id`, `business_id`, `user_id`, `role` constrained to owner/manager/cashier, `created_at`, optional `display_name`.
- `profiles` is keyed to `auth.users.id`; the existing `handle_new_user()` trigger inserts a profile and derives its display name from user metadata. This is profile presentation data only and must never become an authorization source.
- Existing RLS includes a self-created business policy requiring `created_by = auth.uid()`, and an owner-bootstrap membership policy requiring the new membership's `user_id = auth.uid()`, `role = 'owner'`, and `private.can_bootstrap_owner(business_id)`.
- `private.can_bootstrap_owner(uuid)` is currently a SECURITY DEFINER SQL function with an empty search path. It returns true when the business exists and its `created_by` equals `auth.uid()`.
- The existing Auth trigger `on_auth_user_created` calls `public.handle_new_user()`, also SECURITY DEFINER with an empty search path.

### Consequences for implementation

The current RLS model appears to support a direct, atomic business-plus-owner-membership insert for a signed-in user, subject to the exact grants and all policies. Therefore, do not automatically introduce another SECURITY DEFINER onboarding endpoint. Prefer a narrowly scoped SECURITY INVOKER RPC (or direct RLS-protected inserts if the final client flow can keep them atomic) and preserve RLS as the authorization boundary. If a privileged function is proven necessary, isolate it in a non-exposed schema, pin its search path, derive identity from `auth.uid()`, and explicitly revoke default PUBLIC/anon execution before granting only the intended role.

Before final SQL is written, inspect the complete table grants, all constraints/indexes, the remaining policies, and the exact definition/grants of `private.has_business_role`. Verify whether a transaction-safe RPC can insert both rows with the current RLS policies. Also verify whether business creation automatically needs a matching `business_settings` row.

### Supabase Data API exposure note

Supabase's 2026 changelog states that new public-schema tables are no longer automatically exposed to the Data API by default on new projects, and the change is enforced across projects from 30 October 2026. The installer must explicitly verify Data API exposure and grants for every table the browser needs; do not assume that a public-schema table is automatically reachable. RLS and SQL grants remain separate controls.
