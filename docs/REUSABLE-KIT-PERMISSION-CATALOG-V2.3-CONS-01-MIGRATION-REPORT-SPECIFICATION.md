# v2.3 CONS-01 — Migration Report Specification

**Status:** Proposed documentation specification; not accepted.  
**Target branch:** `product-kit-foundation`  
**Scope:** Documentation only. No migration code, parser, serializer, tests, schema, SQL, database, Supabase, CI, production, merge, or deployment changes.

## 1. Purpose

Define the minimum evidence a future v2.2-to-v2.3 CONS-01 migration report must provide. Migration is an explicit, auditable transformation, not an incidental parser side effect. A successful transformation does not establish semantic completeness, comparator eligibility, or approval.

This specification is conditional on later acceptance of the CONS-01 architecture, field contract, source visibility rules, and the separate migration policy. Until then, it is a proposal.

## 2. Required report envelope

A report should contain the following sections. Exact serialized property names and types are deferred until the v2.3 field contract is accepted.

| Report element | Required content |
|---|---|
| Report identity | Unique migration event ID; report creation time; report format/version |
| Source artifact | Source format version; stable artifact digest where available; original capture ID; source filename/reference if available |
| Source integrity | Whether source parsing/validation succeeded; validation implementation/version; integrity limitations |
| Migration implementation | Tool name/version; migration ruleset/version; execution environment identifier at an appropriately non-sensitive level |
| Target artifact | Target format version; target capture/reference identity; output digest where available |
| Decision context | Approved migration policy version; reviewer/approval reference if one exists; otherwise explicit `not_approved` |
| Field mapping ledger | One entry for every source field examined, including fields omitted from target |
| Record disposition | Counts and identities of preserved, mapped, unresolved, rejected, and quarantined records |
| Semantic-loss summary | Known losses, unknowns, unsupported semantics, and prohibited inferences avoided |
| Eligibility | Explicit comparison, approval, and operational-use eligibility states with reasons |
| Downgrade/export | Whether any v2.3-to-v2.2 representation is requested; whether it is equivalent or explicitly lossy |

A report must distinguish “not present in source”, “not inspected”, “not applicable”, “not representable”, and “not captured”. These are not interchangeable.

## 3. Field mapping ledger

Each mapping-ledger entry must identify:

- source JSON pointer or stable source-field path;
- source record identity or array index where applicable;
- source value state: present, explicit null, absent, malformed, or unreadable;
- target JSON pointer(s), if any;
- transformation classification;
- exact transformation rule identifier/version;
- provenance retained with the target;
- whether the original source value is retained verbatim;
- validation result;
- unresolved dependency or loss reason;
- downstream eligibility impact.

No mapping may rely on an unstated default. If one source field maps to multiple target fields, each target must be listed. If several source fields contribute to one target, all contributors and the combination rule must be listed.

## 4. Disposition classifications

Use these conceptual classifications. Final enum spellings remain subject to schema design.

| Classification | Meaning | Minimum evidence |
|---|---|---|
| `preserved` | Source meaning and provenance remain exact | Source and target paths; proof no semantic transformation occurred |
| `mapped_with_provenance` | A target representation is derived through a documented transformation | Source paths, target paths, rule ID, transformation details, retained source provenance |
| `unresolved_legacy` | Source evidence is retained, but v2.3 meaning cannot safely be asserted | Original value/reference, unresolved reason, explicit no-inference statement |
| `rejected_loss_report` | Conversion is refused because it would misrepresent or materially lose evidence | Rejected source item, reason, impact, remediation requirement |
| `quarantined` | Item is isolated pending review or evidence | Quarantine reason, review condition, prohibition on normal comparison |

A record can contain fields with different classifications. Do not force a single record-level status to conceal field-level loss.

## 5. CONS-01-specific migration safeguards

### 5.1 Cluster identity

- Never derive `cluster_source_id` from database name, hostname, project slug/reference, OID, or a guessed combination.
- If an authoritative external identity is absent, retain the capture as unpaired legacy evidence.
- Mark portable cross-capture matching as ineligible.
- Keep PostgreSQL `system_identifier`, if present in the source, as its original diagnostic evidence; do not promote it to authoritative identity without an accepted lifecycle decision.

### 5.2 Requested names and canonical names

- A legacy `scope.parameter_names` value may be imported as a requested-name candidate only when its provenance supports that interpretation.
- If provenance is unknown, classify it as unresolved legacy.
- Do not relabel caller input as server-observed `pg_parameter_acl.parname`.
- Do not lowercase, trim, Unicode-normalize, case-fold, or otherwise rewrite names during migration.
- A canonical-name link requires source evidence that establishes the server-observed canonical value and its relationship to the input.

### 5.3 ACL rows and raw ACL values

