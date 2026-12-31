# Permission Catalog v2.3 — Requirements and Offline Verification Plan

**Status: proposal only.** This document consolidates evidence-contract improvements identified during v2.2 review. It does not authorize collector SQL, database access, migration, production changes, merge, deployment or release.

## 1. Goals and non-goals

v2.3 should make permission evidence identities stable, preserve unresolved catalog identities, bind effective checks to an independently reviewable policy, and reject unsupported method/object/privilege combinations.

It remains an evidence-capture and comparison contract. A successful comparison does not prove catalog visibility, runtime authorization, RLS correctness, tenant isolation or application security.

## 2. Priority requirements

### P0 — stable role identity and unresolved evidence

- Add a role inventory with raw PostgreSQL role OID, nullable role name and explicit resolution status.
- Preserve role membership `roleid`, `member`, and `grantor` OIDs; nullable names and per-identity resolution states.
- Define stable membership identity using the three OIDs and reject duplicate keys.
- Effective-privilege principals must refer to stable role OIDs; retain names as display evidence only.
- Define explicit PUBLIC handling without treating OID zero as an ordinary role.
- Preserve source rows when role-name resolution fails; do not silently drop rows through inner joins.

### P0 — column and object identity integrity

- Define a canonical, versioned object-identity encoding. It must be unambiguous for quoted identifiers, embedded dots, case, overloaded routines and columns.
- Use the [Canonical Object Identity Design](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CANONICAL-OBJECT-IDENTITY-DESIGN.md) as the proposed tuple model: separate portable logical identity from source-local OID identity, require parent identity for columns, and publish deterministic digest test vectors before implementation.
- Review the [Canonical Identity Decisions and Test Vectors](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CANONICAL-IDENTITY-DECISIONS-AND-TEST-VECTORS.md) for proposed relation/type/routine allowlists, comparison scope, parameter normalization, RFC 8785 canonicalization and initial SHA-256 vectors.
- Use the [Expanded Canonical Identity Test Vectors](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-EXPANDED-CANONICAL-IDENTITY-TEST-VECTORS.md) as the next offline fixture specification; positive digest vectors and negative rejection cases must be independently verified before implementation.
- Review the [RFC 8785 Python Implementation Review](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-RFC8785-PYTHON-IMPLEMENTATION-REVIEW.md) for the proposed exact `rfc8785==0.1.4` dependency and parser/conformance acceptance gates. This is a candidate only; no dependency or executable tests are approved by the review.
- Use the [Offline RFC 8785 Parser and Conformance Test Proposal](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-OFFLINE-RFC8785-TEST-IMPLEMENTATION-PROPOSAL.md) to define the isolated future implementation boundary, strict parser rejection cases, unittest structure and acceptance gates. It is a proposal only and does not authorize executable changes.
- Enforce RFC 8785 raw UTF-16 property-name ordering, invalid-Unicode/duplicate-key rejection and canonical UTF-8 output; include the RFC's published non-ASCII property-ordering vector. For true arrays, require `array_subscript_handler` evidence rather than `typelem` alone.
- Every column inventory, ACL and effective-privilege row must identify its parent relation independently.
- Require parent relation references to resolve to relation inventory rows.
- Validate column name and canonical column identity consistency.
- Reject column-only fields on non-column object rows.
- Document stable identity rules for every supported object family; diagnostic OIDs must not become comparison identity.

### P0 — policy artifact binding and effective-check semantics

- Bind the effective-privilege matrix to exact reviewed policy content using a specified digest algorithm and canonical serialization, or embed the reviewed policy tuples directly.
- Define a versioned allowlist mapping PostgreSQL major version × object family × privilege token to documented inquiry method and argument semantics.
- Use the evidence-backed PostgreSQL 17 matrix in [V2.3 PostgreSQL 17 Inquiry Allowlist](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-POSTGRESQL-17-INQUIRY-ALLOWLIST.md) as the initial PG17 reference; it deliberately excludes a large-object inquiry function for PG17.
- Use the [PostgreSQL 16–18 Version Matrix](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-POSTGRESQL-16-18-VERSION-MATRIX.md) for cross-version differences: PG16 excludes table `MAINTAIN` and large-object inquiry; PG17 includes table `MAINTAIN` but not large-object inquiry; PG18 includes both table `MAINTAIN` and `has_largeobject_privilege` for large-object `SELECT`/`UPDATE`.
- Reject unknown or invalid combinations. A matching free-form method string is not sufficient.
- Preserve explicit false results as evaluated denials; missing results never imply false.
- Preserve unsupported and unobservable states and fail closed where the approved policy requires evaluation.
- Large-object effective checks remain unsupported for PostgreSQL 17 unless a documented supported inquiry method is established.

