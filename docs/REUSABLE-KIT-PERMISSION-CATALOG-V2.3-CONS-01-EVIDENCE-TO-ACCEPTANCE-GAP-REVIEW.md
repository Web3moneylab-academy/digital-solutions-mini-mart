# v2.3 CONS-01 — Evidence-to-Acceptance Gap Review

**Status:** Documentation-only gap review; no decision accepted and no acceptance gate passed.  
**Target branch:** `product-kit-foundation`  
**Scope:** Static review of checked-in documentation only. No live collector inspection, application-code inspection, database/Supabase access, SQL, driver execution, tests, schema, CI, production, merge, or deployment changes.

## 1. Purpose

This review tests whether each unresolved CONS-01 decision has:

1. a clearly stated question;
2. concrete evidence needed to answer it;
3. an identifiable evidence source or responsible authority;
4. an observable acceptance criterion;
5. a fail-closed behavior if evidence is missing; and
6. a clear authorization boundary.

It does not resolve the decisions. It assesses the quality and completeness of the documented acceptance path.

## 2. Executive finding

The documentation now states the major unresolved decisions and conservative behaviors with reasonable clarity. However, the evidence path is not yet executable as an acceptance process: several requirements name evidence categories without identifying the exact authoritative artifact, who can supply it, how it will be verified, or what constitutes a pass.

**Overall result: NOT READY FOR ACCEPTANCE.**

The principal blockers remain:

- CONS-01-A: authoritative logical cluster-source identity and lifecycle.
- CONS-01-B: exact raw `paracl` representation, including SQL NULL/empty distinction through the actual driver.
- Source capability: actual supported PostgreSQL version, collector role, `pg_parameter_acl` visibility, and completeness proof.
- Architecture: dedicated evidence area versus extension of generic collections.
- Semantic contract: request outcomes, row/no-row distinction, raw-to-expanded reconciliation, role resolution, effective inquiry linkage, and cross-major policy.
- Migration: acceptance of import classifications, report requirements, eligibility, and downgrade behavior.

No live evidence has been collected by this review. A documentation checklist cannot substitute for provider contracts, collector implementation evidence, driver behavior, or a separately authorized disposable-environment verification.

## 3. Evidence-to-acceptance gate matrix

| Gate | Decision/question | Required evidence artifact | Minimum pass condition | Fail-closed behavior | Current status |
|---|---|---|---|---|---|
| G1 | CONS-01-A: what identifies the same logical cluster source? | Authoritative provider/registry contract plus lifecycle decision record | Named issuer and exact identifier; uniqueness, persistence, access control, replica/failover, clone/restore/fork/PITR/migration rules documented and evidenced | Missing/ambiguous ID => unpaired capture; no portable cross-capture match | OPEN |
| G2 | CONS-01-B: how is raw `paracl` preserved? | Version-scoped SQL/source contract and driver-level result evidence, obtained only after authorization | SQL NULL, empty array, populated array, and unavailable states remain distinguishable; exact representation and encoding are specified; raw value is independent of expansion | Any ambiguity => raw evidence unavailable/incomplete; no inferred state | OPEN |
| G3 | What server and collector are in scope? | Supported-version declaration and collector deployment/source provenance | Exact server version/build and collector version/role are recorded for the evidence run | Unknown version or role => source capability unverified | UNVERIFIED |
| G4 | Can collector see the complete parameter ACL source? | Source-specific visibility test plan and authorized results for the exact collector role | Successful query, documented visibility basis, complete count basis, and scope reconciliation | Partial/unknown visibility => no definitive no-row outcomes | UNVERIFIED |
| G5 | Is `pg_parameter_acl` treated as cluster-shared? | PostgreSQL source documentation plus capture-model contract | Cluster scope represented independently from connection database | Database context cannot become parent identity | DOCUMENTED, NOT RUNTIME-VERIFIED |
| G6 | How are requested and observed names distinguished? | Request ledger contract and source-side resolution evidence definition | Exact caller input retained; exact server `parname` retained separately; linkage only with evidence | No source-side linkage => keep unlinked; no client normalization | PROPOSED |
| G7 | What does no row mean? | Query success, source visibility, request identity, and count/completeness contract | No-row outcome allowed only under successful query and proven complete source visibility; never means parameter absent | Unknown/partial/failed => unknown or incomplete | PROPOSED |
| G8 | Can expanded ACL rows be reconciled to raw evidence? | Raw/expansion contract and role/privilege semantics | Each expanded row references one raw parent; grantor, grantee, privilege, grantability and PUBLIC are preserved; counts reconcile | Unreconciled expansion => capture not complete for ACL evidence | PROPOSED |
| G9 | How are effective inquiries linked? | Exact inquiry method contract and input/result provenance | Input, principal, privilege, method, version, status/result preserved; canonical link only when source establishes it | Missing context => unresolved inquiry; never synthesize direct grant | PROPOSED |
| G10 | Which v2.3 architecture is selected? | Architecture decision record with compatibility review | Dedicated area or generic extension selected with invariants, old-consumer risk and rationale explicitly accepted | No schema freeze | OPEN |
| G11 | Is v2.2 migration safe and auditable? | Accepted migration policy plus sample/report acceptance criteria | Field ledger, provenance, losses, rejection, eligibility and downgrade semantics accepted | Unresolved legacy retained; conversion not approved | PROPOSED |
| G12 | Is cross-major comparison meaningful? | Version matrix and alias/canonicalization policy | Supported majors and equivalence/non-equivalence rules explicit | Version-incompatible comparisons blocked or labelled unsupported | OPEN |

