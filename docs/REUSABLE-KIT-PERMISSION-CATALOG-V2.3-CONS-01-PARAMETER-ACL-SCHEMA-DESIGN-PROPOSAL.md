# v2.3 CONS-01 — Parameter ACL Schema Design Proposal

**Status:** Design proposal only; not an accepted schema contract.
**Target branch:** `product-kit-foundation`
**Scope:** Documentation only. This proposal does not create or modify a JSON Schema, parser, tests, dependencies, CI, SQL, database, Supabase resources, or production systems.

## 1. Purpose and design principles

This document translates the seven gaps in the [CONS-01 schema gap analysis](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-SCHEMA-GAP-ANALYSIS.md) into a proposed evidence model. It is a reviewable design, not an implementation specification.

The design follows these principles:

1. Preserve the distinction between a requested parameter name, a catalog-observed ACL row name, and a name returned by any separately approved runtime parameter inventory.
2. Treat `pg_parameter_acl.parname` exactly as captured from PostgreSQL as the comparison key. Do not normalize it in the client.
3. Treat a parameter ACL record as cluster-shared evidence, not a database-local object.
4. Preserve raw ACL-source evidence independently of expanded ACL entries.
5. Never infer parameter existence from the presence or absence of a `pg_parameter_acl` row.
6. Never infer a direct grant from an effective privilege inquiry result.
7. Preserve incomplete visibility and unknown states explicitly; never turn them into empty-success results.
8. Keep v2.2 immutable. Any v2.3 format is separately versioned and requires its own review and approval.

## 2. Recommended v2.3 scope

**Recommended initial scope: explicit parameter ACL evidence only.**

The initial v2.3 CONS-01 implementation should capture rows exposed by `pg_parameter_acl`, their raw `paracl` values, and any separately approved effective inquiries. It should not claim to enumerate all runtime configuration parameters.

A complete parameter inventory should be a separate capability with its own source, coverage definition, version compatibility, and evidence. It must not be silently inferred from ACL rows.

This conservative boundary avoids representing a missing ACL row as a missing parameter.

## 3. Proposed top-level evidence groups

The following names are illustrative proposed property names. They are not final JSON Schema property names.

### 3.1 `source_identity` — cluster-level source identity

| Field | Proposed type | Meaning and constraints |
|---|---|---|
| `scope_kind` | constant string | Must be `cluster` for `pg_parameter_acl` evidence. |
| `cluster_source_id` | non-empty string or null while unresolved | Stable identifier assigned by an authoritative capture/deployment process. Null is permitted only for an explicitly unpaired/unidentified capture; such a capture cannot participate in cross-capture identity comparison. |
| `cluster_source_id_method` | enum/string | Identifies the authority and method used to assign the ID. Must not claim a method that has not been implemented and reviewed. |
| `engine_family` | string | PostgreSQL-compatible engine family. |
| `server_version` / `server_version_num` | existing v2.2-compatible fields | Server version at capture time. |
| `database_context` | object | Connection database/name and other connection context; diagnostic provenance only, never the parent identity of a parameter ACL record. |

**Identity warning:** Do not derive `cluster_source_id` from database name, hostname, project reference, or a PostgreSQL OID alone. A future decision must define provisioning, clone/restore behavior, rotation, and whether hosted platforms expose a trustworthy stable identifier. Until then, the ID strategy remains unresolved and cross-capture matching must be disabled when no authoritative ID is available.

A capture identifier remains separate from cluster identity: one cluster can have many captures, and two captures must not share a capture ID.

### 3.2 `requested_parameters` — caller input ledger

Each requested item should preserve:

| Field | Proposed type | Meaning |
|---|---|---|
| `request_id` | non-empty string | Unique within the capture. |
| `input_name` | non-empty string | Exact caller/operator spelling; do not trim, case-fold, Unicode-normalize, or rewrite it. |
| `request_source` | enum/string | E.g. approved policy manifest, operator input, or effective-check plan. |
| `request_purpose` | enum | ACL-row lookup, effective inquiry, or separately approved inventory inquiry. |
| `acl_row_outcome` | enum | `matched_observed_row`, `no_row_observed_complete_visibility`, `unknown_visibility_incomplete`, `query_failed`, `unsupported_source`, or `not_attempted`. |
| `matched_acl_record_id` | string or null | Required only when exactly one observed ACL record is linked. |
| `parameter_existence_status` | enum | `not_assessed` by default; only a separate inventory capability may produce `confirmed_present`, `confirmed_absent`, or `unknown`. |

A `no_row_observed_complete_visibility` result means only that no explicit ACL row was observed for that request under the recorded source visibility conditions. It does **not** mean the parameter is absent or that it has no effective privileges.

