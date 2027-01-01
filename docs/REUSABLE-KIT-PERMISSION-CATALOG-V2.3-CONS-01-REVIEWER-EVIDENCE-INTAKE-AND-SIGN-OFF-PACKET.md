# v2.3 CONS-01 — Reviewer Evidence Intake and Decision Sign-off Packet

**Status:** Reviewer intake template; no decisions accepted.
**Target branch:** `product-kit-foundation`
**Scope:** Documentation only. This packet does not authorize live verification, collector or application code, SQL, tests, schema, CI, Supabase/database access, production changes, merge, or deployment.

## 1. Purpose

Use this packet to collect the minimum evidence and record an explicit reviewer outcome for CONS-01-A and CONS-01-B. The decisions are independent: accepting one does not accept the other.

This packet consolidates the acceptance requirements from the existing Decision Records and Acceptance Checklist and the Evidence-to-Acceptance Gap Review. It is an intake aid, not evidence that any requirement has been met.

## 2. Submission rules

For every submitted artifact, record:

- Evidence ID and stable artifact reference.
- Evidence class: provider/platform contract, official product documentation, static source review, runtime observation, driver/serialization test, or reviewer decision.
- Issuing system and exact version/build.
- Date collected and responsible actor.
- Exact claim the artifact supports.
- Limitations and claims it does not support.
- Integrity reference/digest where appropriate.
- Reviewer and disposition.

Do not substitute public PostgreSQL documentation for evidence of hosted Supabase access, actual collector behavior, or driver serialization. Do not treat a proposed source map or unexecuted test plan as runtime evidence.

## 3. CONS-01-A — Logical cluster-source identity

**Decision question:** What authoritative identifier and lifecycle contract determine whether two parameter-ACL captures came from the same logical PostgreSQL cluster source?

**Candidate recommendation for review only:** a collector-managed immutable source UUID provisioned by a trusted deployment/connection registry; retain PostgreSQL `system_identifier` separately as optional diagnostic lineage evidence where available and authorized.

### Required evidence intake

| Evidence ID | Required artifact / claim | Minimum acceptance test | Submission |
|---|---|---|---|
| A-E1 | Named issuing authority and exact identifier field/format | Authority is identifiable; field is machine-readable and unambiguous | OPEN |
| A-E2 | Uniqueness, persistence, immutability and access-control contract | No ordinary recapture reassigns identity; unauthorized clients cannot choose or overwrite it | OPEN |
| A-E3 | Primary, physical replica and failover lifecycle | Same logical cluster members share identity under explicitly defined conditions | OPEN |
| A-E4 | Clone, restore, fork, PITR and migration lifecycle | Independent copies receive/retain identity according to explicit, non-ambiguous rules | OPEN |
| A-E5 | Rename, transfer, recreation and project lifecycle | Each transition has a defined retain/rotate rule | OPEN |
| A-E6 | Missing, inaccessible, malformed or contradictory ID behavior | Capture is retained as unpaired evidence; portable cross-capture matching is disabled | OPEN |
| A-E7 | Privacy/export review and optional `system_identifier` role | Export exposure and diagnostic-only/corroboration role are explicitly decided | OPEN |

### Reviewer decision record — leave unresolved until completed

- Outcome: **OPEN**
- Selected authoritative identifier:
- Issuing authority and contract reference:
- UUID provisioning and access-control mechanism:
- Primary/replica/failover rule:
- Clone/restore/fork/PITR/migration rule:
- Rename/transfer/recreation rule:
- Missing or contradictory ID behavior:
- Role of `system_identifier`:
- Alternatives rejected and reasons:
- Evidence IDs reviewed:
- Known limitations:
- Compatibility/migration impact:
- Reviewer:
- Decision date:
- Explicit acceptance statement:

**Fail-closed rule pending decision:** absent an authoritative, lifecycle-defined source ID, do not match parameter-ACL records across captures. Do not derive identity from database name, hostname, project slug/reference, or OID.

## 4. CONS-01-B — Raw `paracl` representation

**Decision question:** What representation and state contract preserves the source `pg_parameter_acl.paracl` value independently from expanded ACL entries, while distinguishing SQL NULL, empty array, populated array and unavailable evidence?

**Candidate recommendation for review only:** preserve the exact server-returned textual representation (candidate `paracl::text`) as opaque evidence, with a separate explicit state discriminator. This is textual-output preservation, not PostgreSQL internal binary preservation.

### Required evidence intake

| Evidence ID | Required artifact / claim | Minimum acceptance test | Submission |
|---|---|---|---|
| B-E1 | Exact server-side representation and supported PostgreSQL versions | Expression, output semantics and version scope are explicit | OPEN |
| B-E2 | Exact driver and version; transport/serialization contract | SQL NULL remains distinct from empty array after driver decoding and serialization | OPEN |
| B-E3 | SQL NULL fixture | Observed row with SQL NULL is represented as `null`, not missing row or empty | OPEN |
| B-E4 | Empty-array fixture | Observed row with empty ACL array is represented as `empty` | OPEN |
| B-E5 | Populated-array fixtures | Exact source output is retained, including multiple items, quoting and escaping | OPEN |
| B-E6 | Raw-to-expanded reconciliation | Each expanded entry references one raw parent; grantor, grantee, PUBLIC, privilege and grantability reconcile | OPEN |
| B-E7 | Ordering and cross-major policy | Ordering guarantees and byte/text comparison limits are explicit; no unsupported portability claim | OPEN |
| B-E8 | Unavailable and missing-row semantics | Unavailable raw evidence is incomplete; no catalog row is a separate request outcome | OPEN |

