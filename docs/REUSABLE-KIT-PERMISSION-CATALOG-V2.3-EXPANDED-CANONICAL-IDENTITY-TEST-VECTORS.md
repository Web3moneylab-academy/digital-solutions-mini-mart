# Permission Catalog v2.3 — Expanded Canonical Identity Test Vectors

**Status: offline test specification, documentation only.** These examples extend the initial vectors in the canonical identity decision record. They are intended to become fixtures for a future independent RFC 8785 implementation test. No schema, comparator, executable test, SQL or database operation is performed here.

## 1. Vector conventions

- Each canonical JSON sample is shown as one line.
- The SHA-256 digest is over exactly the UTF-8 bytes shown, with no trailing newline.
- Object keys are ordered according to RFC 8785 JCS (raw UTF-16 code-unit order). All keys in these vectors are ASCII, so their ordering is unambiguous under JCS. The Unicode cases exercise values, not property names.
- Unicode string values are preserved exactly; no NFC/NFD normalization is applied.
- These vectors verify serialization examples and digest calculations. They do not by themselves certify a library as RFC 8785 conformant. The full conformance suite must also include RFC 8785's published property-ordering test with non-ASCII property names, because ASCII-only keys cannot detect an implementation that incorrectly sorts by UTF-8 bytes or Unicode code points.

For the RFC 8785 property-ordering fixture, the expected ascending key sequence is: carriage return (U+000D), digit `1` (U+0031), control U+0080, `ö` (U+00F6), euro sign (U+20AC), grinning-face emoji (U+1F600), then Hebrew letter with dagesh (U+FB33). This order is based on UTF-16 code units; the supplementary emoji is compared using its surrogate pair. The official RFC example supplies the corresponding exact JSON and canonical UTF-8 byte sequence.

## 2. Positive digest vectors

### V4 — embedded quote and backslash

Input identity contains the exact relation name `A"B\\C`.

Canonical bytes:

```json
{"family":"relation","format":"pg-object-identity-v1","identity":{"relation_kind":"ordinary_table","relation_name":"A\"B\\C","schema_name":"Sales"}}
```

SHA-256: `d00132c994a4d272cf40119bb2a51c7204bf058b900904305fffca52ae76edb0`

### V5 — Unicode NFC spelling

The schema name contains U+00E9 (LATIN SMALL LETTER E WITH ACUTE).

Canonical bytes:

```json
{"family":"schema","format":"pg-object-identity-v1","identity":{"schema_name":"café"}}
```

SHA-256: `ad910c9f1810d31c98555195be4a38282725a42efd47e2fed1f431360b9bc080`

### V6 — Unicode NFD spelling

The schema name contains U+0065 followed by U+0301 (LATIN SMALL LETTER E + COMBINING ACUTE ACCENT). It is visually similar to V5 but is a different code-point sequence and must remain a distinct identity.

Canonical bytes:

```json
{"family":"schema","format":"pg-object-identity-v1","identity":{"schema_name":"café"}}
```

SHA-256: `d891b39a431804d5fcb9acbbef33c8f1e0410fd1940cf1b28f3ce00a0cb108b0`

### V7 — array type with structured element identity

Canonical bytes:

```json
{"family":"type","format":"pg-object-identity-v1","identity":{"array_element_type":{"schema_name":"pg_catalog","type_kind":"base","type_name":"int4"},"schema_name":"app","type_kind":"base","type_name":"_int4"}}
```

SHA-256: `0dd238e9fe2b69ba0fa8f7c8672577cf97666adc713db3d08aa90edaaad7dd06`

This is a serialization vector only. The eventual collector contract must confirm array classification and element linkage from supported catalog evidence; it must not infer array-ness from the underscore prefix.

### V8 — routine input signature: int4, then text

Canonical bytes:

```json
{"family":"routine","format":"pg-object-identity-v1","identity":{"input_argument_types":[{"schema_name":"pg_catalog","type_kind":"base","type_name":"int4"},{"schema_name":"pg_catalog","type_kind":"base","type_name":"text"}],"routine_kind":"function","routine_name":"f","schema_name":"app"}}
```

SHA-256: `b35626b84ef1a68f0b0fee4585d6ef80641fb02c035d437bc3e6d9c204d40d93`

### V9 — routine input signature: text, then int4

Canonical bytes:

```json
{"family":"routine","format":"pg-object-identity-v1","identity":{"input_argument_types":[{"schema_name":"pg_catalog","type_kind":"base","type_name":"text"},{"schema_name":"pg_catalog","type_kind":"base","type_name":"int4"}],"routine_kind":"function","routine_name":"f","schema_name":"app"}}
```

SHA-256: `5d53ea4b86392bb58249de66faf9d7ee1b93d8bb4a2026b5ab5e959bab493c4c`

V8 and V9 prove that input argument order changes the identity and digest.

### V10 — domain type

Canonical bytes:

```json
{"family":"type","format":"pg-object-identity-v1","identity":{"schema_name":"app","type_kind":"domain","type_name":"positive_id"}}
```

SHA-256: `f6100048e6501ebcc94b4b74c708b5617278b713f3eefcd305e14ab40c5ef1f9`

This identifies the domain object, not its constraints or base-type semantics. Those belong in separate definition-drift evidence.

## 3. Required rejection vectors

The following inputs must be rejected before canonicalization/digest calculation; no digest should be produced:

| Case | Invalid input or condition | Expected outcome |
|---|---|---|
| R1 | Duplicate JSON object key, e.g. two `schema_name` keys | Reject duplicate key |
| R2 | Invalid UTF-8 byte sequence | Reject input |
| R3 | Missing `schema_name` for schema identity | Schema validation failure |
| R4 | Empty identifier where prohibited by family contract | Schema/semantic validation failure |
| R5 | Unknown `family` token | Reject unknown family |
| R6 | Extra unrecognized identity property | Reject due to strict object schema |
| R7 | Column identity with no parent relation | Reject |
| R8 | Column parent points to a sequence or non-relation family | Reject |
| R9 | Routine signature includes unresolved argument type | Preserve unresolved state; no logical digest |
| R10 | Array type has contradictory element-type reference | Reject or mark unresolved; never guess |
| R11 | Floating-point number in identity payload | Reject under v2.3 identity type contract |
| R12 | Supplied digest differs from recomputed digest | Reject evidence |
| R13 | Unknown canonicalization identifier or digest algorithm | Fail closed |
| R14 | Same database name but absent/mismatched comparison scope | No cross-source equivalence claim |
| R15 | Source OID reused in a different capture | Treat as different source identity |

## 4. Metamorphic assertions

The future offline test suite should assert all of the following:

1. Reordering object properties does not change JCS bytes or digest.
2. Changing insignificant JSON whitespace does not change JCS bytes or digest.
3. Changing a string's case changes identity and digest for case-sensitive families.
4. NFC and NFD spellings in V5/V6 remain different.
5. A literal dot inside one identifier never collides with a pair of separate identifier components.
6. A quote or backslash in an identifier is escaped deterministically and round-trips to the same exact string.
7. Reordering routine input argument types changes identity and digest.
8. RFC 8785's published non-ASCII property-name ordering test produces the exact UTF-16-code-unit order and canonical UTF-8 bytes.
9. Changing only descriptive argument names or OUT-only arguments does not change routine overload identity.
10. Changing variadic metadata is reported as semantic drift, not as a different overload key.
11. Changing source OID while preserving logical identity does not change the logical digest.
12. Changing source capture ID changes source identity, even if catalog OID is reused.
13. Any mutation of a required logical identity component changes the digest.

## 5. Independent verification procedure

Before implementation is approved:

1. Select an RFC 8785-conformant library and pin its exact package version.
2. Run every positive vector through that implementation.
3. Compare the exact canonical UTF-8 byte sequence, not only the parsed JSON structure.
4. Recompute SHA-256 independently using a second implementation or standard command-line tool.
5. Run all rejection and metamorphic assertions.
6. Include the vectors as immutable offline fixtures in CI.
7. Include the RFC 8785 published object-property sorting example, which exercises non-ASCII property names and UTF-16 ordering.
8. Record the library, version, runtime and verification result in the implementation review.

The SHA-256 values in this document have been independently recomputed over the displayed strings. The project has not yet run an RFC 8785 library conformance suite.

## 6. Scope and safety boundary

This is a test-vector specification only. It does not implement the schema, comparator, canonicalizer or collector. No SQL, network/database access, Supabase project change, permission change, migration, merge, deployment or release is performed.