### P1 — default ACL completeness and identity

- Preserve creating-role, grantor and grantee OIDs with nullable names and explicit resolution states.
- Preserve the distinction between global and schema-specific defaults.
- Document the source catalog row identity and source visibility evidence.
- Default ACL rows describe future objects only; never merge them with current-object ACL rows or infer retroactive grants.
- An empty captured set is not proof of absence unless the catalog visibility basis supports that conclusion.

### P1 — catalog visibility and family coverage

- Define evidence supporting catalog visibility; a successful SELECT or search_path visibility is not sufficient.
- Preserve per-family complete/partial/unsupported/unobservable/not-in-scope statuses and reconcile counts.
- Unknown or unreviewed exclusions fail closed.
- Preserve the explicit pre-RLS boundary: ACL-level results do not prove row access or tenant isolation.

## 3. Offline verification plan

All tests must be synthetic and offline. No Supabase credentials, database URL, network calls or hosted project are required.

1. Schema self-validation against JSON Schema draft 2020-12.
2. Valid fixtures for each object family and each supported role-resolution state.
3. Negative role tests: duplicate OID identities, mismatched name/status, missing role references, PUBLIC misuse and unresolved names with lost source rows.
4. Negative membership tests: duplicate three-OID key, zero/invalid OIDs, inconsistent resolution and option fields.
5. Negative object tests: missing parent, parent of wrong family, mismatched canonical identity, wrong column name and column metadata on non-column rows.
6. Policy tests: digest mismatch, non-canonical serialization, duplicate tuple, missing tuple, extra tuple and altered privilege.
7. Method matrix tests: valid family/method/privilege combinations and invalid or undocumented combinations for each supported PostgreSQL major version.
8. Result tests: explicit false, missing result, extra result, duplicate result, method mismatch, unsupported and unobservable states.
9. Default ACL tests: global/schema scope, OID/name resolution, PUBLIC grantee, invalid creator/grantor OIDs, duplicate row identity and incomplete catalog visibility.
10. Exclusion and family tests: count mismatch, unreviewed exclusion, unsupported family, and accidental complete status for unsupported checks.
11. Deterministic comparator tests: identical evidence passes; any security-relevant drift fails with stable diagnostics.
12. Regression test proving the comparator never connects to a database or network.

## 4. Release gates

A v2.3 contract is not ready for implementation until:
- Canonical object identity format is specified with test vectors.
- PostgreSQL-version method/privilege allowlists are backed by authoritative documentation.
- Role and PUBLIC identity semantics are settled.
- Policy digest serialization is deterministic and independently reproducible.
- Schema, comparator and tests are reviewed together.
- Offline CI passes from a clean checkout.

A collector SQL proposal is a separate artifact and requires a separate review. Any execution against a disposable project requires exact, fresh user approval describing the project, statements and rollback. Production work requires a distinct explicit approval and is outside this proposal.

## 5. Current project boundaries

This is a requirements and test-plan document only. No schema or comparator implementation was changed. No SQL was executed. No Supabase project, role, membership, ACL, default privilege, RLS policy, migration, production branch, deployment, merge or release was changed.

## 6. Pre-implementation audit checklist

Before any separately approved executable v2.3 parser/test work, use the [pre-implementation audit checklist](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-PRE-IMPLEMENTATION-AUDIT-CHECKLIST.md). It records the authorization boundary, dependency provenance, strict parsing requirements, RFC 8785 conformance, positive and negative vector coverage, offline isolation, v2.2 regression checks, CI evidence, and final diff review.

The checklist is a documentation gate only. Its presence does not authorize implementation, dependency installation, CI modification, SQL, database access, Supabase changes, production changes, merge, or deployment.
