# v2.3 Offline RFC 8785 Parser and Conformance Test Proposal

**Status: proposed test design only — not implemented or approved for execution.**

This proposal defines the smallest isolated executable-code change that should follow the canonical identity review. It is deliberately separate from the v2.2 comparator and does not include catalog collection, SQL, database access, Supabase integration, migrations, production changes, merge or deployment.

## 1. Repository fit

The existing offline suite uses Python's built-in `unittest` framework. The current development dependency file contains `jsonschema>=4.20,<5`. The proposed v2.3 tests should use the same unittest convention and must not import or modify the v2.2 comparator.

## 2. Proposed file boundary

Only after explicit approval, create:

- `scripts/permission_catalog_v2_3_identity.py` — strict JSON parsing, identity validation, canonical serialization and SHA-256 calculation.
- `tests/test_permission_catalog_v2_3_identity.py` — synthetic parser, canonicalization, identity and digest tests.
- Update `requirements-dev.txt` to add the reviewed exact RFC 8785 dependency candidate `rfc8785==0.1.4`.
- Add a dedicated GitHub Actions test step or workflow only after inspecting the repository's actual workflow layout and confirming the existing Python version matrix.

Do not alter `scripts/permission_catalog_v2_2_compare.py`, v2.2 schemas, v2.2 fixtures or production application files in this first implementation slice.

## 3. Parser contract

The parser must:

1. Decode UTF-8 strictly; reject invalid byte sequences and any disallowed Unicode scalar/surrogate input.
2. Reject duplicate JSON object keys during parsing, before a Python dictionary can erase evidence of duplicates.
3. Reject non-standard JSON constants such as NaN and Infinity.
4. Reject unexpected top-level and identity-object properties.
5. Validate exact types and required fields before canonicalization.
6. Preserve string values exactly; do not trim, case-fold or Unicode-normalize catalog identifiers.
7. Reject malformed or unresolved identity references where the contract requires a resolved logical identity.
8. Never fetch data, connect to a database, read credentials or perform network operations.

## 4. Canonicalization and digest contract

- Use the RFC 8785 implementation selected in the implementation review, pinned exactly in development dependencies.
- Canonicalization must return UTF-8 bytes.
- SHA-256 must be computed over those exact bytes.
- Do not substitute `json.dumps(sort_keys=True)` or claim that generic sorted JSON is RFC 8785.
- Include the RFC 8785 published non-ASCII property-name ordering example, exercising UTF-16 code-unit ordering.
- Include independent expected canonical byte strings and expected digests for every positive identity vector.
- Keep the original identity JSON value and canonical byte output distinct in test assertions.

## 5. Required test groups

### Strict parser rejection
- Duplicate keys at the root and nested levels.
- Invalid UTF-8.
- Invalid Unicode/surrogate data.
- NaN, Infinity and -Infinity.
- Wrong top-level type.
- Missing, empty, unknown and extra identity properties.

### RFC 8785 conformance
- RFC-published canonicalization examples, including non-ASCII property ordering.
- String escaping and control characters.
- Unicode values preserved without NFC/NFD normalization.
- Numeric edge cases accepted/rejected exactly as the RFC and identity schema require.
- UTF-8 output byte-for-byte equality.

### Identity vectors
- All existing positive vectors A, B, C and V4–V10.
- All documented rejection vectors.
- Routine input argument order sensitivity.
- Source-local OID changes do not change portable logical identity.
- Capture identity changes source-local evidence identity.
- Parent relation identity is required for column identity.
- Array identity requires verified array-handler evidence.
- Mutations change the canonical digest.

### Determinism and isolation
- Repeated canonicalization produces identical bytes and digests.
- Object key insertion order does not change canonical bytes.
- Tests run offline from a clean checkout.
- Tests do not import Supabase clients or application runtime modules.
- Tests do not open sockets or read environment secrets.

## 6. Acceptance gates

Before merging this implementation slice:

1. Independently verify package version, license, wheel/source artifact hashes and supported Python versions.
2. Run the RFC 8785 upstream conformance vectors against the pinned package.
3. Verify all project positive digest vectors using the package itself.
4. Verify every negative vector is rejected at the correct validation stage.
5. Run the full existing unittest suite and JSON Schema validation.
6. Run the dedicated GitHub Actions workflow from a clean checkout.
7. Review the exact diff to confirm v2.2 behavior and application files are untouched.

A local digest recomputation with Python's standard JSON serializer is only a cross-check; it is not proof of RFC 8785 conformance.

## 7. Approval boundary

This document does not authorize the dependency installation, executable parser/test implementation, workflow changes, SQL, database connection, Supabase operations, production modifications, merge or deployment. The next implementation step requires explicit approval of the exact file boundary and actions above.
