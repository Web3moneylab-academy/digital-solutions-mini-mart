# v2.3 CONS-01 — Decision Records and Acceptance Checklist

**Status:** Proposed decision-record packet; no decisions accepted.
**Target branch:** `product-kit-foundation`
**Scope:** Documentation only. This document does not authorize schema drafting, collector implementation, SQL, database access, tests, CI, Supabase, production changes, merge, or deployment.

## 1. Purpose and decision boundary

The CONS-01 evidence assessment identified two decisions that must be made before a v2.3 parameter-ACL schema can be drafted:

1. The logical source identity used to compare cluster-shared parameter ACL evidence across captures.
2. The representation and state contract used to preserve the source `pg_parameter_acl.paracl` value.

The candidate directions below are recommendations for review. They are not accepted defaults. An authorized reviewer must complete the decision record, attach evidence, and explicitly accept or defer each item. One decision must not be treated as implicitly resolving the other.

## 2. Decision CONS-01-A — Logical cluster-source identity

**Exact question:** What authoritative identifier and lifecycle contract determine whether two parameter-ACL captures came from the same logical PostgreSQL cluster source?

**Candidate recommendation:** A collector-managed immutable source UUID, provisioned through a trusted deployment/connection registry, with PostgreSQL `system_identifier` retained separately as optional diagnostic lineage evidence when available and authorized.

### Alternatives to evaluate

| Option | Potential benefit | Required proof / unresolved risk |
|---|---|---|
| PostgreSQL `system_identifier` alone | Server-generated cluster-level signal | Clone, restore, fork, PITR and provider-migration behavior; hosted-role access; uniqueness semantics for the intended comparison |
| Provider-issued project/instance identifier | May map to a managed service instance | Provider's documented lifecycle, restore/fork semantics, and whether it identifies a database cluster or a broader project |
| Collector-managed immutable UUID | Explicit logical identity independent of database names and local OIDs | Trusted provisioning, persistence, access control, uniqueness, clone/fork rotation and replica/failover rules |
| Composite provider ID plus system identifier | Corroborates provider and server lineage | Composite lifecycle and behavior when either component changes or is unavailable |

### Required acceptance evidence

- [ ] Name the authoritative issuing authority and the exact identifier field.
- [ ] Define uniqueness, persistence, immutability, and access-control guarantees.
- [ ] Define whether primary, physical replicas, and failover targets share one logical source identity.
- [ ] Define when physical clone, logical fork, backup restore, PITR, and project migration retain or rotate identity.
- [ ] Define behavior for renamed projects, recreated projects, and transferred projects.
- [ ] Define behavior when the authoritative ID is missing, inaccessible, malformed, or contradictory.
- [ ] Prohibit deriving identity from database name, hostname, project slug, or OID unless separately proven and accepted.
- [ ] Define whether optional `system_identifier` is diagnostic only or has a formally specified corroboration role.
- [ ] Review export/privacy implications.
- [ ] Specify matching behavior: without an authoritative source ID, cross-capture portable matching is disabled rather than guessed.
- [ ] Record evidence sources, supported platform/version, reviewer, date, and compatibility impact.

**Proposed safe default pending decision:** no authoritative source ID means no cross-capture match. Do not synthesize or silently substitute an identifier.

### Decision record (leave unresolved until reviewed)

- Outcome: **OPEN**
- Chosen identifier:
- Issuing authority:
- Lifecycle rule:
- Replica/failover rule:
- Clone/restore/fork/PITR/migration rule:
- No-ID behavior:
- Alternatives rejected and rationale:
- Evidence references:
- Compatibility/migration impact:
- Required verification:
- Reviewer:
- Decision date:

## 3. Decision CONS-01-B — Raw parameter ACL representation

**Exact question:** What representation and state contract preserves the source `paracl` value independently from normalized ACL entries, while distinguishing SQL NULL, an empty ACL array, a populated ACL array, and unavailable evidence?

**Candidate recommendation:** Preserve the exact server-returned textual representation of `paracl` (candidate expression `paracl::text`) as an opaque value, alongside an explicit state discriminator. Do not claim preservation of PostgreSQL's internal binary representation.

### Alternatives to evaluate

| Option | Potential benefit | Required proof / unresolved risk |
|---|---|---|
| Opaque `paracl::text` plus explicit state | Simple source envelope; preserves the server's textual output | Driver behavior, escaping, version-specific formatting and exact retention must be verified |
| Ordered JSON array of exact per-item ACL text plus explicit state | Makes individual items inspectable and can retain order | Exact extraction/serialization contract and SQL NULL versus empty distinction must be proven |
| Expanded `aclexplode` rows only | Convenient normalized privilege model | Insufficient as the sole raw evidence; cannot replace independent source envelope |
| Client-side reconstruction | May appear portable | Reconstructs rather than preserves source; reject as raw evidence |

### Required state semantics

