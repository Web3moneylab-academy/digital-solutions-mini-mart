# Mini-Mart Permission Catalog v2.3 — Open Decisions and Stop Conditions

**Status:** Documentation-only decision register.
**Target branch:** `product-kit-foundation`
**Scope:** v2.3 permission-catalog identity and offline verification planning.
**Authority:** This register records unresolved design questions; it does not approve implementation or production changes.

## 1. How to use this register

Each item must be resolved with explicit evidence before the affected behavior is implemented or accepted. A proposal is not a decision. Do not silently choose a default merely to unblock coding.

Decision states:
- **Open** — evidence or agreement is missing.
- **Proposed** — a candidate direction exists but has not been accepted.
- **Accepted** — decision and rationale are recorded by an authorized reviewer.
- **Deferred** — explicitly excluded from the current implementation scope.
- **Blocked** — implementation must stop until the issue is resolved.

No item in this initial register is marked accepted.

## 2. Canonical identity decisions

| ID | Topic | Current position | Evidence needed | State |
|---|---|---|---|---|
| ID-01 | Identity schema versioning | Structured typed identity is the design direction | Final schema contract, compatibility/versioning rules, and rejection behavior for unknown versions | Proposed |
| ID-02 | Supported relation families | Candidate families are documented | Confirm supported PostgreSQL versions and catalog mapping for each family | Proposed |
| ID-03 | Supported type families | Base, domain, enum, composite, range, multirange, pseudo, and structured arrays are documented as candidates | Verify catalog behavior and unsupported/extension-defined edge cases across supported versions | Proposed |
| ID-04 | Array identification | `typelem` alone is insufficient; array-handler evidence is required | Confirm exact catalog fields and behavior for built-in, domain-over-array, and extension-defined types | Proposed |
| ID-05 | Routine identity | Routine kind plus ordered input argument type identities | Confirm procedure/function/aggregate/window distinctions and treatment of polymorphic and variadic signatures | Proposed |
| ID-06 | Parameter names | Preserve server-reported spelling where identity requires a name | Define behavior for unnamed parameters and server-version differences without inventing normalization | Open |
| ID-07 | Column identity | Full parent relation identity plus exact column name | Confirm behavior for dropped columns, inherited columns, and partition-related catalog representations | Proposed |
| ID-08 | Large objects | No portable logical identity is currently claimed; OID is source-local evidence | Confirm whether v2.3 reports them as source-local-only or excludes them from identity comparison | Proposed |
| ID-09 | Unicode handling | No trimming, case folding, or Unicode normalization | Confirm accepted string domain and JCS escaping/conformance tests for non-ASCII identifiers | Proposed |
| ID-10 | Digest contract | RFC 8785 canonical UTF-8 bytes followed by SHA-256 | Finalize identity envelope, algorithm field, digest representation, and version migration behavior | Proposed |

## 3. Source and comparison scope

| ID | Topic | Current position | Evidence needed | State |
|---|---|---|---|---|
| SRC-01 | Database identity | Distinct from capture identity | Define authoritative database identity source and lifecycle across restore/clone operations | Open |
| SRC-02 | Capture identity | Source-local evidence; must prevent cross-capture OID confusion | Define capture creation, persistence, and comparison matching rules | Proposed |
| SRC-03 | OID handling | OIDs are source-local join/evidence keys, not portable identity | Verify no OID leaks into portable digest inputs | Proposed |
| SRC-04 | Comparison scope | Comparison scope must be explicit and validated | Define scope serialization and behavior when source scope differs | Open |
| SRC-05 | Extension objects | Extension-defined catalog objects may have version-specific behavior | Define supported coverage and explicit unsupported result categories | Open |

## 4. Semantic evidence kept outside identity

| ID | Topic | Current position | Evidence needed | State |
|---|---|---|---|---|
| SEM-01 | Collation | Tracked as semantic evidence, excluded from identity | Confirm comparison/reporting semantics and whether collation changes require drift findings | Proposed |
| SEM-02 | Variadic metadata | Tracked separately from routine identity | Define which variadic changes are semantic drift and how they appear in reports | Proposed |
| SEM-03 | Defaults and generated expressions | Not part of the current identity digest design | Decide which properties belong in semantic comparison and define stable evidence format | Open |
| SEM-04 | Ownership and ACLs | Separate permission evidence, not object identity | Define the boundary between identity matching and privilege comparison | Proposed |

## 5. Implementation and verification gates

| ID | Gate | Required before proceeding | State |
|---|---|---|---|
| GATE-01 | Authorization | Exact explicit approval for parser, offline tests, and pinned development dependency on `product-kit-foundation` only | Blocked |
| GATE-02 | Dependency provenance | Verify package artifact checksum, source, and license | Open |
| GATE-03 | JCS conformance | Upstream RFC 8785 vectors, including UTF-16 property ordering, pass | Open |
| GATE-04 | Project vectors | Original and expanded vectors V4–V10 pass | Open |
| GATE-05 | Negative cases | All documented rejection vectors pass | Open |
| GATE-06 | Isolation | Tests run without network, database, Supabase credentials, or secrets | Open |
| GATE-07 | Regression | Existing v2.2 suite remains unchanged and passes | Open |
| GATE-08 | Diff boundary | Exact final diff stays within separately approved file allowlist | Open |
| GATE-09 | Production boundary | No SQL, migrations, production data/configuration, merge, or deployment | Mandatory prohibition |

