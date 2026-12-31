# Permission Catalog v2.3 — Canonical Object Identity Design

**Status: proposed contract design.** This document defines a structured identity model for v2.3 evidence. It is documentation only. It does not modify the v2.2 schema/comparator, define collector SQL, or authorize database access, migration, production change, merge, deployment or release.

## 1. Design decision

Do not build canonical identities by concatenating display names with dots, slashes, colons or other delimiters. PostgreSQL identifiers can contain punctuation, quotes, dots and case distinctions. A delimiter-based string can therefore be ambiguous.

Use a **typed structured identity tuple** with:
- a fixed identity-format version;
- an object-family discriminator;
- exact, case-preserving catalog identifier components;
- family-specific identity fields;
- explicit parent identity for child objects;
- no diagnostic OIDs in portable logical identity.

Serialize the tuple deterministically only after validation. Keep source OIDs separately as source-local evidence.

## 2. Two identity layers — do not conflate them

### 2.1 Logical identity

Identifies the same named database object across comparable environments. It is built from exact catalog names and family-specific signature components. This is the identity used for cross-snapshot comparison.

### 2.2 Source identity

Identifies a catalog row within one source database snapshot. It includes PostgreSQL major version, source/database snapshot identifier, object family and catalog OID (plus subobject number where applicable). It is used to join evidence from the same capture, not to compare objects across independently created databases.

**Rule:** OIDs are essential provenance and join keys within one capture, but are not portable logical identity. Never silently substitute an OID for a missing logical identity. Where a family has no portable logical identity (notably large objects), mark cross-environment identity as unavailable rather than pretending the OID is portable.

## 3. Canonical tuple shape

The conceptual tuple is:

`{format, family, identity}`

- `format`: fixed string such as `pg-object-identity-v1`.
- `family`: one exact enumerated family token.
- `identity`: a family-specific object with exact keys and typed values.

The schema must use `additionalProperties: false` at every identity-object level. Required fields must be family-specific. Null, empty string and absent field are distinct and must not be silently coerced.

### Identifier rules

- Preserve exact catalog spelling and case. Do not lowercase identifiers.
- Do not remove or add quotes. The stored value is the catalog identifier, not SQL-rendered syntax.
- Do not Unicode-normalize identifiers. Distinct catalog strings must remain distinct.
- Reject invalid UTF-8 input rather than replacing bytes.
- Do not trim whitespace.
- Never parse a dotted display string back into components.
- Keep display labels separate from identity tuples.

## 4. Family-specific logical identities

| Family | Required logical identity fields | Notes |
|---|---|---|
| schema | schema name | Exact catalog name |
| relation | schema name, relation name, relation kind | Relation kind prevents accidental cross-family matching; supported kinds must be enumerated |
| column | parent relation logical identity, column name | Parent is mandatory; `attnum` is source evidence, not portable identity |
| sequence | schema name, sequence name | Keep sequence distinct from ordinary relation identity |
| routine | schema name, routine name, routine kind, ordered input argument type identities | Include function/procedure/aggregate kind; do not use ambiguous unqualified signatures |
| type | schema name, type name, type kind | Domain, enum, composite, range, multirange and other supported kinds must be distinguished |
| database | database name | Global within a cluster; source identity still includes cluster/snapshot |
| foreign data wrapper | FDW name | Exact catalog name |
| foreign server | server name | Exact catalog name |
| language | language name | Exact catalog name |
| tablespace | tablespace name | Exact catalog name |
| configuration parameter | parameter name | Apply documented case-insensitive comparison semantics only for this family; preserve original spelling as source evidence |
| large object | unavailable as portable logical identity | Use source-local OID identity only; do not compare OIDs across databases |

### 4.1 Routine argument type identity

Each input argument type must itself be represented as a structured type identity, not a formatted SQL fragment. The minimum portable representation is the exact type schema name and type name plus a type-kind discriminator. Arrays should be represented recursively as an array-of-element-type identity where catalog evidence supports that distinction. Preserve argument order.

Do not include argument names or OUT-only arguments in the overload identity. Preserve those as descriptive evidence if collected. Preserve variadic status as an explicit signature attribute if the contract needs to distinguish invocation semantics. If the collector cannot resolve a type identity, mark the routine logical identity unresolved; do not fall back to a display string.

### 4.2 Column identity

A column is identified by its complete parent relation logical identity plus exact column name. The parent's source OID and `attnum` are additional source-local evidence. Parent relation identity must resolve to exactly one in-scope relation inventory row. A column with no parent, a parent of the wrong family, or a mismatched parent reference is invalid.

## 5. Deterministic serialization and digest

The v2.3 contract should define one serialization algorithm for hashing, rather than relying on a language's default JSON encoder.

Proposed canonicalization rules:
1. Validate the tuple against the strict family schema before serialization.
2. Serialize as UTF-8 JSON using lexicographically sorted object keys, no insignificant whitespace, no duplicate keys, and deterministic escaping.
3. Preserve array order where order is semantically meaningful (routine input arguments); sort only collections explicitly defined as sets before serialization.
4. Encode integers as base-10 integers without leading zeros; prohibit floating-point identity values.
5. Preserve exact Unicode code points; do not normalize.
6. Hash the resulting UTF-8 byte sequence with SHA-256.
7. Store the algorithm identifier, format version and lowercase hexadecimal digest separately.
8. Recompute the digest from the identity tuple during comparison; never trust a supplied digest without recomputation.

The implementation must publish byte-for-byte test vectors, including expected canonical JSON bytes and SHA-256 outputs. A schema-valid tuple with a mismatched digest must fail.

## 6. Negative and boundary test vectors

The offline suite must prove:

- `("Sales", "Orders")` and `("sales", "orders")` remain different identities.
- A schema or relation name containing a dot does not collide with multiple components.
- Embedded quotes and backslashes are preserved as identifier content.
- Unicode composed and decomposed spellings remain distinct if catalog values differ.
- Empty string, null and absent component are rejected or treated distinctly according to the family schema.
- Two columns with the same name under different parent relations are different.
- A column with the right name but wrong parent is rejected.
- Relation kind differences do not collide.
- Routine overloads with different ordered input type identities are different.
- Function and procedure identities do not collide.
- OUT-only argument name changes do not alter the overload identity.
- An unresolved argument type does not fall back to a formatted signature string.
- Large-object OIDs from two different source snapshots do not compare as the same logical object.
- Same logical identity with different source OIDs can match across snapshots while retaining distinct provenance.
- Key ordering and insignificant whitespace do not change canonical digest.
- Array argument order changes the digest.
- Any mutation to an identity component changes the digest.

## 7. Open decisions before implementation

These require explicit design resolution before schema/comparator code is written:
1. Enumerate supported relation kinds and decide how partitioned tables, views, materialized views, foreign tables and indexes are represented.
2. Enumerate supported type kinds and recursive array/domain identity behavior.
3. Specify routine kind and variadic signature encoding against PostgreSQL catalog semantics.
4. Decide whether collation identity is needed for any type/signature context.
5. Decide how to scope database names across clusters and how to identify a source snapshot without leaking secrets.
6. Decide how parameter-name case-insensitive comparison is normalized without losing exact source spelling.
7. Select and pin the canonical JSON specification/implementation. The proposed sorted-key JSON rules must be checked against a published canonicalization standard before implementation.

## 8. Non-claims and safety boundary

Canonical logical identity does not prove that two objects have equivalent definitions, constraints, owners, ACLs, data, RLS policies or runtime behavior. Identity matching is only one part of evidence comparison.

This document does not implement v2.3, execute SQL, connect to Supabase, inspect production catalogs, alter permissions or perform a deployment.
