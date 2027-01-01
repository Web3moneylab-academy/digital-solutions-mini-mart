# v2.3 CONS-01 — Architecture and Migration Dependency Review

**Status:** Documentation-only architecture/dependency review; no decision accepted.  
**Target branch:** `product-kit-foundation`  
**Scope:** Static review of checked-in design and compatibility documents. No JSON Schema, parser, serializer, tests, dependencies, CI, SQL, database, Supabase, production, merge, or deployment changes.

## 1. Purpose

This review orders the decisions that must precede a final v2.3 CONS-01 schema architecture and migration contract. It prevents a candidate design from becoming an accidental default and distinguishes work that can be done now from work blocked by missing evidence.

The completed v2.2 compatibility assessment is a static baseline review. It does not satisfy the final schema-freeze gate: the architecture and migration mapping must be revisited after CONS-01-A, CONS-01-B, and source/collector evidence are resolved.

## 2. Recommended architecture direction (not accepted)

**Recommendation for review:** Keep v2.2 immutable and represent CONS-01 in a dedicated, separately versioned v2.3 parameter-ACL evidence area, rather than forcing its semantics into the generic v2.2 object/ACL collections.

Rationale:
- Parameter ACL evidence is cluster-shared and sourced from `pg_parameter_acl`; generic database/schema object assumptions can obscure that scope.
- Requested names, observed ACL rows, raw ACL values, expanded entries, and effective inquiries are distinct evidence types with different completeness semantics.
- v2.2's per-entry raw ACL field cannot preserve a parent raw value independently.
- A dedicated evidence area makes explicit that no ACL row is not proof of parameter absence and that effective inquiry results are not direct grants.
- It reduces the risk of silently changing existing v2.2 meanings or creating duplicated representations that can disagree.

This is not a decision to duplicate every v2.2 field or to discard reusable common metadata. The later schema design should identify which capture metadata and family capability concepts can be referenced/reused without semantic duplication, and which CONS-01 evidence must remain dedicated.

**Alternative:** Extend the generic v2.2-shaped collections with explicit discriminators and linkage. This may reduce duplication but requires proof that all generic invariants remain valid for cluster-scoped parameter ACL evidence and that old consumers cannot misinterpret the records. No such proof is currently recorded.

**Stop rule:** Do not select either architecture as accepted until the decision packet records the rationale, compatibility impact, reviewer, and approval.

## 3. Dependency graph and order

```text
CONS-01-A: authoritative cluster-source identity ─┐
                                                  ├─> architecture freeze
CONS-01-B: raw paracl representation/state ──────┘          |
                                                             v
Source capability evidence: actual version, collector role,
pg_parameter_acl visibility, count completeness, driver behavior
                                                             |
                                                             v
Semantic contracts:
requested/observed names; no-row semantics; ACL expansion;
role resolution; effective inquiry linkage; cross-major policy
                                                             |
                                                             v
v2.2 compatibility + loss-aware migration decision refresh
                                                             |
                                                             v
v2.3 field contract and schema architecture acceptance
                                                             |
                                                             v
Separate explicit authorization to draft v2.3 JSON Schema
                                                             |
                                                             v
Separate implementation/test authorization (not included here)
```

The source-capability work is an evidence prerequisite, not an authorization to run a live collector or query a database. Any live/disposable database access, SQL, Supabase inspection, driver execution, or collector change requires separate exact approval.

## 4. Decision dependency matrix

| Work item | Depends on | Can be documented now? | Required state before schema freeze |
|---|---|---:|---|
| CONS-01-A cluster-source identity | Provider/collector authority and lifecycle evidence | Candidate alternatives only | Accepted decision with lifecycle and no-ID rules |
| CONS-01-B raw ACL representation | Server output and driver NULL/empty semantics | Candidate alternatives only | Accepted decision with exact representation/state contract |
| Source-specific visibility | Actual supported server, collector role, source access and count basis | Requirements only | Evidence-backed capability contract |
| Requested-name ledger | Request source/purpose and source-side resolution semantics | Proposed concepts | Accepted field semantics and unknown/no-row outcomes |
| Observed ACL records | A and B, source scope, row-presence semantics | Proposed concepts | Exact source record and raw-value contract |
| Expanded ACL entries | Raw representation, expansion source, role resolution | Proposed invariants | Raw-to-expanded reconciliation contract |
| Effective inquiries | Function/method, exact input, principal matrix and resolution evidence | Proposed concepts | Explicit inquiry and canonical-link rules |
| Parameter inventory | Separate source and completeness contract | Explicitly deferable | Out of initial scope unless separately accepted |
| Migration/import | Final source/target field semantics and legacy provenance | Conservative policy can be proposed now | Loss-aware mapping and rejection policy accepted |
| Downgrade/export | Final v2.3 evidence fields | Conservative prohibition can be proposed now | Non-equivalence and lossy export rules accepted |
| JSON Schema drafting | All above plus final compatibility review | No | Separate exact authorization after design acceptance |

## 5. Required semantic decisions after A/B

The following are separate from CONS-01-A and CONS-01-B. Resolving A/B does not automatically resolve them.