- Do not infer an observed `pg_parameter_acl` row from a generic object-inventory entry unless the source explicitly proves that relationship.
- Do not infer `populated`, `null`, or `empty` raw ACL state from expanded entries or from zero expanded entries.
- A legacy per-entry `source_acl` value is not automatically a complete parent raw ACL representation.
- Do not convert missing raw evidence into an empty ACL.
- Distinguish “no row observed”, “source not visible”, “query failed”, and “not captured”.

### 5.4 Source visibility and completeness

- Do not copy global catalog visibility into a claim of complete `pg_parameter_acl` visibility.
- Unknown or partial source-specific visibility remains unknown or partial.
- A zero observed row count is not proof of complete visibility.
- A no-row outcome is meaningful only if the source query succeeded and the source-specific visibility/count basis is demonstrably complete.
- Even then, no ACL row does not prove that the parameter itself is absent.

### 5.5 Effective privilege inquiries

- Preserve an effective result only with its principal, exact inquiry input, privilege, evaluation method, server context, and result/status provenance.
- If any required context is absent, retain as unresolved legacy evidence.
- Never convert an effective positive result into a direct ACL grant.
- Never infer a negative effective result from a missing inquiry record.

## 6. Eligibility model

The report must separately state at least these eligibility dimensions:

| Dimension | Default after migration | Conditions to change from default |
|---|---|---|
| Structurally valid target | `unknown` until independently validated | Accepted target contract and successful validation |
| Semantic completeness | `incomplete_or_unknown` | Every required semantic fact has adequate source evidence |
| Portable identity matching | `ineligible` when authoritative cluster ID is absent | Accepted identity authority and valid ID |
| Parameter ACL comparison | `ineligible` when source visibility/raw evidence is insufficient | Accepted comparison contract and complete compatible evidence |
| Approval baseline | `not_approved` | Separate explicit approval after review |
| Production/operational use | `not_authorized` | Separate project authorization and release process |

A migration tool must not set approval or production-use eligibility merely because it completed without an exception.

## 7. Downgrade and export

A v2.3-to-v2.2 export must not be labelled equivalent if it omits or changes any of the following:

- authoritative cluster identity or its unresolved state;
- cluster-shared scope;
- source-specific visibility and completeness;
- requested-name provenance;
- raw ACL value/state independent of expanded entries;
- observed-row versus no-row distinction;
- expanded-entry linkage to raw parent evidence;
- effective-inquiry input, principal, method, or canonical linkage;
- unresolved/rejected migration provenance.

Default behavior should be to reject an equivalent downgrade. A separately requested lossy export may be documented only as a non-equivalent compatibility artifact, accompanied by a loss report and never substituted for the original v2.3 evidence.

## 8. Acceptance criteria for a future migration implementation

- [ ] Every inspected source field has a ledger entry or an explicit documented exclusion rule.
- [ ] Every target field is traceable to source evidence or explicitly marked as newly generated metadata.
- [ ] Every transformation is deterministic and identified by a versioned rule.
- [ ] No prohibited inference in sections 5.1–5.5 occurs.
- [ ] Missing, null, empty, unavailable, and unobserved states remain distinct where relevant.
- [ ] Rejected and quarantined items are recoverable from the report.
- [ ] Semantic-loss summary agrees with the field ledger.
- [ ] Eligibility is conservative and independently reviewable.
- [ ] Approval status remains `not_approved` absent separate approval.
- [ ] Downgrade behavior is explicitly non-equivalent or rejected where required.
- [ ] Migration behavior is tested only after separate exact authorization.

## 9. Open dependencies

This specification does not resolve:

1. CONS-01-A authoritative cluster-source identity and lifecycle.
2. CONS-01-B exact raw `paracl` representation and driver NULL/empty behavior.
3. Actual supported server version and collector role.
4. Source-specific `pg_parameter_acl` visibility and complete-count evidence.
5. Final dedicated evidence-area versus generic-collection architecture.
6. Accepted v2.3 field names, types, and invariants.
7. Accepted import, comparison, approval, and downgrade policy.

Until these are resolved, no v2.3 JSON Schema or executable migration implementation is authorized by this document.

## 10. Related documents

- [Architecture and Migration Dependency Review](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-ARCHITECTURE-AND-MIGRATION-DEPENDENCY-REVIEW.md)
- [v2.2 Compatibility Assessment](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-V2.2-COMPATIBILITY-ASSESSMENT.md)
- [Parameter ACL Schema Design Proposal](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-SCHEMA-DESIGN-PROPOSAL.md)
- [Decision Records and Acceptance Checklist](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-DECISION-RECORDS-AND-ACCEPTANCE-CHECKLIST.md)
- [Open Decisions and Stop Conditions](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-OPEN-DECISIONS-AND-STOP-CONDITIONS.md)

**State: Proposed; not accepted.**
