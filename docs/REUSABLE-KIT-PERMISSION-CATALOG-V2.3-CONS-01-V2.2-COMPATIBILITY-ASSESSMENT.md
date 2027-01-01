# v2.3 CONS-01 — v2.2 Snapshot Compatibility Assessment

**Status:** Documentation-only compatibility assessment; recommendations are proposals, not accepted contract decisions.  
**Target branch:** `product-kit-foundation`  
**Baseline:** v2.2 JSON Schema and v2.2 design contract  
**Scope boundary:** No schema, parser, serializer, tests, dependencies, CI, SQL, database, Supabase, production, merge, or deployment changes.

## 1. Purpose and conclusion

This assessment compares the checked-in v2.2 snapshot contract with the proposed v2.3 CONS-01 configuration-parameter ACL evidence model.

**Conclusion:** v2.2 is a useful structural baseline, but it cannot represent the proposed CONS-01 evidence without semantic ambiguity or loss. The main incompatibilities concern cluster-source identity, request-versus-observation provenance, raw ACL state and preservation, source-specific visibility, cluster scope, and effective-inquiry linkage.

The recommended direction is a separately versioned v2.3 evidence envelope that reuses v2.2 concepts only where their meanings remain exact. Do not mutate v2.2 or treat a mechanically converted v2.2 artifact as an equivalent v2.3 snapshot.

No v2.3 JSON Schema is drafted or accepted by this assessment.

## 2. Artifacts inspected

- `docs/schemas/REUSABLE-KIT-PERMISSION-CATALOG-V2.2.schema.json`
- `docs/REUSABLE-KIT-PERMISSION-CATALOG-V2.2-SPEC.md`
- `docs/REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-SCHEMA-DESIGN-PROPOSAL.md`
- `docs/REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-SCHEMA-GAP-ANALYSIS.md`
- `docs/REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-DECISION-RECORDS-AND-ACCEPTANCE-CHECKLIST.md`
- `docs/REUSABLE-KIT-PERMISSION-CATALOG-V2.3-OPEN-DECISIONS-AND-STOP-CONDITIONS.md`

The v2.2 schema is strict (`additionalProperties: false`) and pins `format_version` to `2.2`. Adding v2.3 fields to a v2.2 document would therefore both violate the existing contract and misrepresent its format version.

## 3. Reusable v2.2 structures

| v2.2 structure | What it can safely contribute | Limitation for CONS-01 |
|---|---|---|
| `engine.product`, `server_version`, `server_version_num` | Engine and version provenance | Does not identify the logical cluster source |
| `capture.connection_role`, `captured_at`, global visibility fields | Capture actor/time and broad capture context | Does not prove source-specific visibility or completeness |
| `scope.required_object_families` and `family_capabilities` | Declares configuration-parameter family and separate inventory/ACL/effective capability statuses | Does not fully define cluster-level `pg_parameter_acl` visibility or the meaning of parameter inventory |
| `scope.parameter_names` | Retain as legacy request/scope input when provenance is known | Cannot distinguish requested spelling, observed canonical ACL-row name, or independently inventoried parameter |
| `object_inventory` | Existing generic object evidence and diagnostic OID pattern | Does not explicitly encode cluster-shared source scope, request linkage, or raw ACL state |
| `object_owners` | Ownerless parameter evidence can be represented using null owner fields and `not_applicable` | Must not imply that a parameter ACL row has an object owner |
| `acl_entries` | Expanded grantor/grantee OIDs, PUBLIC OID 0, role resolution, privilege and grantability | Per-entry `source_acl` cannot independently preserve the complete raw ACL source |
| `effective_privilege_coverage` and `effective_privileges` | Principal × object × privilege evaluation, including evaluated false and explicit non-evaluated states | Need exact input spelling, canonical-record linkage and inquiry provenance to avoid attaching results to the wrong parameter |
| `default_acl_entries` | Retain as separate default-ACL evidence | Correctly excludes `configuration_parameter`; parameter ACLs must not be inserted here |
| `exclusion_manifest` | Explicit exclusions and reasons | Does not replace source-specific visibility evidence |

These are reusable concepts, not proof that a v2.2 snapshot already contains the evidence required by CONS-01.

## 4. Compatibility findings

### COMPAT-01 — Format and strict-schema boundary

The v2.2 schema fixes `format_version` to `2.2` and rejects unknown properties. A v2.3 document must use a separately versioned contract. Do not append v2.3 fields to v2.2 snapshots or silently relabel old snapshots.

**Proposed treatment:** Keep v2.2 immutable. Define v2.3 as a distinct format with an explicit migration/import boundary.

### COMPAT-02 — Cluster identity is absent