1. **Initial scope:** Keep initial CONS-01 limited to explicit parameter ACL evidence. Parameter inventory remains a separately specified optional capability.
2. **Requested-name semantics:** Preserve exact caller input and provenance; do not rewrite or client-normalize it.
3. **Observed-name semantics:** Treat exact server-stored `pg_parameter_acl.parname` as the observed comparison key.
4. **No-row semantics:** A no-row outcome is valid only under successful query execution and proven complete source visibility. It never proves parameter absence.
5. **Raw-row states:** Keep row absence separate from row-present raw ACL states: populated, SQL NULL, empty array, and unavailable.
6. **Expansion:** Expanded entries reference exactly one raw parent record; zero expanded rows do not establish raw NULL or empty state.
7. **Role resolution:** Preserve source OIDs and unresolved name states; PUBLIC (grantee OID 0) remains explicit.
8. **Effective checks:** Preserve exact function input, principal, privilege, method, server version, result/status and canonical-record linkage only when source evidence supports it. Effective results are not direct grants.
9. **Cross-major behavior:** Define whether raw text is version-scoped evidence and how alias/canonical-name differences are compared across supported majors.
10. **Counts and completeness:** Reconcile source counts only when scope and completeness bases match.

## 6. Migration architecture proposal

Migration should be a separate, explicit transformation with a report; it should not be an incidental side effect of parsing a v2.2 snapshot.

### 6.1 Import classes

A future migration design should classify each imported field/evidence item as one of:

- **Preserved:** Meaning and provenance remain exact.
- **Mapped with provenance:** A new field is populated but clearly marked as derived from legacy evidence, with source field and transformation recorded.
- **Unresolved legacy:** Original evidence is retained, but v2.3 semantics cannot be asserted.
- **Rejected/loss report:** Conversion cannot safely represent the source without material semantic loss.

Do not use a generic “best effort” conversion that fills missing evidence with plausible defaults.

### 6.2 Migration report requirements

A future migration report should include:
- source format version and source artifact identity;
- migration tool/version and migration event identity;
- every source field consumed and target field populated;
- fields preserved as legacy/unresolved;
- assumptions (ideally none) and prohibited inferences avoided;
- records rejected or quarantined, with reasons;
- semantic-loss summary;
- whether the output is eligible for comparison or approval (default: no, until independently validated).

### 6.3 Comparison and approval status

A migrated artifact must not become an approved baseline solely because conversion succeeded. Legacy evidence lacking authoritative cluster identity, raw ACL state, or source-specific visibility must remain visibly incomplete and must not participate in comparisons that require those facts.

### 6.4 Downgrade

A v2.3-to-v2.2 export cannot claim equivalence if it loses cluster identity, raw ACL state/value, source-specific visibility, request provenance, cluster scope, or effective inquiry linkage. The default should be to reject equivalent downgrade. A separately approved lossy report may be considered but must be clearly labelled non-equivalent.

## 7. Architecture acceptance checklist

Before accepting the schema architecture, reviewers must confirm:

- [ ] CONS-01-A has an evidence-backed accepted outcome.
- [ ] CONS-01-B has an evidence-backed accepted outcome.
- [ ] The actual supported server version and collector source visibility contract are verified through separately authorized means.
- [ ] The initial scope (ACL evidence only versus separately approved inventory) is explicit.
- [ ] The dedicated evidence-area versus generic-collection extension choice is accepted with rationale.
- [ ] All request, observation, raw ACL, expansion, role-resolution and effective-inquiry semantics are specified.
- [ ] Cluster-shared scope and portable identity rules are explicit.
- [ ] Cross-major comparison policy is explicit.
- [ ] Migration import classes, report, approval status and downgrade policy are accepted.
- [ ] v2.2 compatibility assessment is refreshed against the final decisions.
- [ ] The v2.3 field contract is reconciled with capture requirements, decision records and traceability matrix.
- [ ] Reviewer, decision date, evidence references and compatibility impact are recorded.

Until all applicable items are satisfied, the v2.3 schema architecture remains proposed and JSON Schema drafting remains blocked.

## 8. Work that can continue before decisions

Documentation-only work may continue on:
- reconciling terminology and cross-document references;
- maintaining the evidence/decision traceability matrix;
- documenting acceptance criteria and unresolved evidence;
- preparing a migration report template;
- identifying static compatibility risks.

It must not:
- mark CONS-01-A or CONS-01-B accepted;
- invent cluster identity or driver behavior;
- claim hosted collector visibility;
- draft or modify the v2.3 JSON Schema;
- modify the v2.2 schema;
- implement parser/serializer/tests or install dependencies;
- access live/disposable databases, execute SQL, or modify Supabase;
- edit CI, merge, deploy, or alter production.

The separate RFC 8785 parser approval gate remains blocked. “Continue” authorizes only the established documentation-only scope.

## 9. Current conclusion

The static v2.2 compatibility review is complete and recorded separately. The final v2.3 architecture is not frozen. The recommended dedicated CONS-01 evidence area and loss-aware migration/reporting policy remain proposals. CONS-01-A, CONS-01-B, collector visibility, driver semantics, and the final migration decision remain unresolved.

## 10. Related documents

- [CONS-01 v2.2 Snapshot Compatibility Assessment](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-V2.2-COMPATIBILITY-ASSESSMENT.md)
- [CONS-01 Parameter ACL Schema Design Proposal](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-SCHEMA-DESIGN-PROPOSAL.md)
- [CONS-01 Decision Records and Acceptance Checklist](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-DECISION-RECORDS-AND-ACCEPTANCE-CHECKLIST.md)
- [CONS-01 Parameter ACL Capture Requirements](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-CAPTURE-REQUIREMENTS.md)
- [Requirements-to-Test Traceability Matrix](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-REQUIREMENTS-TO-TEST-TRACEABILITY-MATRIX.md)
- [Open Decisions and Stop Conditions](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-OPEN-DECISIONS-AND-STOP-CONDITIONS.md)
