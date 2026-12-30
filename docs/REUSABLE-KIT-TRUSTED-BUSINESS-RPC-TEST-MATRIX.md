# Reusable Kit Trusted Business RPC Test Matrix

**Status:** Test design only — not executed.  
**Target:** Disposable Supabase project created from the clean-install Kit schema.  
**Release gate:** All required cases pass before a customer-facing Kit release.  
**Production safety:** Never run destructive, concurrency, failure-injection, or migration tests against the live Mini-Mart project.

## 1. Scope and test principles

This matrix covers the trusted business RPCs:

- `save_product`
- `archive_product`
- `checkout_sale`
- `void_sale`
- `create_business_with_owner`

It also covers effective function privileges, tenant boundaries, atomicity, audit evidence, and replay/concurrency behavior.

Use two disposable tenants (A and B) and separate authenticated identities:

| Identity | Tenant A | Tenant B | Expected role |
|---|---|---|---|
| Unauthenticated | — | — | anon |
| User X | none | none | unrelated authenticated user |
| User C | member | none | cashier |
| User M | member | none | manager |
| User O | owner | none | owner |
| User B | none | member | tenant B owner or manager |

Keep the user identities distinct. For cross-tenant checks, authenticate as a valid Tenant A member while supplying Tenant B identifiers. Never rely on a client-supplied role, user ID, or owner ID as authorization evidence.

## 2. Preconditions and test harness

1. Provision a disposable Supabase project and apply the reviewed clean-install schema/migrations there only.
2. Seed tenants A and B, memberships, settings, and products through supported setup paths.
3. Use real authenticated JWTs for each role. Also test requests with no JWT.
4. Capture before/after snapshots of products, sales, sale_items, stock_movements, audit_logs, businesses, business_members, and business_settings as relevant.
5. Record SQLSTATE/error class, returned payload, affected-row counts, and audit entries. Avoid asserting unstable error message wording.
6. Provide controlled failure injection only in the disposable environment (for example, a test-only trigger that raises at a chosen write boundary); remove it after each test.
7. Run concurrency tests with independent database sessions, not sequential calls in one transaction.

**Pass rule:** unauthorized requests make no data changes; rejected operations are atomic; successful operations affect only the requested tenant and produce the documented audit evidence.

## 3. Function privilege and direct-access gate

| ID | Test | Expected result |
|---|---|---|
| ACL-01 | Inspect effective EXECUTE privileges for anon on every public RPC wrapper. | No EXECUTE for anon unless explicitly justified and documented; current design expects none. |
| ACL-02 | Inspect effective EXECUTE privileges for PUBLIC on wrappers and private implementations. | No unintended PUBLIC EXECUTE. |
| ACL-03 | Inspect effective EXECUTE privileges for authenticated on public wrappers. | Only intended wrappers executable. |
| ACL-04 | Attempt direct execution of private implementation functions as authenticated. | Denied; browser clients use public wrappers only. |
| ACL-05 | Attempt execution of each wrapper with no JWT. | Denied before any mutation. |
| ACL-06 | Verify `private` schema is not exposed through PostgREST and authenticated has no unnecessary schema access. | Private implementation surface is not directly exposed. |
| ACL-07 | Inspect function owner, SECURITY DEFINER/INVOKER mode, fixed search_path, and referenced objects. | Matches reviewed design; SECURITY DEFINER owners and search_path are deliberate and safe. |
| ACL-08 | Inspect default privileges for the actual migration/object-creation roles. | Future tables, sequences, and functions do not inherit broad browser privileges. |

Check both explicit ACL entries and effective privileges (including inherited role grants). A missing explicit grant does not prove the effective privilege is absent.

## 4. save_product

Expected policy: owner and manager can create/edit; cashier and unrelated users cannot. Tenant context and role must be derived/validated server-side. The first release requires selling_price > 0.

