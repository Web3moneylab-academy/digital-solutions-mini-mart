# v2.3 CONS-01 — v2.2-to-v2.3 Field Traceability Matrix

**Status:** Proposed traceability aid; not accepted and not a schema contract.  
**Target branch:** `product-kit-foundation`  
**Scope:** Static documentation mapping only. No schema, parser, migration code, tests, SQL, database, Supabase, CI, production, merge, or deployment changes.

## 1. Purpose and interpretation

This matrix traces the existing v2.2 permission-catalog concepts to candidate v2.3 CONS-01 evidence concepts. It is intended to expose semantic gaps and prohibit unsupported promotion of legacy values.

The target concepts are illustrative names from the current design proposal. They are not approved JSON property names or a final architecture. “No mapping” is a deliberate result where the source does not establish the target fact.

**Classification key**

- **P — Preserved:** exact source meaning can be retained.
- **M — Mapped with provenance:** transformation is possible only with an explicit source path, rule, and provenance.
- **U — Unresolved legacy:** retain original evidence, but do not assert the candidate v2.3 meaning.
- **R — Rejected/loss report:** reject conversion to the target claim because it would create semantic loss or false certainty.
- **N/A — Not applicable:** no corresponding target concept is required for this evidence.

## 2. Field-level traceability

| v2.2 source field or concept | Candidate v2.3 destination | Default classification | Required condition / transformation | Prohibited inference |
|---|---|---:|---|---|
| Top-level format version | Migration report source version; target format version | P/M | Preserve exact source version; target version is generated only by an authorized migration | Do not rewrite source artifact in place |
| Capture identity / capture metadata | Target capture provenance and migration report source-artifact identity | M | Preserve original capture identity; if a new target capture identity is generated, record it separately as migration-generated | Do not treat migration event ID as original capture ID |
| Engine family/version metadata | Target source context | P | Preserve exact recorded values and provenance | Do not claim the live source still has that version |
| Database/connection context | Target diagnostic `database_context` | P/M | Preserve as connection context if present and accurately scoped | Do not use database name as cluster identity |
| Global catalog visibility | Global capture capability metadata | P | Preserve only its original global scope | Do not promote it to `pg_parameter_acl` source-specific visibility |
| `scope.parameter_names` | Candidate `requested_parameters[].input_name` | M/U | Map only if source provenance establishes that these were requested inputs; otherwise retain as unresolved legacy | Do not call them canonical observed `parname` values |
| `scope.parameter_names` with unknown origin | Legacy provenance record | U | Preserve exact values and unknown-origin marker | Do not assume request, inventory, or ACL-row origin |
| Generic `object_inventory` parameter-like row | Candidate `observed_parameter_acl_records` | U/R | Promote only if source evidence explicitly identifies an actual `pg_parameter_acl` row and its cluster scope | Do not infer a parameter ACL row from a generic object record |
| Generic object identity/name | Candidate canonical parameter name | U | Require exact server-observed `pg_parameter_acl.parname` provenance | Do not normalize or treat a display name as canonical |
| Generic object scope | Candidate `object_scope_kind=cluster` | M/U | Map only where source semantics prove cluster scope; otherwise unresolved | Do not infer cluster scope from database/schema location |
| Object OID | Candidate `source_row_oid` diagnostic field | M | Retain as source-local diagnostic metadata with source catalog and capture provenance | Do not include OID in portable identity |
| `acl_state=explicit` | Candidate observed ACL row / raw ACL state | U | Preserve original explicit state; require independent raw source evidence before assigning `populated`, `null`, or `empty` | Do not infer raw ACL state from the enum alone |
| `acl_state=null_default` | Legacy ACL-state evidence | U | Retain v2.2 meaning and source path | Do not convert to SQL NULL, empty array, no row, or parameter absence |
| `acl_state=no_catalog_row_default_semantics` | Request outcome or legacy evidence | U | Preserve legacy wording and context; only map to a v2.3 no-row outcome if query success and source-specific complete visibility are proven | Do not infer definitive absence or complete source visibility |
| Per-entry `acl_entries` row | Candidate `parameter_acl_entries` | M/U | Map only when the source object is confirmed to be a parameter ACL row and privilege/grantee/grantor semantics align | Do not assume every generic ACL entry is a parameter ACL entry |
| `acl_entries.source_acl` | Candidate parent `raw_acl_value` | U | May be retained as per-entry legacy text; parent raw value requires separate completeness proof | Do not promote one entry's text to complete raw ACL |
| ACL entry privilege | Candidate `parameter_acl_entries[].privilege` | M | Map only exact supported privilege values and preserve source provenance | Do not map unrelated privileges to SET or ALTER SYSTEM |
| Grantee/grantor OID | Candidate grantee/grantor source OID | M | Preserve exact OID and source/capture scope | Do not assume role OIDs are portable across cluster lifecycle |
| Grantee/grantor display name | Candidate resolved role decoration | M/U | Preserve name and resolution provenance; mark unresolved if lookup status is unknown | Do not treat display name alone as stable role identity |
| PUBLIC grantee representation | Candidate grantee OID 0 / PUBLIC state | M | Map only if source representation unambiguously identifies PUBLIC | Do not reject OID 0 as an invalid ordinary role |
| Grantability flag | Candidate `is_grantable` | P/M | Preserve exact boolean where source semantics match | Do not infer grantability from privilege presence |
| Effective privilege coverage | Candidate inquiry coverage/status | M/U | Map only when the source defines the same principal, privilege, method, and coverage scope | Do not infer an evaluated result from coverage declaration alone |
| Effective privilege result | Candidate `parameter_effective_inquiries` | M/U | Require exact input name, principal, privilege, evaluation method, server context, and result/status | Do not create a direct ACL entry from an effective result |
| Effective inquiry input spelling | Candidate `input_parameter_name` | P/M | Preserve exact input spelling and provenance | Do not replace with a lowercased or guessed canonical name |
| Effective inquiry canonical linkage | Candidate `matched_acl_record_id` / canonical name | U | Link only when source-side evidence establishes unambiguous resolution to an observed ACL record | Do not infer linkage by client normalization |
| Source-specific `pg_parameter_acl` visibility | Candidate source capability | U | Requires independently captured source-specific visibility evidence | Do not copy global visibility |
| Complete source row count | Candidate source capability count | U | Requires a complete and matching source scope/count basis | Do not treat absent or partial counts as zero |
| Raw `paracl` SQL NULL/empty distinction | Candidate `raw_acl_state` | U | Requires approved capture representation and verified driver behavior | Do not infer from missing rows or zero expanded entries |
| Authoritative cluster source identity | Candidate `cluster_source_id` | U | Requires accepted identity authority and lifecycle contract | Do not derive from database name, hostname, project slug, or OID |
| Migration event/provenance | Migration report | M | Generate and record separately from source capture identity | Do not overwrite original provenance |