| State | Meaning | Required safeguard |
|---|---|---|
| `null` | Observed catalog row; source ACL column is SQL NULL | Must not be inferred from missing row |
| `empty` | Observed catalog row; source ACL is an empty array | Must not be inferred from zero expanded rows alone |
| `populated` | Observed catalog row; source ACL contains one or more items | Preserve exact source representation and independently reconcile expansion |
| `unavailable` | Row observed, but raw source value could not be preserved | Capture is incomplete for raw-evidence purposes |
| no row | No catalog row observed under the recorded request/visibility conditions | Not an ACL value and not proof that the parameter does not exist |

### Required acceptance evidence

- [ ] State the exact server-side representation method and PostgreSQL major-version scope.
- [ ] Prove driver-level distinction between SQL NULL and empty array.
- [ ] Preserve exact server-returned text or exact ordered element text without client parsing, normalization, sorting, or reconstruction.
- [ ] Provide version-specific fixtures for NULL, empty, populated, and unavailable states, or document a verified reason a state cannot occur.
- [ ] Include fixtures for PUBLIC, grantor/grantee, quoted and escaped role names, grant options, and SET/ALTER SYSTEM privileges.
- [ ] Define how source ordering is retained and how normalized expansion is reconciled.
- [ ] Ensure expanded ACL rows never replace or overwrite raw source evidence.
- [ ] Define behavior for missing catalog rows separately from observed rows with NULL or empty ACL.
- [ ] Define cross-major compatibility and whether raw textual values are compared byte-for-byte or treated as version-scoped evidence.
- [ ] Record exact collector/driver versions, evidence, reviewer, date, and limitations.

**Proposed safe default pending decision:** if raw state cannot be preserved, record `unavailable` and mark the raw ACL evidence incomplete. Never substitute zero expanded rows for raw source evidence.

### Decision record (leave unresolved until reviewed)

- Outcome: **OPEN**
- Representation selected:
- State discriminator and semantics:
- Server-side expression/encoding:
- Driver and version:
- PostgreSQL major versions:
- Ordering contract:
- Raw-to-expanded reconciliation:
- Missing-row semantics:
- Cross-major comparison policy:
- Alternatives rejected and rationale:
- Evidence references:
- Required verification:
- Reviewer:
- Decision date:

## 4. Dependency order and stop conditions

1. Resolve CONS-01-A and CONS-01-B independently.
2. Resolve the collector's actual source visibility and supported hosted PostgreSQL version without assuming public PostgreSQL documentation proves hosted-platform access.
3. Only after both decisions are accepted, update the parameter-ACL schema design proposal and perform a field-level v2.2 compatibility review.
4. Only after that review, and under separate authorization, draft a v2.3 JSON Schema.
5. Collector SQL, live or disposable database access, Supabase checks, executable tests, CI changes, parser implementation, production changes, merge, and deployment each remain outside this document's authorization.

## 5. Current project status

- CONS-01-A: **Open**; collector-managed UUID is a candidate recommendation only.
- CONS-01-B: **Open**; opaque server text plus explicit state is a candidate recommendation only.
- Hosted collector access and driver semantics: **Not verified**.
- v2.3 JSON Schema: **Not drafted or accepted**.
- v2.2 schema: **Unchanged**.
- No SQL or database query was executed for this decision packet.
- The separate RFC 8785 parser approval gate remains blocked.

## 6. Related documents

- [CONS-01 cluster identity and raw ACL evidence assessment](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-CLUSTER-IDENTITY-AND-RAW-ACL-EVIDENCE-ASSESSMENT.md)
- [CONS-01 parameter ACL schema design proposal](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-SCHEMA-DESIGN-PROPOSAL.md)
- [CONS-01 parameter ACL schema gap analysis](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-SCHEMA-GAP-ANALYSIS.md)
- [CONS-01 parameter ACL capture requirements](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-CAPTURE-REQUIREMENTS.md)
- [Open decisions and stop conditions](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-OPEN-DECISIONS-AND-STOP-CONDITIONS.md)
- [Requirements-to-test traceability matrix](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-REQUIREMENTS-TO-TEST-TRACEABILITY-MATRIX.md)


## 7. Architecture and migration dependency review

The [CONS-01 Architecture and Migration Dependency Review](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-ARCHITECTURE-AND-MIGRATION-DEPENDENCY-REVIEW.md) documents the dependency order after CONS-01-A and CONS-01-B.

The key sequencing rule is that A and B must be accepted independently; actual source-specific collector visibility and driver semantics must then be evidenced; request/observation, raw/expanded ACL, role-resolution and effective-inquiry semantics must be finalized; only then can the architecture and loss-aware migration contract be frozen and the compatibility review refreshed. JSON Schema drafting remains a later, separately authorized step.

The dedicated v2.3 CONS-01 evidence-area design is a candidate recommendation only. The alternative of extending generic v2.2-shaped collections remains open. The migration proposal requires explicit classifications for preserved, mapped-with-provenance, unresolved-legacy, and rejected/loss-report evidence. Conversion success does not imply baseline approval.

This section does not change either decision outcome:
- CONS-01-A: **OPEN**.
- CONS-01-B: **OPEN**.
- Hosted collector visibility and driver behavior: **NOT VERIFIED**.
- v2.3 JSON Schema: **NOT DRAFTED**.