### Reviewer decision record — leave unresolved until completed

- Outcome: **OPEN**
- Selected representation:
- Exact source expression:
- State discriminator and semantics:
- PostgreSQL major versions/builds:
- Driver and version:
- SQL NULL fixture reference:
- Empty-array fixture reference:
- Populated-array fixture references:
- Encoding and escaping contract:
- Ordering contract:
- Raw-to-expanded reconciliation rule:
- Missing catalog row semantics:
- Cross-major comparison policy:
- Alternatives rejected and reasons:
- Evidence IDs reviewed:
- Known limitations:
- Reviewer:
- Decision date:
- Explicit acceptance statement:

**Fail-closed rule pending decision:** if the driver or serialization layer collapses SQL NULL and empty array, the representation is not acceptable. Mark raw evidence unavailable/incomplete rather than infer a state. Zero expanded rows do not prove NULL or empty. A missing catalog row is not an ACL value and does not prove that a runtime parameter is absent.

## 5. Cross-cutting prerequisites (not satisfied by A/B alone)

| Gate | Required closure evidence | Current status |
|---|---|---|
| Supported server and collector | Exact PostgreSQL version/build, collector version/source provenance and collector role | UNVERIFIED |
| Source-specific visibility | Authorized evidence that the exact collector role can see the complete `pg_parameter_acl` source, with count/scope basis | UNVERIFIED |
| Cluster scope | Contract reflects that `pg_parameter_acl` is cluster-shared, not database-local | DOCUMENTED; runtime unverified |
| Request versus canonical name | Preserve caller input and server-stored `parname` separately; link only with source evidence | PROPOSED |
| No-row semantics | Query success plus complete source visibility required; no-row never means parameter absent | PROPOSED |
| Role and ACL expansion | Explicit OID/name resolution, PUBLIC handling, grantor/grantee, SET/ALTER SYSTEM and grantability | PROPOSED |
| Effective inquiries | Separate inquiry provenance; never infer direct grants from effective results | PROPOSED |
| Architecture | Explicitly accept dedicated evidence area or generic collection extension | OPEN |
| Migration and downgrade | Accept loss-aware mapping, report, eligibility and non-equivalent/rejected downgrade rules | PROPOSED |
| Cross-major comparison | Version matrix and canonicalization/alias equivalence policy | OPEN |

No gate in this table is accepted by completion of this packet.

## 6. Reviewer disposition

For each decision, choose exactly one outcome in the repository record:

- **ACCEPTED** — all required evidence is attached/referenced, limitations are explicit, and the reviewer signs the exact decision.
- **DEFERRED** — the decision is intentionally postponed; affected implementation remains blocked.
- **REJECTED** — candidate direction is rejected with rationale; a replacement decision is required.
- **OPEN** — evidence or reviewer decision is incomplete.

Do not mark a decision accepted based on a proposal, public documentation alone, an unexecuted test plan, or an unverified assumption.

### Final sign-off

| Field | CONS-01-A | CONS-01-B |
|---|---|---|
| Outcome | OPEN | OPEN |
| Evidence package complete | NO | NO |
| Limitations documented | PENDING | PENDING |
| Reviewer authorized | NOT RECORDED | NOT RECORDED |
| Decision date | NOT RECORDED | NOT RECORDED |
| Explicit acceptance | NOT GRANTED | NOT GRANTED |

## 7. Stop conditions

Stop and leave the affected decision open if:

1. The identifier issuer or clone/restore/fork lifecycle is ambiguous.
2. Source identity is inferred from a database name, hostname, project slug/reference or OID without an accepted authority contract.
3. SQL NULL and empty array collapse at any transport or serialization boundary.
4. Raw ACL evidence is reconstructed from expanded rows.
5. A no-row outcome is emitted without proven complete source-specific visibility.
6. Missing ACL rows are treated as proof that a runtime parameter is absent.
7. Cross-major textual equivalence is asserted without a supported version policy.
8. The packet is treated as authorization for live database access, SQL, tests, code, schema, CI, Supabase, production, merge or deployment.

## 8. Current disposition

- CONS-01-A: **OPEN**; collector-managed UUID remains a candidate only.
- CONS-01-B: **OPEN**; opaque server text plus explicit state remains a candidate only.
- Actual collector/driver evidence: **NOT OBTAINED**.
- Source-specific visibility: **UNVERIFIED**.
- Architecture and migration policy: **NOT ACCEPTED**.
- v2.3 JSON Schema: **NOT DRAFTED**.
- RFC 8785 parser implementation: **BLOCKED pending exact separate approval**.
- No SQL, database/Supabase access, executable code, tests, CI, production changes, merge or deployment performed by this work.

## 9. Related records

- [Decision Records and Acceptance Checklist](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-DECISION-RECORDS-AND-ACCEPTANCE-CHECKLIST.md)
- [Evidence-to-Acceptance Gap Review](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-EVIDENCE-TO-ACCEPTANCE-GAP-REVIEW.md)
- [Cluster Identity and Raw ACL Evidence Assessment](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-CLUSTER-IDENTITY-AND-RAW-ACL-EVIDENCE-ASSESSMENT.md)
- [Parameter ACL Schema Design Proposal](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-SCHEMA-DESIGN-PROPOSAL.md)
- [Migration Report Specification](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-MIGRATION-REPORT-SPECIFICATION.md)
- [Open Decisions and Stop Conditions](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-OPEN-DECISIONS-AND-STOP-CONDITIONS.md)

**Conclusion: REVIEWER INTAKE TEMPLATE COMPLETE; CONS-01-A AND CONS-01-B REMAIN OPEN.**
