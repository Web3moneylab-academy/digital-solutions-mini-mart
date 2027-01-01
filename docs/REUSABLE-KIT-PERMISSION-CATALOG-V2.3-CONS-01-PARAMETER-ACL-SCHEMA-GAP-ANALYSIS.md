# v2.3 CONS-01 — Parameter ACL Snapshot-Schema Gap Analysis

**Status:** Proposed schema-gap analysis; not an accepted contract decision.
**Target branch:** `product-kit-foundation`
**Scope:** Documentation only. No JSON Schema, parser, tests, dependency, CI, SQL, database, Supabase, production, merge, or deployment changes.

## 1. Purpose and inspected baseline

This review compares the proposed [CONS-01 Parameter ACL Capture Requirements](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-CAPTURE-REQUIREMENTS.md) with the current v2.2 contract artifacts:

- `docs/schemas/REUSABLE-KIT-PERMISSION-CATALOG-V2.2.schema.json`
- `docs/REUSABLE-KIT-PERMISSION-CATALOG-V2.2-SPEC.md)

The v2.2 schema remains the baseline. This document does not edit or reinterpret it. A future v2.3 schema must be separately designed, versioned, reviewed, and approved.

## 2. Existing v2.2 support that can be retained

The current schema already provides useful building blocks:

| Requirement | Existing v2.2 representation | Assessment |
|---|---|---|
| Configuration-parameter family | `scope.required_object_families`, `family_capabilities.family`, `object_inventory.object_type`, `acl_entries.object_type`, and effective-privilege records include `configuration_parameter` | Supported structurally |
| Parameter selection | `scope.parameter_names` | Exists, but its meaning and provenance need tightening |
| Server version | `engine.server_version` and `server_version_num` | Supported |
| Capture role and time | `capture.connection_role`, `captured_at` | Supported |
| Broad visibility status | `capture.catalog_visibility` and `catalog_visibility_basis` | Supported at whole-capture level; not sufficiently granular alone |
| Family capability statuses | Separate catalog inventory, ACL capture and effective-check statuses | Useful; retain and define reconciliation |
| Ownerless parameter records | Nullable owner fields and `not_applicable` resolution are allowed by v2.2 spec | Supported conceptually |
| ACL provenance | `null_default`, `explicit`, `no_catalog_row_default_semantics`, `not_applicable`, `unobservable` | Partial; see gaps below |
| ACL expansion | `acl_entries` contains grantee/grantor OIDs, names, resolution status, privilege and grantability | Can represent expanded SET/ALTER SYSTEM entries and PUBLIC |
| Effective checks | Coverage and result rows support configuration_parameter and explicit evaluation status | Can represent principal × parameter × privilege results |
| Default ACL separation | `default_acl_entries` has a constrained object-family list that excludes configuration_parameter | Correctly keeps parameter ACLs out of default ACL evidence |

These capabilities should be reused where their semantics remain unambiguous. They do not establish that the current schema can fully express the proposed capture requirements.

## 3. Confirmed contract gaps

### GAP-01 — No explicit cluster identity

The v2.2 `engine` and `capture` objects record engine version, connection role, timestamp and visibility, but no stable cluster-level source identity. `scope` contains schema and family scope, not cluster identity.

**Risk:** Two connections to different databases in one cluster may be treated as different parameter-ACL sources, while two unrelated clusters may be accidentally compared under an insufficiently descriptive scope label.

**Proposed v2.3 requirement:**
- Add an explicit cluster/source identity object or field, separate from database identity and capture identity.
- Define how the identifier is assigned, persisted, rotated on clone/restore, and paired across captures.
- Do not derive cluster identity from database name, hostname, project ref, or OID alone.
- Preserve a separate immutable capture identifier for each capture artifact.

**State:** Open. The authoritative cluster identity mechanism has not been selected.

### GAP-02 — Requested parameter names are conflated with observed ACL records

The v2.2 `scope.parameter_names` is an array of strings. It does not say whether each string is:
- a requested parameter name;
- a name returned by a separate runtime parameter inventory;
- a canonical `pg_parameter_acl.parname` value;
- or a display/input spelling supplied by an operator.

**Risk:** A missing `pg_parameter_acl` row could be misreported as a nonexistent parameter, or caller-supplied names could be presented as catalog-observed names.

**Proposed v2.3 requirement:**
- Give requested names and observed catalog ACL-row names separate fields/collections.
- For each requested name, record the evidence source and outcome: explicit ACL row observed, no explicit ACL row with visibility complete, or unknown because visibility is incomplete.
- Do not mark parameter existence as confirmed unless a separate parameter inventory source and completeness contract establishes it.
- Use the exact captured `parname` as the comparison key for observed ACL rows; never client-normalize it.

**State:** Open. The parameter-name request and runtime-inventory contracts are not defined.

### GAP-03 — ACL state cannot express every required raw state

The v2.2 `object_inventory.acl_state` enum contains `null_default`, `explicit`, `no_catalog_row_default_semantics`, `not_applicable`, and `unobservable`. It has no dedicated `explicit_empty` state.

**Risk:** A row with an explicitly empty ACL array cannot be distinguished from other explicit ACL states by the current enum. In addition, `no_catalog_row_default_semantics` risks being applied to a parameter name without proving that the parameter exists.

**Proposed v2.3 requirement:**
- Define separate row-presence and ACL-value states, rather than overloading one enum.
- At minimum, distinguish catalog row present with populated ACL, row present with NULL ACL, row present with empty ACL, no row with visibility complete, and row state unknown due to incomplete visibility.
- Permit `no_row_observed` only when the relevant catalog visibility capability is complete.
- Keep parameter-existence status separate from ACL-row presence.

**State:** Open. Exact representation and compatibility strategy remain undecided.

### GAP-04 — Raw ACL provenance is not independently modeled

The v2.2 `acl_entries.source_acl` is a required string on each expanded ACL row. This can retain source ACL text for rows that expand into entries, but it cannot by itself preserve the raw `paracl` value for a row that expands to zero entries or has NULL/empty state.

**Risk:** The normalized ACL list may be complete while the original catalog ACL representation is not recoverable. A future serializer could silently discard distinctions important for audit.

**Proposed v2.3 requirement:**
- Store raw catalog ACL evidence at the object/ACL-source record level, independently from normalized ACL-entry rows.
- Record whether raw evidence was captured, unavailable, NULL, empty, or populated.
- Keep normalized entries linked to the raw source record.
- Do not repeat or synthesize raw ACL strings merely to satisfy the current per-entry `source_acl` field.

**State:** Open. The evidence-envelope shape and linkage key are not selected.

### GAP-05 — Catalog visibility is too coarse for independent capability proof

The v2.2 capture record has one global `catalog_visibility` value, while family capabilities separately track inventory, ACL and effective checks.

**Risk:** The global visibility value cannot identify whether `pg_parameter_acl` specifically was visible and complete, and a family status without source-specific evidence can be hard to audit.

**Proposed v2.3 requirement:**
- Retain the global capture visibility summary.
- Add source/family-level visibility evidence for `pg_parameter_acl`, including source catalog, observed row count, visibility outcome, and basis.
- Reconcile the source-level result to the configuration-parameter family capability.
- Treat query errors, unresolved role references, unsupported catalog shape, and unknown visibility as incomplete/unobservable rather than zero rows.

**State:** Open. Exact capability granularity and evidence format remain undecided.

### GAP-06 — Cluster-shared evidence needs an explicit object scope discriminator

The v2.2 `object_inventory` identifies objects by `object_type` and `object_identity`, with an optional `parent_identity`. It does not explicitly label a configuration-parameter record as cluster-shared rather than database-local.

**Risk:** Generic object identity may allow consumers to attach a cluster-wide parameter ACL row to the current database or treat it as a schema-scoped object.

**Proposed v2.3 requirement:**
- Add an explicit source scope/classification for cluster-shared catalog evidence.
- Require `configuration_parameter` rows from `pg_parameter_acl` to use the cluster-level source identity.
- Keep database connection context as capture provenance only, not as the parent identity of the parameter ACL object.
- Define uniqueness using source/cluster identity plus object family and canonical `parname`, while keeping capture-local OIDs outside portable logical identity.

**State:** Open. The precise key and migration semantics are not finalized.

### GAP-07 — Effective inquiry results need stronger input provenance

The v2.2 effective coverage rows can represent principal, object, privilege, method and evaluation status, but the current contract does not by itself prove that parameter input names were resolved against the exact captured `pg_parameter_acl.parname` inventory or distinguish an operator-requested spelling from the canonical catalog key.

**Risk:** An effective privilege boolean may be attached to the wrong parameter identity or presented as if it were a direct ACL grant.

**Proposed v2.3 requirement:**
- Bind each parameter effective-check tuple to the canonical parameter identity when a catalog ACL row exists.
- Preserve the exact function input spelling and its relationship to the canonical key as inquiry provenance.
- Record principal identity, `SET` or `ALTER SYSTEM`, method, boolean result, server version and evaluation status.
- Keep effective inquiry results separate from direct ACL entries and from parameter existence inventory.
- Ensure PUBLIC inquiry and role-specific inquiry are distinct tuples.

**State:** Open. Exact tuple linkage and unresolved-name handling remain undecided.

## 4. Requirements that appear representable without new top-level concepts

Subject to schema validation and exact semantics, the existing v2.2 structures appear capable of expressing:
- expanded ACL grantee and grantor OIDs, including grantee OID zero for PUBLIC;
- unresolved grantee/grantor names without dropping source ACL entries;
- distinct `SET` and `ALTER SYSTEM` privilege tokens;
- grantability on each expanded ACL entry;
- per-principal effective inquiry results with evaluated true/false and explicit unsupported/unobservable/not-applicable coverage;
- ownerless configuration-parameter evidence;
- exclusion and family capability summaries.

This is a structural assessment, not a claim that a valid fixture or implementation currently exists. The exact JSON Schema constraints and cross-field invariants still require review.

## 5. Proposed v2.3 conceptual evidence model

The following is a conceptual decomposition, not a JSON schema or prescribed property names:

1. **Capture manifest:** engine/version, capture ID, capture role, timestamp, database connection context, cluster/source identity, and provenance.
2. **Requested parameter set:** exact operator/request inputs, request source and intent; not treated as an observed catalog inventory.
3. **Parameter ACL source capability:** catalog identity, cluster scope, visibility status/basis, observed row count and completeness.
4. **Observed parameter ACL records:** exact server-captured `parname`, source-local OID, raw `paracl` state/value and object-scope classification.
5. **Expanded ACL entries:** grantor, grantee, privilege type, grantability, role-resolution state, and link to the raw source record.
6. **Independent parameter inventory (optional capability):** separate source, versioned coverage and existence status; never inferred from ACL rows.
7. **Effective inquiry matrix:** explicit principal × parameter × SET/ALTER SYSTEM tuples, method/input provenance, result or non-evaluated status, and link to the canonical parameter identity when available.
8. **Capability and exclusion summary:** reconciled counts and reasons; no silent empty-success result.

The model must preserve the distinction between absence of an explicit ACL record and absence of a configuration parameter.

## 6. Required decisions before a v2.3 schema can be drafted

1. Select and document an authoritative cluster identity/lifecycle strategy.
2. Define requested-name versus catalog-observed-name semantics.
3. Decide whether the snapshot includes a complete parameter inventory or only parameter ACL evidence. The recommended conservative scope is ACL evidence only unless a separate inventory capability is explicitly approved.
4. Define the row-presence and raw ACL state model.
5. Define source-level visibility and count reconciliation.
6. Define cluster-scoped identity and uniqueness rules.
7. Define effective inquiry tuple linkage, input spelling provenance and unresolved-parameter behavior.
8. Decide whether v2.3 requires a new top-level evidence collection or can extend existing structures without ambiguity.
9. Define a versioned migration/compatibility rule. Do not mutate v2.2 documents or schema in place.

No item is accepted by this gap analysis.

## 7. Stop conditions

Do not draft executable schema changes or implement a serializer until the above decisions are reviewed. Do not modify the v2.2 schema. Do not run SQL, access a live/disposable database, query Supabase, install dependencies, alter CI, or change production. Each requires separate explicit authorization under the project change-control boundary.

## 8. Related documents

- [v2.2 design contract](REUSABLE-KIT-PERMISSION-CATALOG-V2.2-SPEC.md)
- [v2.2 JSON Schema](schemas/REUSABLE-KIT-PERMISSION-CATALOG-V2.2.schema.json)
- [CONS-01 Parameter ACL Capture Requirements](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-CAPTURE-REQUIREMENTS.md)
- [CONS-01 Configuration-Parameter Identity Reconciliation](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-IDENTITY-RECONCILIATION.md)
- [Open Decisions and Stop Conditions](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-OPEN-DECISIONS-AND-STOP-CONDITIONS.md)

