# Permission review matrix for Mini-Mart reusable installations

**Status: proposed acceptance matrix. No permissions are approved by this document.**

This matrix translates the trusted-role architecture into reviewable permission
questions. Final expected values must be reconciled against the approved
application contract and evidence from the disposable environment.

| Principal | Schema access | Tenant tables | Sequences | Trusted gateways | Private implementations |
|---|---|---|---|---|---|
| PUBLIC | No unintended CREATE/USAGE | No unintended direct privileges | No unintended privileges | No unintended EXECUTE | No EXECUTE |
| anon | Only explicitly required access | No business-data access unless explicitly required | No direct access unless required | Only intentionally public operations | No EXECUTE |
| authenticated | Required USAGE; no CREATE | Narrow application privileges constrained by RLS | Only required sequence privileges | Only approved user-facing gateways | No direct EXECUTE |
| service_role | Separate server-side policy; review bypass implications | Server-side access only as required | As required by server operations | As required | No browser exposure |
| mini_mart_function_owner | Minimum required USAGE; no unnecessary CREATE after installation | No tenant-table ownership; no broad grants | No broad sequence grants | Owns only explicitly assigned trusted gateways | Owns only approved implementation functions |
| postgres / installer | Installation authority only during controlled migration | Ownership and grant decisions recorded | Ownership and grant decisions recorded | Must not become accidental long-term owner | Must not become accidental long-term owner |

## Required review questions

For every principal, record exact expected privileges and explain exceptions.

1. Which objects are exposed through the Supabase Data API?
2. Which tables require direct authenticated access, and which are gateway-only?
3. Which sequences are used by identity/serial columns?
4. Which routines are public gateways and which are private implementations?
5. Which routines intentionally allow PUBLIC execution, if any?
6. Which permissions are needed during installation but removed afterward?
7. Which role creates each object, and which role owns it after installation?
8. Are any grants inherited through membership rather than granted directly?
9. Are any column-level grants present?
10. Are default ACL rules global or schema-specific, and which creating role owns them?

## Evidence required before approval

- Version 2 raw ACL and membership snapshot.
- Effective privilege matrix for each required principal.
- Function and relation ownership inventory.
- Default ACL inventory by creating role and schema.
- Supabase Data API exposure review.
- Runtime RLS tests under actual anon/authenticated JWT contexts.
- Confirmation platform-managed roles and schemas were not modified.

A phrase such as "No unintended" is not an exact expected grant list. An
approved manifest must enumerate privileges and deliberate exceptions.

## Safety boundary

This matrix authorizes no SQL execution, role changes, grants, revokes,
ownership transfers, default-privilege changes, production work, merge,
deployment or release.
