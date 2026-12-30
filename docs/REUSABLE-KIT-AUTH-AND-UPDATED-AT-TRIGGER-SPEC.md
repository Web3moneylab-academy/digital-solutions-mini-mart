# Reusable Kit Auth and updated_at Trigger Specification

**Status:** Design specification only — not executable SQL.  
**Branch:** `product-kit-foundation`  
**Scope:** Fresh-install profile creation and automatic timestamp maintenance.  
**Safety:** Must be implemented and verified in a disposable Supabase project only.

## 1. Goals

The clean Kit installation must preserve two existing application behaviors:

1. A new Supabase Auth user receives one matching `public.profiles` row.
2. Updates to supported tables refresh `updated_at` automatically.

The trigger layer must not become an alternate authorization mechanism or a browser-callable RPC surface.

## 2. Auth profile creation

### Function contract

- Name: `public.handle_new_user()`
- Trigger: AFTER INSERT ON `auth.users`
- Row context: `NEW`
- Profile key: `NEW.id` only.
- Display-name source: a safe display-only metadata fallback, such as `raw_user_meta_data ->> 'display_name'`, then `full_name`, then `name`.
- Authorization: never derive roles, business membership, ownership, tenant IDs, or permissions from user metadata.
- Duplicate behavior: `INSERT ... ON CONFLICT (id) DO NOTHING` so profile creation is safe if a profile row already exists.
- Return: `NEW`.

### Security requirements

- Use SECURITY DEFINER only if required for the Auth trigger to insert into the protected public profile table under the intended grants/RLS model.
- If SECURITY DEFINER is used, owner must be a deliberate trusted role with only the required database access; document whether it bypasses RLS.
- Set an empty/fixed `search_path` and schema-qualify `public.profiles`, JSON operators/objects as applicable, and all other referenced objects.
- Revoke direct EXECUTE from PUBLIC, anon, and authenticated unless the actual trigger mechanism demonstrably requires a narrower grant. The function is trigger-only, not a public API.
- Do not expose the `private` schema or grant broad table privileges to make the trigger work.
- Never trust `raw_user_meta_data` for authorization. It is display-only.
- Do not log raw metadata or credentials.

### Signup acceptance tests

| ID | Scenario | Expected result |
|---|---|---|
| AUTH-01 | New Auth user with display_name metadata signs up. | Exactly one profile row with id equal to Auth user id. |
| AUTH-02 | New Auth user with only full_name metadata. | Profile is created with safe fallback display name. |
| AUTH-03 | New Auth user with no usable display metadata. | Profile is still created; full_name may remain null. |
| AUTH-04 | Duplicate profile row exists before trigger event. | Signup transaction does not create a duplicate or fail due to profile PK conflict. |
| AUTH-05 | Metadata contains role, owner, business_id, or permission claims. | No business membership, role, or authorization is created from metadata. |
| AUTH-06 | Profile insert is deliberately forced to fail in disposable environment. | Auth insert behavior is documented and atomic according to the chosen trigger design; no silent half-created user state. |
| AUTH-07 | Anonymous or authenticated browser attempts direct function invocation. | No direct RPC execution path. |
| AUTH-08 | Fresh signup after all migrations. | Trigger exists, fires once, and profile is immediately available under the intended RLS policy. |

## 3. updated_at function and trigger set

### Function contract

- Name: `public.set_updated_at()`
- Trigger timing: BEFORE UPDATE FOR EACH ROW.
- Behavior: assign `NEW.updated_at := pg_catalog.now()`; return `NEW`.
- Security mode: SECURITY INVOKER unless a disposable-project permission test proves a different mode is necessary.
- Search path: empty/fixed; use fully qualified built-ins where needed.
- Function should not accept arbitrary table names or caller-supplied SQL.

### Initial trigger targets

Based on the reconstructed production trigger inventory:

- `public.profiles`
- `public.businesses`
- `public.business_settings`
- `public.products`

Do not silently add additional tables. If a future table needs timestamp maintenance, add it explicitly with a migration and test.

### Timestamp acceptance tests

| ID | Scenario | Expected result |
|---|---|---|
| TS-01 | Update an existing profile. | updated_at advances. |
| TS-02 | Update business phone/address through the permitted path. | updated_at advances. |
| TS-03 | Update business settings through a future approved trusted path. | updated_at advances. |
| TS-04 | Update product through save_product. | updated_at advances. |
| TS-05 | Insert each table row. | Insert default timestamp is retained; update trigger does not run. |
| TS-06 | Attempt to set updated_at to an arbitrary old value in an UPDATE. | Trigger overwrites it with current database time. |
| TS-07 | Trigger function is invoked through a direct RPC attempt. | No public browser execution path. |
| TS-08 | Update an unrelated table without a declared trigger. | No unexpected timestamp side effect. |

For tests, compare timestamps with a tolerance appropriate to transaction timing; do not require two rapid updates to have strictly different wall-clock values if the database clock resolution/transaction semantics make equality possible.

## 4. Migration ordering and dependencies

Recommended order in the final clean-install migration sequence:

1. Create core tables and constraints, including `profiles`.
2. Create and secure the timestamp trigger function.
3. Attach updated_at triggers to the four approved tables.
4. Create the Auth profile trigger function under its reviewed owner/security mode.
5. Attach the AFTER INSERT trigger to `auth.users`.
6. Apply final table grants and RLS policies.
7. Create trusted business RPCs and their exact EXECUTE ACLs.
8. Run fresh signup, profile visibility, and timestamp regression tests.

The final order may change if the selected object owner/privilege model requires it. The dependency manifest must explain any change.

## 5. Ownership and privilege verification

Before approving executable SQL, record for both functions:

- Function owner and owner role attributes.
- SECURITY DEFINER / SECURITY INVOKER setting.
- `proconfig` and effective search_path.
- Full function body and schema-qualified dependencies.
- Explicit and effective EXECUTE privileges for PUBLIC, anon, authenticated, and service_role.
- Trigger owner and target table owner.
- RLS enabled/forced state on the target table.
- Whether the function owner has BYPASSRLS or owns the target table.
- Whether the function needs any grants beyond those required for its one operation.

Do not infer safety from the function name or from the fact that it is attached to a trigger. Test direct invocation and actual trigger execution separately.

## 6. Non-goals

- No user role assignment or business onboarding.
- No owner bootstrap.
- No direct profile INSERT/DELETE browser APIs.
- No business membership changes.
- No audit-log writes.
- No business deletion or Auth account offboarding behavior.
- No production trigger changes.

## 7. Release gate

This specification is complete only when:
- Trigger source and exact DDL are reviewed.
- Function owner/security/search_path/ACL are proven in a disposable project.
- Fresh Auth signup succeeds and creates exactly one profile.
- Display metadata cannot grant access or roles.
- Timestamp triggers work only on the declared tables.
- No trigger function is callable as an unintended public RPC.
- The migration sequence installs cleanly from an empty disposable project.

**Current state:** No trigger SQL has been authored or executed as part of this document. All tests remain pending.
