# Permission Catalog v2.3 — Requirements-to-Test Traceability Matrix

**Status:** Documentation-only planning artifact; no implementation or test execution is implied.  
**Target branch:** `product-kit-foundation`  
**Scope:** Offline canonical identity parser and deterministic verification only, subject to separate explicit approval.

This matrix connects the current v2.3 design requirements to the documented test vectors and the evidence that a future implementation must produce. It is a planning aid, not a declaration that any test has passed.

## 1. Traceability

| Requirement area | Required behavior | Existing design evidence | Required automated evidence |
|---|---|---|---|
| Strict byte decoding | Reject invalid UTF-8; do not silently replace bytes | Expanded rejection vectors; implementation proposal | Invalid UTF-8 test asserts a controlled parse failure |
| JSON object parsing | Reject duplicate keys before ordinary dictionary conversion | Expanded rejection vectors; implementation proposal | Duplicate-key input rejected even when duplicate values are identical |
| JSON syntax | Reject malformed input, trailing data, and non-standard constants | Pre-implementation audit checklist | Dedicated negative tests for malformed/trailing input and NaN/Infinity |
| Identity schema | Require exact fields and allowed family values; reject extras | Canonical identity design; decisions and vectors | Positive schema tests plus missing, empty, unknown-family, and extra-field negatives |
| Exact identifier preservation | Preserve case and Unicode code points; do not trim or normalize | Identity decisions; expanded vectors V5–V6 and metamorphic assertions | Case, NFC, and NFD distinction tests |
| Canonical serialization | Use RFC 8785 JCS output bytes, not a lookalike serializer | RFC 8785 implementation review; implementation proposal | Relevant upstream JCS vectors, including UTF-16 property ordering and escaping |
| Digest | SHA-256 over exact canonical UTF-8 bytes | Expanded vectors V4–V10 | Each project vector checks canonical bytes and expected digest independently |
| Relation identity | Distinguish relation families and retain schema/name identity | Canonical identity design; decisions and vectors | Positive examples and family rejection/ambiguity cases |
| Column identity | Include full parent relation identity and exact column name | Canonical identity design | Same column name under different parents yields distinct identity |
| Routine identity | Include routine kind and ordered input argument type identities | Decisions and vectors; V8–V9 | Reordering input types changes identity; OUT-only names do not |
| Type identity | Distinguish supported type families and structured array identity | Decisions and vectors; V7 and V10 | Domain and array vectors; contradictory array evidence rejected |
| Source-local evidence | Keep OIDs/capture identifiers separate from portable logical identity | Identity design; metamorphic assertions | OID mutation leaves logical digest stable; cross-capture OID misuse rejected |
| Semantic-only metadata | Keep collation/variadic metadata outside the logical identity where specified | Decisions and vectors | Tests show identity remains stable while semantic evidence can differ |
| Unsupported objects | Do not invent portable identity for large objects | Identity design and version review | Explicit unsupported/source-local-only result is tested |
| Isolation | No network, database, credentials, or live Supabase dependency | Implementation proposal; audit checklist | Tests run offline in a clean environment without secrets or service configuration |
| Regression | Preserve v2.2 behavior | Existing v2.2 test suite and audit checklist | Existing v2.2 suite passes unchanged; full suite result recorded |

## 2. Project vector coverage

The following vectors must be represented in automated tests without changing their documented expected values:

| Vector | Purpose | Required assertion |
|---|---|---|
| V4 | Embedded quote and backslash | Exact canonical bytes and digest |
| V5 | Unicode NFC representation | Exact identity preserved; expected digest |
| V6 | Unicode NFD representation | Remains distinct from V5; expected digest |
| V7 | Structured array type | Element identity and array-handler evidence validated |
| V8 | Routine input signature: int4, text | Ordered signature produces expected digest |
| V9 | Routine input signature: text, int4 | Different order produces a different expected digest |
| V10 | Domain type | Domain family and identity produce expected digest |

The original three vectors documented in the canonical identity decisions document must also remain covered. Test code should consume one authoritative fixture representation where practical; do not duplicate expected digests across unrelated test files.

## 3. Negative-case coverage

At minimum, the future suite must exercise each documented rejection category:

1. Duplicate JSON keys.
2. Invalid UTF-8.
3. Missing required fields.
4. Empty required identity values.
5. Unknown identity family.
6. Unexpected extra properties.
7. Missing or mismatched parent identity.
8. Unresolved routine input type.
9. Contradictory array element/handler evidence.
10. Floating-point identity values.
11. Mismatched algorithm or digest metadata.
12. Comparison-scope mismatch.
13. Cross-capture OID confusion.

Add malformed JSON, trailing content, and non-standard JSON constants as parser-specific negatives even where they are not represented by a project identity vector.

## 4. Test quality requirements

- Each test must state the behavior it protects; avoid tests that merely call a function without asserting the contract.
- Positive digest tests must verify the canonical byte sequence or otherwise establish that the exact byte output is the digest input.
- Negative tests must assert rejection and a stable error category, not an entire traceback or incidental wording.
- Metamorphic tests must compare two controlled inputs and assert the intended equality or inequality.
- Test fixtures must be synthetic and must not contain production identifiers, credentials, or customer data.
- The test suite must not rely on test ordering, local timezone, locale, network access, or database availability.
- A hand-recomputed digest is a cross-check, not a substitute for RFC 8785 conformance testing.