## 4. Detailed gaps and required closure evidence

### 4.1 CONS-01-A — Cluster-source identity

**Already documented:** candidate options, recommendation for a collector-managed immutable UUID, optional diagnostic `system_identifier`, no-ID fail-closed behavior, and lifecycle questions.

**Remaining evidence gap:** the current packet does not identify the actual trusted issuer/registry or supply a provider contract that defines clone, restore, fork, PITR, replica, failover, and migration behavior.

**Required closure package:**
- authority name and exact identifier field/format;
- issuer guarantee for uniqueness and persistence;
- permission/access model for assigning and reading it;
- lifecycle transition table for rename, project recreation/transfer, physical replica, failover, clone, restore, fork, PITR and migration;
- conflict and missing-ID behavior;
- evidence reference, version/date, reviewer and decision outcome.

**Acceptance rule:** do not accept an identifier merely because it is stable in ordinary captures. It must have defined behavior when the source is copied or becomes an independent cluster.

### 4.2 CONS-01-B — Raw `paracl` evidence

**Already documented:** opaque textual output plus explicit state is a candidate; expanded ACL rows cannot replace raw evidence; SQL NULL, empty, populated, unavailable, and no-row states are distinct.

**Remaining evidence gap:** no actual Mini-Mart driver result has demonstrated how SQL NULL, an empty `aclitem[]`, and a populated array are delivered and serialized. No exact representation, encoding, escaping, ordering, or cross-major stability contract has been accepted.

**Required closure package:**
- exact source expression/representation under consideration;
- supported PostgreSQL version/build;
- exact driver and version;
- test fixture/result evidence for SQL NULL, empty array, one item, multiple items, special characters/escaping and any supported ordering guarantees;
- proof that the raw value is retained independently of `aclexplode` output;
- explicit statement of whether the contract preserves server text or structured item values, not internal binary storage;
- raw-to-expanded reconciliation rules and failure behavior.

**Acceptance rule:** if the driver or serialization layer collapses NULL and empty, the proposed representation fails until redesigned and evidenced. Do not infer either state from zero expanded rows.

### 4.3 Collector version, role, and source visibility

**Already documented:** PostgreSQL 17.12 is only a target assumption; the source map requires role identification and source-family visibility checks.

**Remaining evidence gap:** exact live supported version, collector release, role identity, effective privileges, query behavior, and source-specific visibility are unknown.

**Required closure package:** a separately authorized test plan identifying the disposable environment, exact collector role, supported version, source-specific query/probe, visibility/count basis, expected result, failure states, and evidence capture. The test must not run against production by implication.

**Acceptance rule:** query success is not proof of complete visibility. Zero rows may be interpreted only after completeness is established for the same source scope.

### 4.4 Semantic and architecture dependencies

The existing proposal needs a final accepted contract for:
- requested input versus server-observed canonical name;
- no-row versus parameter absence;
- row-present raw ACL state versus no catalog row;
- raw ACL versus expanded privilege entries;
- role OID and role-name resolution, including PUBLIC;
- effective privilege inquiry versus direct grant;
- cluster-level uniqueness and database context;
- cross-major canonical-name/alias behavior;
- dedicated evidence-area versus generic collection extension.

**Acceptance rule:** each semantic rule must have at least one positive case, one negative/unknown case, and an explicit prohibited inference. A field name alone is not an acceptance criterion.

### 4.5 Migration and downgrade

**Already documented:** loss-aware classes, field ledger, eligibility separation, and rejection of falsely equivalent downgrade.

