# Permission Catalog v2.3 — Canonical Identity Decisions and Test Vectors

**Status: proposed decisions for review.** This document resolves the seven open questions in the canonical identity design for the PostgreSQL 16–18 target matrix. It is a documentation-only decision record. No schema, comparator, collector SQL, database or production resource is changed.

## 1. Decisions at a glance

| Open question | Proposed resolution |
|---|---|
| Relation kinds | Include ACL-bearing ordinary tables, partitioned tables, views, materialized views and foreign tables. Keep sequences in their own family. Exclude indexes, partitioned indexes, TOAST relations and composite-row catalog entries from the relation family. |
| Type kinds and arrays | Enumerate base, domain, enum, composite, range, multirange and pseudo types. Represent array-ness explicitly with the element type identity; do not identify an array solely by a generated underscore-prefixed name. |
| Routine and variadic signatures | Use PostgreSQL routine kind plus ordered `proargtypes` identities (IN, INOUT and VARIADIC inputs). OUT-only arguments are not signature identity. Record variadic metadata separately from identity. |
| Collation | Do not include collation in type or routine signature identity. Collation dependencies/attributes are separate semantic evidence, not object identity. |
| Database and source scope | Database name is only a logical key within an explicitly declared comparison scope. Every capture receives opaque source-database and capture UUIDs; no hostname, connection string or credential is stored. |
| Parameter names | Use the exact server-stored `pg_parameter_acl.parname` value as the comparison key for captured parameter ACL records; do not apply client-side normalization. Preserve original input spelling only if separately available as provenance. Missing or unverified catalog evidence leaves identity unresolved. |
| Canonical JSON | Adopt RFC 8785 JSON Canonicalization Scheme (JCS), UTF-8 bytes, then SHA-256. Pin the implementation and publish vectors. Identity payloads avoid floating-point numbers. |

## 2. Relation family

The relation-family allowlist is deliberately limited to objects for which the permission catalog models relation-level ACLs. PostgreSQL 16, 17 and 18 document the same relevant `pg_class.relkind` set for these five object kinds; `relkind` also includes indexes, sequences, TOAST relations, composite-type relation entries and partitioned indexes, which are intentionally not relation-family members. A partition child can still have ordinary-table `relkind`; its partition status is separate definition evidence, not a logical identity discriminator.

- `ordinary_table` — PostgreSQL `pg_class.relkind = 'r'`
- `partitioned_table` — `relkind = 'p'`
- `view` — `relkind = 'v'`
- `materialized_view` — `relkind = 'm'`
- `foreign_table` — `relkind = 'f'`

Sequences remain the separate `sequence` family (`relkind = 'S'`) and use sequence-specific privilege inquiry. Do not duplicate them as relation-family objects.

Indexes (`i`), partitioned indexes (`I`), TOAST relations (`t`) and composite-row catalog entries (`c`) are excluded from the relation-family ACL inventory. If a later requirement needs their metadata, introduce a separately reviewed evidence family; do not silently broaden this allowlist.

The `relation_kind` token is part of logical identity. The collector must validate the catalog `relkind` against the pinned PostgreSQL-major allowlist and reject unknown values.

## 3. Type family

The `type_kind` enum maps PostgreSQL `pg_type.typtype` values as follows (verified in the PostgreSQL 17 and 18 catalog references, with PostgreSQL 16 catalog documentation also checked):

- `base`
- `domain`
- `enum`
- `composite`
- `range`
- `multirange`
- `pseudo`

True array types are represented by an explicit `array_element_type` structured type identity when catalog evidence establishes that the type uses PostgreSQL's `array_subscript_handler`. Do not infer true-array status from `typelem != 0` alone: PostgreSQL documents that other subscripting handlers can use `typelem` too. The array type's own schema and name remain present. This avoids inferring array status from a naming convention.

For a composite type that is the row type of a relation, include `backing_relation` with that relation's logical identity. For a user-defined composite type not backed by a relation, omit it. This avoids conflating a table row type with an unrelated composite type.

The identity tuple is not a complete type-definition fingerprint. Base type implementation, domain constraints, enum labels, composite attributes, range subtype/operator metadata and other definition changes belong in separate semantic-drift evidence.

## 4. Routine identity

The routine family uses:
- exact schema and routine names;
- `routine_kind`: `function`, `procedure`, `aggregate` or `window_function`;
- ordered `input_argument_types` derived from PostgreSQL's `proargtypes` semantics.

The ordered input list includes IN, INOUT and VARIADIC input arguments. OUT-only and TABLE output arguments are excluded from overload identity. Argument names are descriptive metadata, not identity.

Variadic status and variadic element type are retained as separate routine-definition evidence. They do not add a second identity discriminator because the call-signature identity is the ordered input type list; a mismatch in variadic metadata is semantic drift and must be reported separately.

Argument type identities must be resolved recursively and structurally. If any input type is unresolved, the routine's logical identity is unresolved; no formatted SQL signature or source OID fallback is permitted.

