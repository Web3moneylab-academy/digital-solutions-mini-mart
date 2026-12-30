# Reusable Kit Disposable-Environment Test Execution and Evidence Checklist

**Status:** Preparation checklist — no tests executed.  
**Applies to:** `product-kit-foundation` trusted business RPC test matrix.  
**Environment:** A dedicated disposable Supabase project only.  
**Production protection:** The live Mini-Mart project is out of scope and must not be used as a test target.

## 1. Environment readiness gate

Complete every item before applying migrations or running tests.

- [ ] A separate disposable Supabase project has been created specifically for Kit testing.
- [ ] The project is not the production project `aduhbunvufcrzoqcltgg`.
- [ ] Project reference, region, creation date, owner, and intended deletion date are recorded in a restricted test log.
- [ ] No production users, customer records, API keys, secrets, backup objects, or live payment credentials have been copied into the test project.
- [ ] Test Auth users use controlled test email addresses and unique passwords; no real customer accounts are used.
- [ ] Test project billing/usage limits and any expiry/deletion plan are understood.
- [ ] Only the minimum required team members have project access.
- [ ] Browser and server secrets are stored in approved secret storage and are not committed to Git.
- [ ] The Git branch and exact commit under test are recorded.
- [ ] The schema/migration bundle has been reviewed for the actual disposable project's migration role, object ownership, default privileges, and Supabase platform compatibility.
- [ ] A fresh schema snapshot and migration history are captured before testing.

**Stop condition:** If a separate disposable project is unavailable, do not run migrations, failure injection, concurrency tests, or destructive tests against production. Continue only with static review and documentation.

## 2. Build and deployment record

Record the following for each test run:

| Field | Value to record |
|---|---|
| Test run ID | Unique run identifier |
| Date/time | UTC timestamp and local WAT timestamp |
| Repository | `Web3moneylab-academy/digital-solutions-mini-mart` |
| Branch | `product-kit-foundation` |
| Commit SHA | Exact commit tested |
| Supabase project ref | Disposable project reference only |
| Migration set | Ordered migration filenames and checksums |
| Frontend build | Exact commit/build identifier |
| Test operator | Authorized operator |
| Environment reset | Fresh / reused, with reset procedure |
| Result | Pass / fail / blocked |
| Evidence location | Restricted evidence folder or issue reference |

- [ ] Confirm the frontend points only to the disposable Supabase URL and public anon key.
- [ ] Confirm no service-role key or privileged secret is bundled in browser assets.
- [ ] Inspect built assets and repository history for accidental secrets before publishing test artifacts.
- [ ] Confirm the expected database schema, functions, triggers, RLS policies, grants, and default privileges match the reviewed migration set.
- [ ] Confirm the private schema is not exposed through the public API.
- [ ] Confirm function owners and SECURITY DEFINER search_path settings match the security design.
- [ ] Confirm all expected triggers exist and execute under the intended ownership model.

## 3. Test identity and tenant setup

Create test identities only in the disposable project.

| Identity | Membership setup | Intended purpose |
|---|---|---|
| User X | No business membership | Unrelated authenticated-user negative tests |
| User C | Cashier in Tenant A | Checkout allowed; privileged product/void operations denied |
| User M | Manager in Tenant A | Product management, archive, checkout, void |
| User O | Owner in Tenant A | Full permitted Tenant A business operations |
| User B | Owner or manager in Tenant B | Cross-tenant isolation tests |
| Anonymous | No authenticated session | Unauthenticated denial tests |

- [ ] Create Tenant A and Tenant B through the supported onboarding path.
- [ ] Confirm each shop has exactly one expected owner membership and settings row.
- [ ] Create representative products in both tenants, including active, archived, low-stock, and zero-stock fixtures where valid.
- [ ] Record initial product stock, prices, memberships, and relevant row IDs.
- [ ] Confirm all IDs are test-only and do not match production identifiers.
- [ ] Verify each role's baseline access before testing mutations.
- [ ] Verify membership removal and role downgrade can be exercised safely.

## 4. Evidence capture protocol

For each test case in `REUSABLE-KIT-TRUSTED-BUSINESS-RPC-TEST-MATRIX.md`:

- [ ] Record the test ID exactly (for example, CO-18).
- [ ] Record actor identity and current tenant role.
- [ ] Record request payload with tokens, secrets, and personal data removed.
- [ ] Record the expected outcome before running the test.
- [ ] Capture the RPC response and SQLSTATE/error class where available.
- [ ] Capture before/after row snapshots for affected tables.
- [ ] Capture relevant audit and stock movement rows.
- [ ] Record elapsed time for concurrency tests.
- [ ] Mark PASS, FAIL, or BLOCKED; include a concise reason.
- [ ] Link evidence using a stable restricted reference.
- [ ] Record any unexpected side effect, even if the RPC response appears correct.

Do not store access tokens, passwords, service-role keys, secret headers, or full connection strings in evidence.

### Evidence record template

| Field | Entry |
|---|---|
| Test ID | |
| Actor / role | |
| Tenant | |
| Preconditions | |
| Redacted request | |
| Expected result | |
| Actual result | |
| Before/after evidence | |
| SQLSTATE / error class | |
| Audit / stock movement evidence | |
| Result | PASS / FAIL / BLOCKED |
| Notes / defect reference | |