**Remaining evidence gap:** no final v2.3 field contract exists, so the mapping matrix cannot yet be frozen. Migration policy also has not been accepted by a reviewer.

**Acceptance rule:** migration acceptance follows—not precedes—CONS-01-A/B, source capability, architecture and semantic decisions. A migrated document defaults to not approved and must not become a comparison baseline solely because conversion succeeded.

## 5. Evidence provenance requirements

Every future acceptance evidence item should record:

- evidence ID and artifact location;
- evidence type (provider contract, source documentation, static code review, runtime test, driver test, or reviewer decision);
- system/product and exact version/build;
- collection date and responsible actor;
- exact claim supported;
- limitations and what it does not prove;
- integrity reference or digest where appropriate;
- reviewer and review outcome.

Do not treat public PostgreSQL documentation as proof of hosted Supabase permissions, deployed collector behavior, or driver serialization. Do not treat a source-map proposal as evidence that a query exists or ran.

## 6. Stop conditions

Stop the CONS-01 acceptance process if any of the following occurs:

1. Cluster identity is inferred from a database name, hostname, project slug/reference, or OID without an accepted authority contract.
2. Driver output cannot distinguish SQL NULL from an empty ACL array.
3. Raw ACL is reconstructed from expanded entries and presented as original source evidence.
4. Global visibility is represented as proof of complete `pg_parameter_acl` visibility.
5. A no-row result is emitted despite incomplete, unknown, failed, or unsupported visibility.
6. A missing ACL row is interpreted as proof that a runtime parameter does not exist.
7. Input spelling is rewritten by client-side normalization or silently replaced with a guessed canonical name.
8. An effective privilege result is represented as a direct ACL grant.
9. Source and target versions have no declared compatibility policy.
10. Migration drops unresolved evidence, suppresses loss, or marks output approved automatically.
11. A v2.3-to-v2.2 export is labelled equivalent despite loss of material v2.3 evidence.
12. A reviewer attempts to use this documentation review as authorization for live database access, SQL, schema, code, tests, CI, production changes, merge, or deployment.

## 7. Acceptance sequence

The recommended order is:

1. Close CONS-01-A and CONS-01-B with separate evidence-backed decisions.
2. Verify the supported server/collector/driver combination through a separately approved disposable-environment plan.
3. Establish source-specific `pg_parameter_acl` visibility and count completeness.
4. Freeze request, observation, raw ACL, expansion, role-resolution and effective-inquiry semantics.
5. Decide dedicated evidence area versus generic-collection extension.
6. Refresh the v2.2 compatibility assessment and field traceability matrix against the accepted decisions.
7. Accept migration report, import classifications, eligibility and downgrade policy.
8. Complete architecture/field-contract review.
9. Only then consider separate explicit authorization to draft the v2.3 JSON Schema.
10. Parser implementation, tests, dependency, CI, database, Supabase, production, merge and deployment each remain subject to their own authorization boundaries.

This sequence does not grant permission to perform any live verification or implementation step.

## 8. Current disposition

| Area | Disposition |
|---|---|
| Documentation coverage | Improved; still proposal-level |
| CONS-01-A | Open |
| CONS-01-B | Open |
| Live collector/driver evidence | Not obtained |
| Source visibility | Unverified |
| Architecture choice | Not accepted |
| Migration policy | Proposed |
| v2.3 JSON Schema | Not drafted |
| Parser implementation | Blocked pending exact approval |
| Production/database/Supabase changes | None |

## 9. Related documents

- [Decision Records and Acceptance Checklist](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-DECISION-RECORDS-AND-ACCEPTANCE-CHECKLIST.md)
- [Collector Source-Map Audit](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-COLLECTOR-SOURCE-MAP-AUDIT.md)
- [Parameter ACL Capture Requirements](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-CAPTURE-REQUIREMENTS.md)
- [Cluster Identity and Raw ACL Evidence Assessment](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-CLUSTER-IDENTITY-AND-RAW-ACL-EVIDENCE-ASSESSMENT.md)
- [Migration Report Specification](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-MIGRATION-REPORT-SPECIFICATION.md)
- [v2.2-to-v2.3 Field Traceability Matrix](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-V2.2-TO-V2.3-FIELD-TRACEABILITY-MATRIX.md)
- [Architecture and Migration Dependency Review](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-ARCHITECTURE-AND-MIGRATION-DEPENDENCY-REVIEW.md)
- [Open Decisions and Stop Conditions](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-OPEN-DECISIONS-AND-STOP-CONDITIONS.md)

**Conclusion: NOT READY FOR ACCEPTANCE. Documentation-only review complete; all unresolved decisions remain open.**