The return type, default argument expressions, security-definer flag, volatility and parallel-safety are not overload identity. They may be relevant to a separate semantic/security comparison.

## 5. Collation decision

Collation is excluded from type identity and routine overload identity. It can affect expression behavior and comparison semantics, but does not change the named type object or PostgreSQL's routine input-type signature. If collation metadata is collected later, compare it as a dependency/definition attribute with its own identity and versioned rules.

## 6. Database, source and comparison scope

Three identifiers have separate jobs:

- `comparison_scope_id`: caller-declared opaque identifier that states which source and target snapshots are intended to be compared as corresponding environments. It is not inferred from database names.
- `source_database_id`: opaque UUID assigned to a database source identity by the capture process or operator. It must not encode hostname, URL, username, password, project ref or other credentials.
- `capture_id`: unique UUID for one immutable catalog capture.

A source-local object identity is the tuple `(source_database_id, capture_id, family, catalog_oid, subobject_number?)`. PostgreSQL major version is capture metadata. OIDs join rows within the same capture only.

A database logical identity is its exact database name within `comparison_scope_id`. Equal database names from unrelated clusters do not establish equivalence. If no comparison scope is supplied, cross-source logical matching is unavailable and the comparator must fail closed for cross-source claims.

## 7. Configuration parameter comparison key

Preserve the exact catalog/source spelling in evidence. PostgreSQL documents parameter names as case-insensitive, but the cited reference does not fully specify a portable Unicode/case-folding algorithm. Therefore, do not invent locale-sensitive or Unicode normalization. Prefer the server-reported canonical parameter name from the captured configuration metadata as the comparison key. If a reliable canonical name is unavailable, mark the logical identity unresolved rather than applying an unverified transformation. This rule applies only to the `configuration_parameter` family.

## 8. Canonical JSON and digest

Adopt **RFC 8785 (JSON Canonicalization Scheme)** rather than a custom sorted-key JSON variant. JCS sorts property names by raw UTF-16 code units (not locale order or generic Unicode code-point order), preserves array order, does not Unicode-normalize strings, rejects duplicate property names and invalid Unicode, and emits UTF-8 canonical bytes. Identity payloads contain no numeric values in v1, avoiding JCS's IEEE-754 number interoperability constraints.

- validate the typed identity schema first;
- reject duplicate object keys and invalid Unicode;
- canonicalize using a pinned RFC 8785 implementation;
- encode canonical JSON as UTF-8;
- calculate SHA-256 over those exact bytes;
- store `identity_format`, `canonicalization` (`RFC8785`), `digest_algorithm` (`SHA-256`) and lowercase hex digest;
- recompute from the tuple at comparison time.

Identity payloads must contain only strings, booleans, arrays and objects; no floating-point numbers. If numeric components are ever added, their JSON number semantics must be specified before schema acceptance. The canonicalization library/version is an implementation dependency and must be pinned in the build.

## 9. Initial byte-for-byte test vectors

These vectors use ASCII-only names and keys, so RFC 8785 property ordering and escaping are unambiguous. The canonical byte strings below are UTF-8. SHA-256 is computed over the exact displayed bytes, excluding the Markdown code fence and trailing newline.

### Vector A — quoted/case-preserving relation names

Canonical bytes:

```json
{"family":"relation","format":"pg-object-identity-v1","identity":{"relation_kind":"ordinary_table","relation_name":"Orders","schema_name":"Sales"}}
```

SHA-256:

`a1dd99b0bfc2d99a0e3dd2245c24902436ae115e0e1ab1b6f30d0d12c7d08ca1`

### Vector B — column with a dotted column name and full parent identity

Canonical bytes:

```json
{"family":"column","format":"pg-object-identity-v1","identity":{"column_name":"Order.ID","parent_relation":{"family":"relation","format":"pg-object-identity-v1","identity":{"relation_kind":"ordinary_table","relation_name":"Orders","schema_name":"Sales"}}}}
```

SHA-256:

`5aed51f703e53e772e3999dcc5d892f6d65f58c40f0c2315f08e7308f4adbc04`

### Vector C — routine overload with ordered input type identities

Canonical bytes:

```json
{"family":"routine","format":"pg-object-identity-v1","identity":{"input_argument_types":[{"schema_name":"pg_catalog","type_kind":"base","type_name":"int4"},{"schema_name":"pg_catalog","type_kind":"base","type_name":"text"}],"routine_kind":"function","routine_name":"lookup","schema_name":"app"}}
```

SHA-256:

`4f3d7425fef24f45c0be603497eee99c9708419976f33dce829eca625ee0a237`

These are initial serialization vectors, not a complete test suite. Before implementation, add vectors for embedded quote/backslash, Unicode code-point distinctions, arrays, domains, composite row types, variadic metadata, case-folded parameter names, all relation/type kinds, and negative/malformed inputs.

## 10. Required offline tests derived from these decisions