## 3. Candidate v2.3 evidence groups and traceability obligations

| Candidate evidence group | v2.2 traceability requirement | Minimum acceptance evidence |
|---|---|---|
| `source_identity` | No assumed v2.2 equivalent | Accepted CONS-01-A authority, lifecycle, clone/restore, replica/failover and no-ID rules |
| `requested_parameters` | Trace to `scope.parameter_names` only when origin is known | Exact input value, source, purpose, and request outcome semantics |
| `parameter_acl_source_capability` | Do not copy global visibility without proof | Actual collector role, source-specific visibility method, query success and count completeness |
| `observed_parameter_acl_records` | Generic inventory is not sufficient by itself | Actual `pg_parameter_acl` row evidence, cluster scope, exact `parname`, raw ACL contract |
| `parameter_acl_entries` | Trace each expanded ACL row to one observed raw parent | Exact privilege, grantee/grantor, PUBLIC handling, expansion and reconciliation semantics |
| `parameter_effective_inquiries` | Trace only equivalent effective-check evidence | Exact inquiry input, principal, privilege, method, result/status and supported canonical linkage |
| `parameter_inventory_capability` | No implicit v2.2 mapping | Separate approved inventory source, completeness and present/absent/unknown contract |
| Migration report | No source equivalent; generated by migration | Complete field ledger, transformation rule version, losses, rejections and eligibility decisions |