## 5. Evidence record required before acceptance

For each verification run, record:

| Evidence | Required record |
|---|---|
| Source revision | Branch and commit SHA |
| Runtime | Python version and platform |
| Dependency | Exact installed version and verified artifact checksum |
| Commands | Exact commands executed |
| Results | Exit codes, test counts, failures, skips |
| Conformance | Upstream JCS vector source/version and result |
| Project vectors | Count passed and any vector identifiers not covered |
| Regression | v2.2 suite and full-suite outcomes |
| Isolation | Confirmation no network/database/secret dependency was required |
| Diff review | Changed paths and confirmation of approved allowlist |

Do not label a check “passed” unless its command was actually run and its result observed. Use “not run” or “not verified” for missing evidence.

## 6. Current status

- This matrix is documentation only.
- The candidate RFC 8785 dependency has not been installed as part of this work.
- The v2.3 parser and executable tests have not been implemented.
- No v2.3 RFC conformance or project-vector test run is claimed.
- No CI pass is claimed.
- No SQL, database, Supabase, production, merge, or deployment action is authorized.

## Related documents

- [v2.3 requirements and offline test plan](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-REQUIREMENTS-AND-OFFLINE-TEST-PLAN.md)
- [Canonical object identity design](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CANONICAL-OBJECT-IDENTITY-DESIGN.md)
- [Canonical identity decisions and test vectors](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CANONICAL-IDENTITY-DECISIONS-AND-TEST-VECTORS.md)
- [Expanded canonical identity test vectors](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-EXPANDED-CANONICAL-IDENTITY-TEST-VECTORS.md)
- [Pre-implementation audit checklist](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-PRE-IMPLEMENTATION-AUDIT-CHECKLIST.md)
- [Offline RFC 8785 implementation proposal](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-OFFLINE-RFC8785-TEST-IMPLEMENTATION-PROPOSAL.md)


## 7. CONS-01 schema traceability gap

The v2.2 schema already models the configuration-parameter family, ACL entries, family capabilities and effective-privilege tuples. However, the proposed parameter ACL requirements still need explicit schema-level traceability for cluster identity, requested-versus-observed names, row-presence/raw ACL states, raw ACL evidence independent of expanded entries, source-level catalog visibility, cluster-scope object identity, and effective-inquiry input linkage.

These are documentation requirements only; no executable tests or schema changes have been created. Track the detailed gaps in [CONS-01 Parameter ACL Snapshot-Schema Gap Analysis](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-SCHEMA-GAP-ANALYSIS.md).

## 8. CONS-01 decision and evidence traceability

The following rows track the schema-design prerequisites separately from the offline parser test plan. They are documentation acceptance criteria, not executable tests, and must not be marked passed without the stated evidence.

| Requirement area | Required contract | Current evidence | Acceptance evidence still required | State |
|---|---|---|---|---|
| Cluster-source identity | Stable logical source identity for cluster-shared parameter ACL captures; no guessed fallback | PostgreSQL documents `pg_parameter_acl` as cluster-shared; `system_identifier` is a candidate diagnostic | Trusted ID authority, uniqueness/persistence, replica/failover, clone/restore/fork/PITR/migration lifecycle, no-ID behavior, privacy review | Open |
| Raw ACL source preservation | Preserve source `paracl` independently of expanded ACL entries | PostgreSQL catalog type is `aclitem[]`; opaque textual representation and ordered structured representation assessed | Exact representation contract, PostgreSQL version scope, driver behavior, no client reconstruction, cross-major policy | Open |
| Raw ACL state distinction | Distinguish observed SQL NULL, empty array, populated array, unavailable evidence, and no catalog row | State semantics proposed in CONS-01 decision packet | Version-specific fixtures and driver-level NULL/empty proof; no-row semantics tested independently | Open |
| ACL expansion reconciliation | Expanded grant rows supplement rather than replace raw source evidence | Capture requirements and schema proposal describe separate raw and normalized evidence | Fixtures covering PUBLIC, grantor/grantee, quoted roles, grant options, SET and ALTER SYSTEM; reconciliation rules | Open |
| Source visibility | Report whether the specific parameter ACL source was visible and complete | General capture visibility identified as insufficient | Actual supported hosted version and collector-role visibility evidence; explicit partial/unavailable outcome | Open |
| Schema compatibility | v2.3 model must not silently reinterpret v2.2 fields | Gap analysis and candidate schema proposal exist | Accepted CONS-01-A/B decisions, field-level compatibility review, migration/reader behavior, reviewer sign-off | Blocked |
| Collector integration | Collector must provide the agreed source identity and raw evidence without weakening provenance | No collector query or interface verified | Separate approved collector design, least-privilege access evidence, driver contract, offline fixture contract | Blocked |

### 8.1 CONS-01 decision packet

The authoritative review worksheet is [CONS-01 Decision Records and Acceptance Checklist](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-DECISION-RECORDS-AND-ACCEPTANCE-CHECKLIST.md).

- CONS-01-A (logical cluster-source identity): **Open**.
- CONS-01-B (raw parameter ACL representation): **Open**.
- Neither recommendation is accepted.
- No v2.3 JSON Schema has been drafted or accepted.
- The v2.2 schema remains unchanged.
- No collector SQL, database query, hosted-platform visibility check, or driver fixture has been executed.