A requested spelling should not be rewritten to the canonical catalog key by the client. If PostgreSQL resolves an inquiry input to an observed canonical key, record that relationship as source-observed resolution evidence, not as a client-side normalization.

### 3.3 `parameter_acl_source_capability` — source-specific visibility

This capability describes the `pg_parameter_acl` source independently from global catalog visibility.

| Field | Proposed type | Meaning |
|---|---|---|
| `source_catalog` | constant string | `pg_catalog.pg_parameter_acl`. |
| `source_scope_kind` | constant string | `cluster`. |
| `visibility_status` | enum | `complete`, `partial`, `unobservable`, `unsupported`, or `query_failed`. |
| `visibility_basis` | non-empty string/object | Evidence for the status, including collector method and known platform/version limitations. |
| `observed_row_count` | non-negative integer or null | Count only when the collector can support that count. |
| `count_is_complete` | boolean | True only when the count represents the complete visible source under the documented capture contract. |
| `captured_at` | timestamp | Time of source observation. |
| `collector_role` | string | Role used for the observation. |
| `error_or_limitation` | string or null | Required when visibility is not complete or the query did not succeed. |

A zero row count is meaningful only when `visibility_status=complete` and `count_is_complete=true`. A null count is not zero. Global capture visibility and this source-specific capability must be reconciled, but neither should overwrite the other.

The actual collector query, hosted Supabase visibility, and source completeness behavior remain unverified.

### 3.4 `observed_parameter_acl_records` — one record per catalog row

Each record represents a row actually observed in `pg_parameter_acl`.

| Field | Proposed type | Meaning |
|---|---|---|
| `acl_record_id` | non-empty string | Capture-local reference used by expanded entries and inquiry links. |
| `object_family` | constant string | `configuration_parameter`. |
| `object_scope_kind` | constant string | `cluster`. |
| `canonical_parameter_name` | non-empty string | Exact captured `parname`; authoritative comparison key. |
| `source_row_oid` | positive integer or null | Diagnostic/source-local only; never part of portable identity. |
| `row_presence` | constant string | `present`; this collection contains observed rows only. |
| `raw_acl_state` | enum | `populated`, `null`, `empty`, or `unavailable`. |
| `raw_acl_value` | string/structured source value or null | Exact value returned by the approved collector representation, preserved independently of expansion. |
| `raw_acl_capture_method` | non-empty string | Describes the exact source representation and serialization method. |
| `owner_status` | constant/enum | Explicitly `not_applicable` unless source evidence establishes otherwise. |

The schema must not pretend that the collector has preserved PostgreSQL's internal binary representation unless it actually has. The final contract must specify whether raw `paracl` is retained as PostgreSQL textual output, a structured array of ACL items, or another precisely defined representation. That choice is still open.

**Raw-state invariants:**
- `populated`: raw value is present and contains one or more ACL items.
- `null`: source row exists and source ACL value is SQL NULL; raw value representation must make that state unambiguous.
- `empty`: source row exists and source ACL value is an empty ACL array; raw value representation must make that state unambiguous.
- `unavailable`: row was observed but raw ACL could not be captured; a reason is mandatory and the capture cannot claim raw-evidence completeness.
- No observed row is not represented as a record in this collection. It is represented only in the request outcome ledger and source visibility evidence.

Do not assume that NULL or empty `paracl` values occur in every supported PostgreSQL version. The schema should represent these states without asserting that the collector has observed them; version-specific source behavior needs verification.

### 3.5 `parameter_acl_entries` — normalized ACL items

Each expanded item should reference its raw parent record using `acl_record_id`.

Proposed fields:
- `acl_record_id`: required reference to exactly one observed parameter ACL record.
- `grantee_oid`: integer >= 0; OID 0 is the PUBLIC grantee.
- `grantee_name`: nullable resolved decoration.
- `grantor_oid`: positive integer when the source guarantees a valid grantor OID; unresolved name must not drop the entry.
- `grantor_name`: nullable resolved decoration.
- `role_resolution_status`: explicit resolved/unresolved/PUBLIC state.
- `privilege`: enum restricted to `SET` or `ALTER SYSTEM`.
- `is_grantable`: boolean.
- `source_acl_item`: optional exact per-item source representation only if the collector can reliably preserve it; it does not replace the parent raw ACL value.

Expanded rows must be reconcilable with the raw ACL record. If a raw ACL state is NULL or empty, there must be no fabricated expanded entries. If raw state is unavailable, expanded entries may be present only if their source and completeness are separately described; they cannot be represented as a complete expansion of unavailable raw evidence.

### 3.6 Optional `parameter_inventory_capability`

This is out of the recommended initial CONS-01 scope. If later approved, it must be a separate capability with:
- its own source/catalog or documented function;
- engine-version applicability;
- visibility and completeness status;
- observed count and count basis;
- explicit present/absent/unknown results;
- source identity and capture provenance.