The v2.2 engine and capture metadata do not supply an authoritative logical cluster-source identity. Database connection context and capture identity are different concepts from cluster identity.

**Proposed treatment:** Add a separately governed cluster-source identity in v2.3. Keep capture ID and database context separate. Until CONS-01-A is accepted, unidentified captures must not be cross-capture matched as though they share a cluster. Do not derive the ID from database name, hostname, project slug, or OID.

**Dependency:** CONS-01-A remains open.

### COMPAT-03 — Parameter names are semantically overloaded

The v2.2 `scope.parameter_names` array has no per-item provenance or outcome. It cannot safely be interpreted as a list of observed `pg_parameter_acl.parname` values or a complete runtime parameter inventory.

**Proposed treatment:** Separate (a) exact requested input names, (b) exact server-observed canonical names from actual ACL rows, and (c) any independently approved runtime parameter inventory. A request with no matching ACL row must not be treated as proof that the parameter does not exist. Do not client-normalize names.

### COMPAT-04 — ACL row presence and raw ACL value are conflated

The v2.2 inventory `acl_state` values include `null_default`, `explicit`, `no_catalog_row_default_semantics`, `not_applicable`, and `unobservable`; they do not independently model observed-row presence and raw `paracl` value state. In particular, they do not distinguish populated, SQL NULL, empty-array, and unavailable raw ACL values.

**Proposed treatment:** Model source row presence separately from raw ACL state. Keep “no row observed” outside the observed-row collection and qualify it with source-specific visibility. Never infer NULL or empty from a missing row or zero expanded entries.

### COMPAT-05 — Per-entry raw ACL text is insufficient

The v2.2 `acl_entries.source_acl` is required on each expanded ACL entry. It cannot preserve the raw source independently when the ACL expands to zero entries, and repeating a value on each expanded item does not prove complete raw-source preservation.

**Proposed treatment:** Introduce a parent raw-source record for each observed parameter ACL row. Link expanded entries to that record. Select the exact raw representation only after CONS-01-B establishes driver and server behavior. Do not promote legacy per-entry text to a complete raw ACL record without proof.

**Dependency:** CONS-01-B remains open.

### COMPAT-06 — Global visibility cannot establish catalog-specific completeness

The v2.2 capture-level `catalog_visibility` and family capability statuses are useful summaries, but they do not by themselves prove visibility of `pg_catalog.pg_parameter_acl` under the actual collector role and hosted environment.

**Proposed treatment:** Retain broad visibility and family capability fields, while adding source-specific visibility evidence: source catalog, collector role, visibility status/basis, observed count, count completeness, timestamp and error/limitation. A zero count is meaningful only when the source visibility is proven complete. Hosted Supabase behavior remains unverified.

### COMPAT-07 — Cluster-shared scope is not explicit

The generic v2.2 object identity and parent identity fields do not explicitly state that `pg_parameter_acl` rows are cluster-shared rather than database-local.

**Proposed treatment:** Give parameter ACL evidence an explicit cluster scope discriminator and cluster-source association. Database connection context remains provenance, not the parent identity of a parameter ACL record. Source-local OIDs remain diagnostic and must not enter portable identity.

### COMPAT-08 — Effective inquiry provenance is under-specified

The v2.2 effective coverage/result structures can hold principal, object, privilege, method and boolean status. They do not necessarily preserve the exact inquiry input spelling or a verified relationship to a canonical ACL record.

**Proposed treatment:** Use a separate inquiry ledger with unique inquiry ID, principal provenance, exact function input name, SET/ALTER SYSTEM privilege, server/method, evaluation state, result only when evaluated, and a link to an observed ACL record only when source evidence establishes that relationship. Effective inquiry results are not direct ACL grants.

## 5. Proposed v2.3 architecture boundary

Subject to decisions and later schema review, the least ambiguous design is a dedicated CONS-01 evidence area within a separately versioned v2.3 snapshot:

1. **Capture/source manifest:** capture ID, engine/version, connection context, and separately governed cluster-source identity.
2. **Requested-name ledger:** exact input spelling, request source/purpose, ACL-row lookup outcome, and explicit unknown states.
3. **Source capability record:** `pg_parameter_acl` source identity, cluster scope, collector role, visibility evidence, observed count and count completeness.
4. **Observed ACL source records:** one record per observed catalog row, exact server-returned `parname`, source-local diagnostic OID, raw ACL state/value and capture method.
5. **Expanded ACL entries:** grantor/grantee OIDs and names/resolution, PUBLIC, SET/ALTER SYSTEM, grantability, and parent raw-record reference.
6. **Independent effective inquiries:** principal × exact input × privilege × method × result/status, linked to canonical ACL identity only where justified.
7. **Optional parameter inventory capability:** excluded from initial ACL-only scope unless separately specified and approved.