## 5. Execution order

Run in this order to isolate foundational problems before business-flow tests.

1. [ ] Environment and migration readiness.
2. [ ] Effective grants, schema exposure, function owner, SECURITY DEFINER, and search_path checks (ACL-01 to ACL-08).
3. [ ] Tenant and role baseline checks.
4. [ ] `create_business_with_owner` positive, negative, replay, and concurrency cases (BO-01 to BO-15).
5. [ ] `save_product` validation and tenant checks (SP-01 to SP-15).
6. [ ] `archive_product` authorization and idempotency checks (AP-01 to AP-10).
7. [ ] `checkout_sale` functional, validation, atomicity, and concurrency checks (CO-01 to CO-22).
8. [ ] `void_sale` authorization, atomicity, and concurrency checks (VS-01 to VS-12).
9. [ ] Full cross-tenant and role regression suite.
10. [ ] Fresh-install repeatability test from an empty disposable database.
11. [ ] Final security and release review.

Do not proceed to business-flow testing if ACL, function ownership, schema exposure, or tenant isolation prerequisites fail.

## 6. Controlled failure injection

Failure injection is allowed only in the disposable project.

- [ ] Document the exact temporary test trigger/function and the write boundary it targets.
- [ ] Confirm the injection cannot be reached from production credentials or production URLs.
- [ ] Run one failure scenario at a time.
- [ ] Verify all rows touched by the RPC roll back.
- [ ] Remove the temporary trigger/function immediately after the test.
- [ ] Verify the temporary object is absent after cleanup.
- [ ] Re-run a normal happy-path case after cleanup.
- [ ] Preserve only redacted evidence of the failure and rollback.

Never add failure-injection code to the release migration set.

## 7. Concurrency test controls

- [ ] Use independent authenticated sessions and independent database connections.
- [ ] Synchronize requests so they genuinely overlap.
- [ ] Record initial stock and all requested quantities.
- [ ] Repeat each critical concurrency case enough times to detect intermittent behavior.
- [ ] Check committed sales, sale_items, stock movements, final stock, and audit rows.
- [ ] Check for deadlocks, serialization failures, lock timeouts, and unexpected retries.
- [ ] Confirm the final state is correct even when one concurrent transaction fails.
- [ ] Verify there are no negative stock quantities or duplicate receipt numbers.
- [ ] Verify concurrent voids restore stock once only.
- [ ] Verify concurrent onboarding with the same key creates one logical shop.

If a test harness cannot create genuine concurrent sessions, mark the case BLOCKED rather than treating sequential calls as a concurrency test.

## 8. Defect handling and retest

For each failure:

- [ ] Create a defect record with test ID, commit SHA, migration version, and redacted evidence.
- [ ] Classify severity: release blocker, high, medium, or low.
- [ ] State the security/business impact and affected tenant boundary.
- [ ] Do not patch production as a test workaround.
- [ ] Make code or migration corrections on the product branch only.
- [ ] Review the fix and update the relevant design/test documents.
- [ ] Reset the disposable environment when required to avoid contaminated state.
- [ ] Re-run the failed test and its related regression cases.
- [ ] Record the fixing commit and retest evidence.

Any cross-tenant access, privilege escalation, unauthorized mutation, overselling, partial transaction, duplicate stock restoration, or exposed privileged secret is a release blocker.

## 9. Release evidence package

Before a Kit v1 release candidate can be considered:

- [ ] Completed RPC test matrix with every case marked.
- [ ] Effective privilege/ACL report, including default privileges.
- [ ] Tenant isolation and role regression evidence.
- [ ] Failure-injection rollback evidence.
- [ ] Checkout and void concurrency evidence.
- [ ] Onboarding idempotency/concurrency evidence.
- [ ] Fresh-install migration log and schema snapshot.
- [ ] Frontend configuration/security inspection.
- [ ] List of known limitations and unresolved defects.
- [ ] Confirmation backup/restore and self-service business deletion remain excluded from v1.
- [ ] Independent review of critical security findings.
- [ ] Explicit release approval recorded separately.

A test pass is not permission to merge to `main`, deploy, publish, or alter production. Those actions require separate explicit approval.

## 10. Cleanup and project disposal

- [ ] Disable test-only accounts and revoke their sessions.
- [ ] Remove test-only triggers, functions, buckets, scheduled jobs, and temporary secrets.
- [ ] Export only sanitized evidence required for the release record.
- [ ] Confirm no production integrations, webhooks, or email recipients were configured accidentally.
- [ ] Confirm the disposable project contains no real customer data.
- [ ] Delete the disposable project only after evidence retention and owner approval.
- [ ] Record the final cleanup date and project disposition.

## 11. Current status

At the time this checklist was added:

- The test matrix is a design artifact only.
- No disposable test project is confirmed available.
- No test case is marked passed.
- No Kit migration has been applied to production.
- No production data, permissions, RPCs, backups, cron jobs, or Edge Functions have been changed.
- The product branch has not been merged into `main`.

**Next execution prerequisite:** Obtain an explicitly approved, separate disposable Supabase project. Until then, proceed with static source review and migration hardening only.