## 4. Cross-cutting constraints

1. **No invented identity:** No source or target cluster identity may be synthesized from database name, hostname, project reference, or OID.
2. **No client canonicalization:** Do not lowercase, trim, case-fold, locale-transform, or Unicode-normalize parameter names.
3. **No row/parameter conflation:** No ACL row is not proof that a parameter does not exist.
4. **No visibility promotion:** Global visibility is not source-specific visibility.
5. **No raw/expanded conflation:** Expanded ACL rows are not a substitute for independently preserved raw ACL evidence.
6. **No NULL/empty conflation:** SQL NULL, empty array, unavailable raw value, no catalog row, and no observation remain distinct.
7. **No effective/direct conflation:** An effective privilege result is not a direct grant record.
8. **No silent approval:** Migration success does not confer baseline approval or production eligibility.
9. **No lossy downgrade claim:** A v2.3-to-v2.2 export that drops material evidence is non-equivalent or rejected.
10. **No premature schema freeze:** All mappings remain proposals until CONS-01 decisions and source evidence are accepted.

## 5. Unresolved dependencies

| Dependency | Blocks |
|---|---|
| CONS-01-A cluster-source identity | Portable identity mapping and cross-capture matching |
| CONS-01-B raw `paracl` representation and driver behavior | Raw ACL state/value mapping and raw-to-expanded reconciliation |
| Actual server version and collector role | Version-specific source and visibility claims |
| Hosted collector source visibility | Definitive no-row outcomes and completeness |
| Final architecture choice | Stable target grouping and field contract |
| Effective inquiry source-side resolution | Canonical linkage |
| Migration policy acceptance | Final classification, eligibility and downgrade contract |

## 6. Review and acceptance checklist

- [ ] Every v2.2 source field relevant to CONS-01 is represented or explicitly excluded with rationale.
- [ ] Every proposed v2.3 field has a traceable source or is clearly identified as new metadata.
- [ ] All M classifications name an exact deterministic transformation and preserve provenance.
- [ ] All U classifications remain visibly unresolved and are excluded from claims requiring the missing fact.
- [ ] All R classifications produce a rejection/loss reason rather than a guessed value.
- [ ] The matrix agrees with the migration report specification.
- [ ] The matrix agrees with the final accepted CONS-01-A and CONS-01-B decisions.
- [ ] The v2.2 compatibility assessment is refreshed after source/collector evidence and decisions are resolved.
- [ ] Reviewer, review date, evidence references and compatibility impact are recorded.
- [ ] JSON Schema drafting is separately authorized only after the architecture and field contract are accepted.

## 7. Related documents

- [Migration Report Specification](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-MIGRATION-REPORT-SPECIFICATION.md)
- [Architecture and Migration Dependency Review](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-ARCHITECTURE-AND-MIGRATION-DEPENDENCY-REVIEW.md)
- [v2.2 Compatibility Assessment](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-V2.2-COMPATIBILITY-ASSESSMENT.md)
- [Parameter ACL Schema Design Proposal](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-SCHEMA-DESIGN-PROPOSAL.md)
- [Decision Records and Acceptance Checklist](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-DECISION-RECORDS-AND-ACCEPTANCE-CHECKLIST.md)
- [Open Decisions and Stop Conditions](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-OPEN-DECISIONS-AND-STOP-CONDITIONS.md)

**State: Proposed; not accepted.**