| ID | Scenario | Expected result |
|---|---|---|
| SP-01 | Owner creates a valid product in Tenant A. | Success; correct business_id; expected audit and stock-movement behavior. |
| SP-02 | Manager creates a valid product in Tenant A. | Success with same tenant constraints. |
| SP-03 | Cashier attempts create. | Denied; no product, movement, or audit mutation. |
| SP-04 | Unrelated authenticated user attempts create. | Denied; no mutation. |
| SP-05 | Tenant A manager edits a Tenant B product by ID while passing Tenant A business ID. | Denied/not found; Tenant B row unchanged. |
| SP-06 | Tenant B member attempts edit of Tenant A product. | Denied; Tenant A row unchanged. |
| SP-07 | selling_price is zero, negative, null, malformed, NaN, or infinite. | Rejected; no mutation. |
| SP-08 | cost_price, stock_qty, or low_stock_threshold is negative, null where prohibited, malformed, NaN, or infinite. | Rejected; no mutation. |
| SP-09 | Fractional stock/threshold where UI and schema require whole numbers. | Rejected consistently with documented Kit rules. |
| SP-10 | Empty/whitespace name; overlong name; invalid optional IDs. | Rejected with no partial writes. |
| SP-11 | Duplicate SKU or barcode within Tenant A. | Rejected by tenant-scoped uniqueness; existing row unchanged. |
| SP-12 | Same SKU/barcode in Tenant B. | Allowed if uniqueness is tenant-scoped. |
| SP-13 | Edit a product belonging to Tenant A with a valid Tenant A owner/manager. | Only intended fields change; business_id and protected identity fields cannot be reassigned. |
| SP-14 | Force audit or stock-movement write to fail after product write begins. | Entire operation rolls back. |
| SP-15 | Repeat an identical create request. | Behavior is deterministic; no accidental duplicate unless create semantics explicitly permit it. |

Verify database-derived values and all numeric validation in the trusted function, not only in the UI.

## 5. archive_product

Expected policy: owner/manager only; product must belong to supplied tenant; archive is a soft change to `is_active=false`; operation is idempotent and audited.

| ID | Scenario | Expected result |
|---|---|---|
| AP-01 | Owner archives active Tenant A product. | Success; only is_active changes to false; one appropriate audit event. |
| AP-02 | Manager archives active Tenant A product. | Success with same constraints. |
| AP-03 | Cashier attempts archive. | Denied; no mutation. |
| AP-04 | Unrelated authenticated user attempts archive. | Denied; no mutation. |
| AP-05 | Tenant A manager supplies Tenant B product ID. | Denied/not found; Tenant B row unchanged. |
| AP-06 | Archive already archived product. | Idempotent documented outcome; no duplicate side effects/audit spam. |
| AP-07 | Unknown product ID or mismatched business ID. | Safe failure; no mutation. |
| AP-08 | Two authorized sessions archive the same product concurrently. | No inconsistent state; audit semantics remain deterministic. |
| AP-09 | Force audit write to fail. | Product remains active because operation rolls back. |
| AP-10 | Verify archived product is excluded from active product selection and cannot be sold. | UI/query and checkout behavior agree; no archived item can be newly checked out. |

## 6. checkout_sale

Expected policy: owner, manager, and cashier may checkout within their tenant. The database is authoritative for product price/cost and stock. Duplicate line items are aggregated before stock validation; product locks are deterministic; all writes are atomic; overselling is prevented.

| ID | Scenario | Expected result |
|---|---|---|
| CO-01 | Owner checks out valid in-stock Tenant A products using cash. | One completed sale, correct items/totals, stock decremented, movements/audit recorded. |
| CO-02 | Manager checks out using POS. | Success; payment method stored as `pos`. |
| CO-03 | Cashier checks out using transfer. | Success; cashier identity comes from auth context. |
| CO-04 | Authorized cashier checks out using `other`. | Success; accepted consistently by schema, RPC, and UI. |
| CO-05 | Unrelated user or anon checks out. | Denied; no mutation. |
| CO-06 | Tenant A cashier supplies Tenant B product ID. | Rejected; no cross-tenant sale or stock change. |
| CO-07 | Product ID missing, malformed, null, or unknown. | Rejected; no mutation. |
| CO-08 | Items JSON is null, not an array, empty, or contains null/malformed elements. | Rejected safely; no mutation. |
| CO-09 | Quantity is zero, negative, null, nonnumeric, NaN, or infinite. | Rejected; no mutation. |
| CO-10 | Duplicate product appears in multiple input lines. | Quantities are aggregated before stock validation; exactly one correct stock decrement per aggregate. |
| CO-11 | Duplicate lines individually appear affordable but aggregate quantity exceeds stock. | Entire checkout rejected; no partial sale or stock movement. |
| CO-12 | Product has insufficient stock. | Rejected; no sale, items, stock change, or audit success event. |
| CO-13 | Client submits altered unit price/cost/line total. | Client values ignored or rejected; server derives authoritative values. |
| CO-14 | Client submits a product from another tenant alongside valid local products. | Entire request rejected atomically. |
| CO-15 | Invalid payment method. | Rejected; no mutation. |
| CO-16 | Invalid amount_paid/discount/derived totals, including negative or non-finite values. | Rejected according to documented checkout contract. |
| CO-17 | Force sale_item, stock movement, or audit insert to fail after sale creation. | Entire transaction rolls back, including sale and stock changes. |
| CO-18 | Two concurrent checkouts compete for the last units of the same product. | At most available stock is sold; no negative stock or oversell. |
| CO-19 | Two concurrent checkouts contain overlapping products in opposite input order. | Deterministic lock ordering prevents avoidable deadlocks; transactions complete or fail safely. |
| CO-20 | Two sessions checkout the same product with sufficient combined stock. | Both succeed only if total demand is within stock; final stock is exact. |
| CO-21 | Retry after client timeout when first transaction may have committed. | No duplicate charge/sale if idempotency is part of the final API contract; otherwise document this as a release blocker and add a request key. |
| CO-22 | Verify receipt number uniqueness under concurrent checkout. | No duplicate tenant receipt number; collision is retried or safely rejected. |