The inventory capability must not be inferred from `pg_parameter_acl`. Absence of an ACL row must never be converted into `confirmed_absent`.

### 3.7 `parameter_effective_inquiries` — independent effective-check ledger

Each inquiry tuple should preserve:
- unique `inquiry_id`;
- principal identity and principal resolution provenance;
- exact `input_parameter_name` passed to the documented inquiry function;
- `matched_acl_record_id` when source-observed resolution links the input to one canonical ACL record; otherwise null;
- canonical name only when the source evidence establishes it;
- privilege enum `SET` or `ALTER SYSTEM`;
- evaluation method/function and server version;
- status `evaluated`, `unsupported`, `unobservable`, `not_applicable`, `query_failed`, or `not_attempted`;
- boolean result only when status is `evaluated`;
- reason/error when not evaluated.

PUBLIC and named-role inquiries are distinct principal tuples. A true effective result does not prove a direct ACL entry for that principal: role membership, PUBLIC, ownership-like engine semantics, or other PostgreSQL rules may affect the result. Direct ACL entries and effective inquiry results must remain separate collections.

## 4. Portable identity and uniqueness

For a parameter ACL row, the proposed portable logical identity is:

`(cluster_source_id, object_family, canonical_parameter_name)`

Where:
- `cluster_source_id` must be authoritative and stable under the approved lifecycle policy;
- `object_family` is `configuration_parameter`;
- `canonical_parameter_name` is the exact server-stored `pg_parameter_acl.parname`.

The source OID, capture ID, database name, input spelling, role display names, and raw ACL value are not components of this portable identity.

If `cluster_source_id` is missing or not authoritative, the record may be retained as unpaired evidence, but the comparator must not silently match it across captures.

Within a single capture, `acl_record_id` must be unique, and the pair `(object_family, canonical_parameter_name)` must be unique among observed ACL records for that cluster source. Duplicate rows or conflicting duplicate keys are a capture validation failure, not a deduplication instruction.

## 5. Cross-field validation rules

A future v2.3 JSON Schema can enforce local shape and many conditional rules. A separate semantic validator may be needed for cross-array references, count reconciliation, and raw-to-expanded ACL consistency. No validator is authorized or created by this proposal.

1. Every observed record has `row_presence=present`, `object_family=configuration_parameter`, and `object_scope_kind=cluster`.
2. Every observed record has a non-empty exact `canonical_parameter_name`; no client transformation is permitted.
3. Every expanded ACL entry references exactly one existing `acl_record_id`.
4. Every privilege is exactly `SET` or `ALTER SYSTEM`.
5. Grantee OID 0 is represented as PUBLIC; it must not be rejected by positive-OID constraints.
6. A record with raw ACL state `null` or `empty` has zero expanded entries.
7. A record with raw ACL state `unavailable` has a reason and cannot claim complete raw ACL capture.
8. A `no_row_observed_complete_visibility` request outcome requires source visibility `complete`, a complete count basis, and successful query execution.
9. A partial, unobservable, unsupported, or failed source capability cannot produce a definitive no-row outcome.
10. A no-row outcome never establishes parameter absence.
11. A confirmed parameter absence requires the separately approved parameter inventory capability and its own complete visibility.
12. An effective inquiry has a boolean result if and only if its status is `evaluated`.
13. An effective inquiry's canonical ACL link is present only when the evidence supports an unambiguous match; no match is not a negative privilege result.
14. Effective inquiry results never create or imply normalized ACL entries.
15. A source row count is compared to the number of captured observed rows only when the source count is complete and both counts use the same scope.
16. A database name cannot be used as the parent identity or uniqueness scope for cluster-shared parameter ACL records.
17. A missing cluster source ID prevents portable cross-capture comparison.
18. Owner fields for parameter ACL records must not be populated by borrowing a database, schema, or role owner.

## 6. v2.2 compatibility and migration proposal

v2.2 remains unchanged and continues to validate against its existing schema.

A future v2.3 migration must be explicit and loss-aware:

| v2.2 field/evidence | Proposed v2.3 treatment |
|---|---|
| `scope.parameter_names` | Import as requested-name candidates only if provenance is known; otherwise mark origin as legacy/unknown. Never label them catalog-observed canonical names without evidence. |
| `object_inventory` configuration_parameter rows | Treat as legacy object records requiring review. Do not automatically assert they are actual `pg_parameter_acl` rows. |
| `acl_state=explicit` | Preserve as legacy explicit state; do not infer populated vs empty raw ACL if raw evidence is absent. |
| `acl_state=null_default` or `no_catalog_row_default_semantics` | Preserve original v2.2 semantics as legacy evidence; do not reinterpret as a definitive parameter existence or absence result. |
| `acl_entries.source_acl` | May be retained as per-entry legacy source text, but cannot be promoted to a complete raw ACL record unless completeness can be proven. |
| `effective_privilege_coverage` and `effective_privileges` | Import as legacy effective inquiries only when input spelling, principal, method, privilege and result are all known. Otherwise retain as unresolved legacy evidence. |
| Cluster identity | Leave unresolved unless an authoritative external source supplies it. Never fabricate from project ref, database, hostname or OID. |
| Source-specific visibility | Mark unknown unless source-specific evidence exists. Do not copy global visibility into a claim of `pg_parameter_acl` completeness. |
| Capture ID | Generate only as part of a documented migration event; preserve original artifact provenance separately. |

Migration must not silently upgrade a v2.2 document's status to approved. If any v2.2 information cannot be represented without semantic loss, the migration must either retain a clearly labelled legacy payload or reject the conversion with an actionable loss report.

Downgrade from v2.3 to v2.2 must be rejected when it would lose cluster identity, source visibility, raw ACL states, request provenance, or inquiry linkage. A lossy export may be offered only as an explicitly labelled compatibility report, never as an equivalent v2.2 snapshot.

## 7. Decisions still required

The following decisions remain open and require review before drafting a JSON Schema:

1. **Cluster identity authority:** Which trusted platform/collector mechanism assigns and persists `cluster_source_id`, and how does it behave after clone, restore, fork, or project migration?
2. **Raw ACL representation:** Exact text, structured ACL item array, or another source-preserving representation; define encoding and NULL/empty distinctions.
3. **Version behavior:** Verify actual `paracl` nullability/empty semantics and source catalog behavior across supported PostgreSQL majors.
4. **Collector visibility:** Determine how the actual collector proves complete `pg_parameter_acl` visibility, especially on hosted Supabase.
5. **Input-to-canonical linkage:** Determine whether and how the approved inquiry method can provide reliable source-side resolution evidence without client normalization.
6. **Role resolution:** Define whether unresolved grantee/grantor names are permitted and how role OIDs are scoped across cluster lifecycle.
7. **Schema architecture:** Decide whether these collections extend existing v2.2-shaped concepts or live in a dedicated v2.3 parameter ACL evidence object.
8. **Migration policy:** Approve the loss-aware import/export behavior and status handling.

Until these decisions are resolved, this document is a proposal only. In particular, the cluster ID mechanism and raw ACL representation are blockers for a portable, auditable contract.

## 8. Stop conditions and authorization boundary

Do not create the v2.3 JSON Schema, parser, serializer, tests, dependency, or CI changes on the basis of this proposal. Do not run SQL, access any live or disposable database, query Supabase, alter production, merge, or deploy. Each such action requires the separate explicit approval specified by the project change-control record.

The previously requested exact approval for isolated RFC 8785 parser implementation remains outstanding. Repeated "Continue" instructions authorize continuation of documentation-only work, not parser implementation.

## 9. Related documents

- [CONS-01 Parameter ACL Schema Gap Analysis](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-SCHEMA-GAP-ANALYSIS.md)
- [CONS-01 Parameter ACL Capture Requirements](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-CAPTURE-REQUIREMENTS.md)
- [CONS-01 Parameter Identity Reconciliation](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-IDENTITY-RECONCILIATION.md)
- [v2.2 Design Contract](REUSABLE-KIT-PERMISSION-CATALOG-V2.2-SPEC.md)
- [v2.2 JSON Schema](schemas/REUSABLE-KIT-PERMISSION-CATALOG-V2.2.schema.json)
- [Open Decisions and Stop Conditions](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-OPEN-DECISIONS-AND-STOP-CONDITIONS.md)


## 10. Architecture and migration dependency review

The follow-up [CONS-01 Architecture and Migration Dependency Review](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-ARCHITECTURE-AND-MIGRATION-DEPENDENCY-REVIEW.md) records the proposed sequencing and architecture alternatives.

Its current recommendation is a dedicated, separately versioned v2.3 parameter-ACL evidence area, while reusing v2.2 capture metadata and capability concepts only where semantics remain exact. This is not accepted. The generic-collection extension alternative remains open pending proof that cluster scope, raw ACL preservation, request provenance and inquiry linkage cannot be misinterpreted.

The review also clarifies that the existing v2.2 compatibility assessment is a static baseline, not the final schema-freeze review. It must be refreshed after CONS-01-A, CONS-01-B and source/collector evidence are resolved. A future migration should be an explicit transformation with preserved, mapped-with-provenance, unresolved-legacy and rejected/loss-report outcomes; successful conversion alone must not confer approval.

**State: Proposed; not accepted.** No v2.3 JSON Schema is drafted or authorized.