## 6. Explicitly out of scope for the current v2.3 parser task

The following are not to be bundled into the isolated canonical-identity implementation:
- Database collector SQL or catalog queries.
- Permission grants, revokes, role membership, ACL remediation, or default ACL changes.
- Supabase project configuration or production data changes.
- Application migrations or schema changes.
- v2.2 refactoring or behavior changes.
- CI workflow edits unless separately reviewed and explicitly approved.
- Merge, deployment, publication, or paid infrastructure.

These areas require their own design review and separate authorization.

## 7. Required decision record format

For each resolved item, record:
1. Decision ID and exact question.
2. Chosen outcome.
3. Alternatives considered.
4. Evidence and source versions.
5. Compatibility and migration impact.
6. Tests required.
7. Reviewer and decision date.
8. Any explicit deferral or limitation.

Do not change a status to **Accepted** without the decision rationale and evidence.

## 8. Current conclusion

The identity model is substantially documented, but several catalog edge cases and comparison semantics remain open. The parser implementation remains blocked by the explicit approval gate. This register creates no authority to install dependencies, edit executable files, change CI, access a database, run SQL, modify Supabase, or touch production.

## 9. CONS-01 — Configuration-parameter ACL capture

**State: Proposed; not accepted.**

The proposed source is cluster-shared `pg_parameter_acl`. The exact captured `parname` is the proposed comparison key; no client-side normalization is permitted. The catalog is not a runtime parameter inventory, and a missing row cannot establish parameter absence.

Evidence and capture requirements now specify preservation of raw `paracl`, cluster-level scope, NULL/empty/absent/incomplete distinctions, ACL expansion (grantor, grantee, privilege, grantability), PUBLIC representation, SET and ALTER SYSTEM privileges, and independent `has_parameter_privilege` inquiries.

Still open: actual collector interface/query, hosted Supabase version and visibility, cluster identity/lifecycle, snapshot schema support, cross-major alias policy, and effective-privilege principal matrix. See [CONS-01 Parameter ACL Capture Requirements](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-CAPTURE-REQUIREMENTS.md).

This entry does not approve SQL, live catalog access, parser implementation, tests against a live database, Supabase changes, CI edits, merge, or deployment.


## 10. CONS-01 — v2.2 snapshot-schema gaps

A documentation-only comparison of the v2.2 JSON Schema and design contract against the proposed parameter ACL capture requirements identified unresolved gaps:

- No explicit cluster identity/lifecycle field for cluster-shared parameter ACL evidence.
- `scope.parameter_names` does not distinguish requested names, observed canonical ACL-row names, and names confirmed by an independent parameter inventory.
- The ACL provenance enum does not separately express every required row-presence and raw ACL state, including an explicit empty ACL state.
- Per-entry `source_acl` cannot independently preserve raw ACL evidence when no expanded entry exists.
- Global capture visibility does not alone prove visibility/completeness of `pg_parameter_acl`.
- Generic object inventory does not explicitly identify cluster-shared source scope.
- Effective inquiry tuples need stronger provenance linking the inquiry input to the canonical parameter identity, without conflating effective privileges with direct grants.

See [CONS-01 Parameter ACL Snapshot-Schema Gap Analysis](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-SCHEMA-GAP-ANALYSIS.md).

**State: Open.** No v2.3 JSON Schema has been drafted or accepted. The v2.2 schema remains unchanged. A conservative design should model parameter ACL evidence only unless a separately specified parameter-inventory capability is approved. Cluster identity, requested/observed-name semantics, raw ACL states, source-level visibility, cluster-scope keys and effective-inquiry linkage must be decided before schema drafting.

This remains documentation-only. No parser, serializer, tests, SQL, database, Supabase, production, CI, merge, or deployment work is authorized by this entry.

### 10. CONS-01 — cluster identity and raw ACL evidence assessment

The follow-up evidence assessment records PostgreSQL's documented cluster-shared `pg_parameter_acl` scope and evaluates `pg_control_system().system_identifier` as a candidate diagnostic. It does not accept that value as the sole portable cluster identity. A collector-managed immutable source UUID is recommended for review, with clone/restore/fork lifecycle rules still required.

For raw `paracl`, the assessment recommends retaining an opaque server-returned textual representation with a separate NULL/empty/populated/unavailable state. The exact collector and driver behavior remains unverified; no SQL or database check was run.

**State: Proposed; not accepted.** See [CONS-01 Cluster Identity and Raw ACL Evidence Decision Assessment](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-CLUSTER-IDENTITY-AND-RAW-ACL-EVIDENCE-ASSESSMENT.md).

## 11. CONS-01-A / CONS-01-B — explicit decision records

The evidence assessment has been converted into two independent review decisions:

| Decision ID | Exact question | Candidate recommendation | State |
|---|---|---|---|
| CONS-01-A | What authoritative identifier and lifecycle contract establish that captures came from the same logical PostgreSQL cluster source? | Collector-managed immutable source UUID; optional `system_identifier` as separate diagnostic lineage evidence | Open; not accepted |
| CONS-01-B | What representation and state contract preserves source `paracl` independently from expanded ACL entries? | Opaque server-returned textual representation plus explicit NULL/empty/populated/unavailable state | Open; collector/driver behavior unverified |

The review worksheet is [CONS-01 Decision Records and Acceptance Checklist](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-DECISION-RECORDS-AND-ACCEPTANCE-CHECKLIST.md). The recommendations must not be treated as defaults or used to draft the v2.3 JSON Schema until both decisions are separately accepted with the required evidence.

Additional stop conditions:
- Do not substitute database name, hostname, project slug, or OID for an authoritative cluster-source identifier.
- Without an authoritative source ID, disable cross-capture portable matching rather than guessing.
- Do not infer SQL NULL or an empty ACL from a missing catalog row or zero expanded rows.
- Do not claim raw ACL completeness when the source value is unavailable or reconstructed by the client.
- Do not treat public PostgreSQL documentation as proof that the hosted collector role can access the relevant source.
- Keep v2.2 schema unchanged until the decisions and field-level compatibility review are accepted.

No live database, Supabase, SQL, collector, driver, or CI verification was performed. These additions remain documentation-only.

## 12. CONS-01 collector source-map audit findings

The documentation-only audit confirms that the source map describes the intended `pg_parameter_acl` source, cluster-shared scope, raw ACL evidence requirement, and conservative visibility principles. It does not establish the deployed collector behavior, live PostgreSQL version, actual collector role, hosted catalog visibility, driver handling, or authoritative cluster-source identity.

See [CONS-01 Collector Source-Map Audit](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-COLLECTOR-SOURCE-MAP-AUDIT.md).

The audit does not resolve CONS-01-A or CONS-01-B. Both remain open. Do not treat PostgreSQL 17.12 as a verified live target; the source map itself requires re-confirmation before any future capture. No live collector, database, Supabase, SQL, or driver inspection was performed.



## 13. CONS-01 — v2.2 snapshot compatibility assessment

A documentation-only field-level comparison of the v2.2 JSON Schema and design contract against the proposed CONS-01 model has been recorded in [CONS-01 v2.2 Snapshot Compatibility Assessment](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-V2.2-COMPATIBILITY-ASSESSMENT.md).

The assessment confirms that v2.2 has reusable structural support for the configuration-parameter family, engine/capture metadata, family capability statuses, expanded ACL entries, PUBLIC grantees, and effective privilege results. It also confirms that v2.2 cannot unambiguously represent cluster-source identity, requested versus observed parameter names, independent raw ACL state/value, source-specific `pg_parameter_acl` visibility, explicit cluster scope, and effective-inquiry input-to-canonical-record provenance.

Proposed compatibility direction:
- Keep v2.2 immutable and separately version v2.3.
- Reuse v2.2 concepts only where their semantics remain exact.
- Treat v2.2-to-v2.3 migration as explicit and loss-aware; never infer missing raw ACL states, canonical names, cluster identity, or source visibility.
- Reject an “equivalent” downgrade when v2.3 evidence would be lost.
- Prefer a dedicated CONS-01 evidence area in v2.3, subject to a later accepted schema architecture decision.

**State: Open; recommendations not accepted.** No v2.3 JSON Schema has been drafted. The v2.2 schema and specification remain unchanged. CONS-01-A and CONS-01-B remain open. No schema validation, parser, tests, SQL, database, Supabase, CI, production, merge, or deployment work was performed or authorized.


## 14. CONS-01 — architecture and migration dependencies

The [CONS-01 Architecture and Migration Dependency Review](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-ARCHITECTURE-AND-MIGRATION-DEPENDENCY-REVIEW.md) records the decision order and architecture alternatives.

The proposed direction is a dedicated, separately versioned v2.3 parameter-ACL evidence area, reusing v2.2 capture metadata/capability concepts only where their semantics remain exact. This is not accepted; extending generic v2.2-shaped collections remains an alternative requiring proof against cluster-scope and raw-evidence invariants.

The v2.2 compatibility assessment already completed is a static baseline review. It is not the final schema-freeze review. After CONS-01-A and CONS-01-B are independently accepted and source/collector visibility and driver behavior are evidenced, the team must finalize request/observation semantics, raw-to-expanded reconciliation, role resolution, effective inquiry linkage, cross-major behavior and loss-aware migration. Then refresh compatibility review and accept the field contract before any separately authorized JSON Schema drafting.

Migration should distinguish preserved, mapped-with-provenance, unresolved-legacy and rejected/loss-report evidence. Successful conversion must not imply approval; equivalent downgrade must be rejected if material v2.3 evidence is lost.

**State: Open; recommendations not accepted.** CONS-01-A and CONS-01-B remain open. Collector visibility/driver behavior remain unverified. No v2.3 JSON Schema is drafted. No change to the v2.2 schema or specification is authorized.
