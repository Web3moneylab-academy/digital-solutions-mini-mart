# Backup Restore Hardening — Disposable Test Plan

Status: test plan only. No tests have been executed and no production changes have been made.
Companion SQL: `docs/sql/RESTORE-HARDENING-PROPOSAL.sql`.

## Required disposable environment

Use a separate disposable Supabase project with the current Mini-Mart schema, policies, roles, foreign keys and RPC grants. Do not point these tests at the production project. Seed two businesses (A and B), an owner for each, a manager and cashier for A, and separate products/sales/expenses in both businesses.

Run every case with real authenticated JWT contexts. Do not simulate authorization by passing user IDs in backup JSON.

## Acceptance cases

| ID | Caller / input | Expected result |
|---|---|---|
| R01 | Anonymous caller invokes restore | Rejected; no rows changed |
| R02 | Authenticated user with no membership in A invokes restore for A | Rejected; no rows changed |
| R03 | Cashier of A invokes restore for A | Rejected; no rows changed |
| R04 | Manager of A invokes restore for A | Rejected; no rows changed |
| R05 | Owner of A restores a valid backup for A | Succeeds |
| R06 | Owner of A supplies business_id for B | Rejected; no rows changed |
| R07 | Owner of A restores an item referencing a product belonging only to B | Rejected; no rows changed |
| R08 | Backup product ID already exists in B, while restoring into A | Rejected; no rows changed |
| R09 | Backup sale ID already exists in B, while restoring into A | Rejected; no rows changed |
| R10 | Backup expense ID already exists in B, while restoring into A | Rejected; no rows changed |
| R11 | Sale contains a non-object sale_items entry | Rejected; no rows changed |
| R12 | Sale has sale_items key with a non-array value | Rejected; no rows changed |
| R13 | Sale item product_id is malformed | Rejected; no rows changed |
| R14 | Backup arrays exceed documented row limits | Rejected; no rows changed |
| R15 | Valid backup references historical cashier/voider/expense recorder who still exists in auth.users but is no longer a member of A | Succeeds; historical IDs preserved |
| R16 | Backup references a nonexistent auth user in a staff foreign-key field | Rejected by FK; transaction leaves no partial rows |
| R17 | Run same backup twice | Second run adds no duplicate rows; returned counts accurately report rows added on that call |
| R18 | First run creates a sale but omits some child items; second run includes those missing items | Confirm intended policy: current proposal allows missing child items to be added to an existing same-business sale |
| R19 | Existing same-business product ID conflicts with another unique key (e.g. SKU/barcode) and backup sale item refers to the skipped product ID | Rejected by same-business product existence check if the referenced ID was not created |
| R20 | Inject a failure late in restore (e.g. invalid expense FK) | Entire function call rolls back; no partial products, sales or items remain |

## Post-test verification

After each rejected case, compare row counts and relevant IDs in both businesses. Confirm no row in B was changed by an A restore attempt.

After successful restore:
- Every restored product, sale, sale item and expense has `business_id = A`.
- Every non-null sale-item `product_id` resolves to a product in A.
- Every sale item resolves to a sale in A.
- Historical staff foreign keys resolve to existing auth users; active membership is not required for historical references.
- Restore return counts equal the number of rows actually inserted by that invocation.
- Repeated restore has the documented idempotent behavior.

After replacing the function in the disposable project, inspect `pg_get_functiondef`, owner, `prosecdef`, `proconfig` and `proacl`. Confirm it remains owned by the intended trusted role, SECURITY DEFINER, has an empty search_path, and is executable only by authenticated callers (plus the required database owner). Run Supabase security advisors.

## Release gate

Do not deploy to production until:
1. All cases pass in the disposable environment.
2. The idempotency policy is accepted and documented.
3. The SQL has been reviewed against the exact production schema and grants.
4. A rollback plan and verified backup exist.
5. The user explicitly approves the production change.

The current production function remains unchanged.