1. Every allowed relation kind maps to exactly one family token; excluded/unknown kinds are rejected.
2. A sequence cannot appear as a relation-family row.
3. Every type kind is accepted only when catalog evidence supports it.
4. Array types require consistent element-type evidence; malformed or unresolved element references fail closed.
5. A relation-backed composite type must reference exactly one relation; a non-backed composite must not invent one.
6. Routine argument order is significant; OUT-only arguments are not part of identity.
7. Variadic metadata changes trigger semantic-drift diagnostics without changing the overload key.
8. A missing routine argument type makes logical identity unresolved.
9. Collation changes do not change object identity; they are not silently discarded if captured as semantic evidence.
10. Equal database names without equal explicit comparison scope cannot establish cross-source equivalence.
11. Source OIDs cannot be joined across different capture IDs.
12. For captured parameter ACL records, the comparison key is the exact server-stored `pg_parameter_acl.parname`; no client-side case folding or Unicode normalization is applied. Original input spelling is not recoverable from that catalog field. Test old-name alias mapping, catalog absence, and cluster-shared scope separately.
13. RFC 8785 canonical bytes and SHA-256 match all published vectors.
14. Duplicate JSON keys, invalid Unicode and unsupported numeric forms are rejected before digesting.
15. Digest mismatch, algorithm mismatch or canonicalization-version mismatch fails closed.

## 11. PostgreSQL 16–18 catalog review

The relevant catalog semantics were checked against the official versioned references:

- `pg_class.relkind`: PostgreSQL 16, 17 and 18 list the same relevant values for ordinary tables, sequences, views, materialized views, foreign tables, partitioned tables, indexes, TOAST and composite-type relation entries.
- `pg_proc`: PostgreSQL 16, 17 and 18 define `prokind` values `f`, `p`, `a`, `w`; `proargtypes` contains input arguments including INOUT and VARIADIC and represents the call signature; `proallargtypes`/`proargmodes` retain output modes; `provariadic` identifies the variadic element type.
- `pg_type`: PostgreSQL 17 and 18 explicitly define `typtype` values `b`, `c`, `d`, `e`, `p`, `r`, `m`; PostgreSQL 16 catalog documentation confirms the same core type/array fields. `typrelid` points to the `pg_class` row for composite types, including free-standing composite types. `typsubscript` distinguishes true arrays (`array_subscript_handler`) from other custom subscripting types; `typelem` alone is not a sufficient array discriminator.
- Configuration parameter names are documented as case-insensitive in PostgreSQL 16, 17 and 18.

This is a documentation review, not a live-server or hosted-Supabase compatibility test.

## 12. Authoritative references

- PostgreSQL 16 `pg_class` documents relation kinds: https://www.postgresql.org/docs/16/catalog-pg-class.html
- PostgreSQL 17 `pg_class` documents relation kinds: https://www.postgresql.org/docs/17/catalog-pg-class.html
- PostgreSQL 18 `pg_class` documents relation kinds: https://www.postgresql.org/docs/18/catalog-pg-class.html
- PostgreSQL 16 `pg_proc`: https://www.postgresql.org/docs/16/catalog-pg-proc.html
- PostgreSQL 17 `pg_proc`: https://www.postgresql.org/docs/17/catalog-pg-proc.html
- PostgreSQL 18 `pg_proc`: https://www.postgresql.org/docs/18/catalog-pg-proc.html
- PostgreSQL 16 `pg_type`: https://www.postgresql.org/docs/16/catalog-pg-type.html
- PostgreSQL 17 `pg_type`: https://www.postgresql.org/docs/17/catalog-pg-type.html
- PostgreSQL 18 `pg_type`: https://www.postgresql.org/docs/18/catalog-pg-type.html
- PostgreSQL 17 `pg_database` documents that `pg_database` is shared across the cluster: https://www.postgresql.org/docs/17/catalog-pg-database.html
- PostgreSQL 17 `pg_largeobject_metadata` identifies large objects by catalog OID: https://www.postgresql.org/docs/17/catalog-pg-largeobject-metadata.html
- PostgreSQL 16, 17 and 18 configuration parameter naming: https://www.postgresql.org/docs/16/config-setting.html ; https://www.postgresql.org/docs/17/config-setting.html ; https://www.postgresql.org/docs/18/config-setting.html
- RFC 8785, JSON Canonicalization Scheme: https://www.rfc-editor.org/rfc/rfc8785

PostgreSQL catalog references must be checked for every supported major version (16, 17 and 18) before the allowlist is implemented.

## 13. Safety boundary

This decision record is not implementation approval. No schema/comparator changes, SQL, network/database access, Supabase changes, permission changes, merge, deployment or release are performed by this document.


## 13. CONS-01 configuration-parameter evidence correction

The authoritative source review is recorded in [CONS-01 Configuration-Parameter Catalog Evidence](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-CONFIGURATION-PARAMETER-CATALOG-EVIDENCE.md). The `pg_proc.proargnames` evidence concerns routine arguments and is out of scope for configuration-parameter identity. The `pg_parameter_acl.parname` value is the proposed server-normalized key for explicit parameter ACL entries; the Mini-Mart capture path and hosted visibility remain unverified. This decision record remains proposed, not accepted.