This dedicated evidence area is a recommendation for review, not an accepted property layout. Whether any v2.2-shaped fields should be reused, mirrored, or superseded remains a schema architecture decision.

## 6. Loss-aware migration and compatibility policy

A future migration must be explicit, versioned, and loss-aware. The following is a proposed policy:

| v2.2 source | Safe v2.3 import treatment | Forbidden inference |
|---|---|---|
| `scope.parameter_names` | Preserve as legacy/request candidates with origin marked known or unknown | Do not label as observed canonical names or complete inventory |
| Configuration-parameter `object_inventory` rows | Preserve as legacy object evidence pending source provenance review | Do not assume every row is an observed `pg_parameter_acl` row |
| `acl_state=explicit` | Preserve as legacy explicit state | Do not infer raw populated/empty state |
| `null_default` / `no_catalog_row_default_semantics` | Preserve original v2.2 meaning and provenance | Do not infer parameter existence/absence or raw SQL NULL |
| `acl_entries.source_acl` | Retain as legacy per-entry text | Do not promote to independently complete raw ACL evidence |
| Effective coverage/results | Import as legacy inquiry evidence only where principal, input, privilege, method and result provenance are known | Do not invent missing input spelling or canonical-record linkage |
| Global visibility | Retain as global visibility evidence | Do not copy it into a claim of complete `pg_parameter_acl` visibility |
| Cluster identity | Leave unresolved unless an authoritative external source supplies it | Do not synthesize from database, hostname, project ref or OID |
| Capture identity | Preserve original artifact provenance; assign a new migration/capture identifier only under a documented migration event | Do not conflate original capture ID with cluster identity |

If required semantics cannot be represented, migration should either retain a clearly labelled legacy payload or reject conversion with an actionable loss report. It must not silently upgrade status to `approved`.

A v2.3-to-v2.2 downgrade must be rejected as equivalent when it would lose cluster identity, source visibility, raw ACL states, request provenance or inquiry linkage. A lossy compatibility export, if later approved, must be labelled as such and must not claim equivalence.

## 7. Required decisions and acceptance gates

Before drafting a v2.3 JSON Schema, the project must:

- [ ] Resolve CONS-01-A cluster-source identity authority and lifecycle.
- [ ] Resolve CONS-01-B raw ACL representation, state and driver behavior.
- [ ] Confirm the intended ACL-only initial scope; keep parameter inventory separate unless explicitly approved.
- [ ] Define requested-name, observed-name and inquiry-input provenance.
- [ ] Define source-specific visibility evidence and count reconciliation.
- [ ] Define cluster-scope uniqueness and source-local OID treatment.
- [ ] Define expanded-entry-to-raw-record linkage and reconciliation.
- [ ] Define effective inquiry linkage without conflating effective privileges with direct grants.
- [ ] Approve loss-aware v2.2 import and v2.3 downgrade behavior.
- [ ] Review cross-major PostgreSQL behavior and hosted collector visibility using separately authorized evidence.
- [ ] Reconcile the final field contract with the v2.2 specification, v2.3 capture requirements, decision records and traceability matrix.

Until these gates are accepted, no v2.3 JSON Schema should be drafted.

## 8. Explicit non-findings and limitations

- This was a static review of checked-in documentation and schema text only.
- No live collector or application implementation was inspected.
- No PostgreSQL or Supabase project was accessed.
- No SQL, database query, driver test, schema validation, or automated test was run.
- PostgreSQL 17.12 remains a documented target assumption, not a verified live environment fact.
- Hosted `pg_parameter_acl` visibility and actual collector-role behavior remain unverified.
- CONS-01-A and CONS-01-B remain open; recommendations in this document are not accepted decisions.
- The v2.2 JSON Schema and v2.2 specification remain unchanged.
- The separate RFC 8785 parser authorization gate remains blocked. “Continue” authorizes documentation-only progress, not parser implementation.

## 9. Related documents

- [v2.2 design contract](REUSABLE-KIT-PERMISSION-CATALOG-V2.2-SPEC.md)
- [v2.2 JSON Schema](schemas/REUSABLE-KIT-PERMISSION-CATALOG-V2.2.schema.json)
- [CONS-01 parameter ACL schema gap analysis](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-SCHEMA-GAP-ANALYSIS.md)
- [CONS-01 parameter ACL schema design proposal](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-SCHEMA-DESIGN-PROPOSAL.md)
- [CONS-01 decision records and acceptance checklist](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-DECISION-RECORDS-AND-ACCEPTANCE-CHECKLIST.md)
- [Open decisions and stop conditions](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-OPEN-DECISIONS-AND-STOP-CONDITIONS.md)