For CO-18 through CO-20, assert final stock equals initial stock minus the sum of committed quantities. Never infer correctness from the response alone.

## 7. void_sale

Expected policy: owner/manager only; reason length at least three characters; sale must be completed and belong to the caller's tenant; stock restoration occurs exactly once; movements and audit are atomic.

| ID | Scenario | Expected result |
|---|---|---|
| VS-01 | Owner voids completed Tenant A sale with valid reason. | Sale marked voided; stock restored once; movement and audit recorded. |
| VS-02 | Manager voids completed Tenant A sale. | Same successful behavior. |
| VS-03 | Cashier attempts void. | Denied; no mutation. |
| VS-04 | Unrelated user attempts void. | Denied; no mutation. |
| VS-05 | Tenant A manager supplies Tenant B sale ID. | Denied/not found; Tenant B unchanged. |
| VS-06 | Reason null, empty, whitespace, or fewer than three characters. | Rejected; sale and stock unchanged. |
| VS-07 | Unknown sale ID. | Safe failure; no mutation. |
| VS-08 | Sale is already voided. | Rejected or documented idempotent response; stock is not restored again. |
| VS-09 | Sale is not completed. | Rejected; no stock restoration. |
| VS-10 | Two managers concurrently void the same sale. | Exactly one effective void and one stock restoration. |
| VS-11 | Force stock movement or audit write to fail. | Entire void rolls back; sale remains completed and stock unchanged. |
| VS-12 | Sale contains a deleted product reference (nullable product_id). | Void follows documented policy without corrupting stock or failing unrelated line restoration. |

## 8. create_business_with_owner

Expected policy: authenticated user creates a shop for themselves; server derives user ID; each user may create multiple shops with distinct request keys; request-key replay is idempotent; same key with different payload is rejected; creation is atomic.

| ID | Scenario | Expected result |
|---|---|---|
| BO-01 | Authenticated user creates first shop with valid payload and fresh key. | Business, owner membership, settings, audit, and completed request ledger created atomically. |
| BO-02 | Same user creates a second shop with a different key. | Second distinct shop created; first remains unchanged. |
| BO-03 | Same user replays same key and same payload. | Returns/references original result; no duplicate business, membership, settings, or audit side effects. |
| BO-04 | Same user reuses key with changed shop name/currency/timezone/contact. | Rejected as idempotency-key payload mismatch. |
| BO-05 | Different authenticated user uses same request key. | Independent namespace; no access to first user's request/result. |
| BO-06 | Unauthenticated request. | Denied; no ledger or business row created. |
| BO-07 | Client attempts to pass another user as owner/creator. | Ignored or rejected; owner identity always derived from auth.uid(). |
| BO-08 | Invalid/blank shop name. | Rejected; no partial rows. |
| BO-09 | Unsupported currency code/symbol or invalid timezone. | Rejected according to allowlist/validation contract. |
| BO-10 | Invalid phone/address values or overlong payload fields. | Rejected safely; no partial rows. |
| BO-11 | Force membership, settings, or audit insert to fail after business creation begins. | Entire transaction rolls back, including request ledger state as designed. |
| BO-12 | Two concurrent calls from same user with same key and same payload. | One logical shop only; both calls resolve consistently to the same result or one safely retries. |
| BO-13 | Two concurrent calls from same user with different keys. | Two independent shops created without cross-contamination. |
| BO-14 | User attempts to read or mutate another user's onboarding request ledger. | Denied; ledger is not browser-readable/writable. |
| BO-15 | Verify newly created owner can access only their new shop and cannot access Tenant A/B data. | Tenant isolation holds immediately after onboarding. |

## 9. Cross-tenant and role regression suite

Run the following against every RPC, not only the cases listed above:

- Tenant A cashier/manager/owner attempts to use Tenant B business IDs, product IDs, sale IDs, and request-ledger IDs.
- Tenant B user attempts to access Tenant A resources.
- User removed from a tenant attempts the same RPC after membership revocation.
- Role downgraded from owner/manager to cashier attempts a privileged RPC using a previously valid session.
- Client supplies forged `user_id`, `created_by`, `cashier_id`, `voided_by`, or role metadata.
- Verify authorization is evaluated from current database membership and authenticated identity, not stale browser state or user-editable metadata.

Every denied attempt must leave business data and audit records unchanged, except for any separately specified security-event logging mechanism.

## 10. Release acceptance criteria

The Kit is not ready for release until:

1. Every required test passes on a disposable project.
2. No anon/PUBLIC or direct private-function execution path exists unintentionally.
3. Effective table, sequence, schema, and function privileges are least-privilege, including future-object default ACLs.
4. Cross-tenant tests prove zero read/write leakage.
5. Failure injection proves atomic rollback for each multi-write RPC.
6. Checkout concurrency proves no oversell, negative stock, duplicate receipt, or partial sale.
7. Onboarding replay/concurrency proves idempotency and no duplicate shop resources.
8. Archive and void operations are correctly authorized, auditable, and idempotent.
9. Trigger/function ownership and SECURITY DEFINER search_path are reviewed on the actual clean-install role configuration.
10. Test evidence, migration version, schema snapshot, and unresolved exceptions are recorded.

## 11. Explicit exclusions and safety boundary

- This document is a test plan, not SQL to execute.
- Do not run this matrix against the live Mini-Mart production project.
- Do not alter production tables, RLS, ACLs, RPCs, Auth users, backups, cron jobs, or Edge Functions as part of these tests.
- Do not merge `product-kit-foundation` into `main`, deploy, or publish the Kit based only on this document.
- Backup/restore and business deletion remain outside Kit v1 scope as previously approved.
- If a disposable project is not available, keep the matrix as a release-preparation artifact and do not substitute production for staging.


---

## 12. Binding additional release-blocker tests — 2026-12-30

These cases supplement the existing matrix and supersede any implication that checkout retry safety is optional.

### Checkout idempotency (mandatory)

| ID | Scenario | Expected result |
|---|---|---|
| CO-23 | Two concurrent requests from the same actor/business use the same idempotency key and same normalized payload. | Exactly one logical sale; both calls resolve to the same sale result; one stock decrement, one set of movements and one audit event. |
| CO-24 | Same actor/business/key is reused with a different normalized payload. | Conflict; original sale and all related rows remain unchanged. |
| CO-25 | First checkout commits but response is deliberately lost; client retries with same key and payload. | Original result is replayed; no second sale or stock decrement. |
| CO-26 | Failure is injected between idempotency reservation and sale completion. | Transaction rolls back consistently; retry can safely proceed and no false completed key remains. |
| CO-27 | Different actors or different businesses use the same opaque key. | Keys are isolated by actor and business; no cross-actor or cross-tenant result disclosure. |
| CO-28 | Key is malformed, blank, oversized or missing. | Rejected according to the final API contract; no sale mutation. |

### Cross-operation and trigger tests

| ID | Scenario | Expected result |
|---|---|---|
| X-01 | Archive and checkout race for the same product in separate sessions. | Product row locking gives deterministic serialization; no checkout succeeds against a product already archived at its serialization point. |
| X-02 | A sale/stock movement references a product belonging to another tenant. | Rejected by tenant-consistent FK or trusted function validation; no cross-tenant reference persists. |
| X-03 | Auth signup creates a profile through the Auth trigger while direct browser INSERT on profiles is denied. | Signup succeeds through the intended trigger security path; browser direct INSERT remains denied. |
| X-04 | Auth profile trigger insert is forced to fail. | Observed signup transaction behavior matches the documented failure policy; no orphan/partial Auth/profile state. |
| X-05 | Authenticated caller invokes each public gateway and the nested implementation reads auth.uid(). | auth.uid() remains the actual JWT actor throughout the call chain; forged payload actor IDs cannot change authorization. |
| X-06 | Trusted role attempts required writes with RLS enabled and no table ownership/BYPASSRLS. | Only explicitly policy-authorized rows/operations succeed; all other writes fail closed. |
| X-07 | Removed member or downgraded role retries a gateway using a still-valid JWT. | Current database membership/role is re-evaluated; stale client state does not preserve access. |

### Matrix completion rule

CO-23 through CO-28 and X-01 through X-07 are mandatory, not optional extensions. In particular, failure to implement and pass checkout idempotency is a release blocker. The test suite remains unexecuted until a suitable disposable project and reviewed migrations exist.
