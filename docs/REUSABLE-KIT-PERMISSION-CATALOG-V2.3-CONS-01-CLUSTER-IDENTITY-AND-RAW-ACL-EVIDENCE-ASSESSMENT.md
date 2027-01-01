# v2.3 CONS-01 — Cluster Identity and Raw ACL Evidence Decision Assessment

**Status:** Evidence assessment and recommendation; no design decision accepted.
**Target branch:** `product-kit-foundation`
**Scope:** Documentation only. No JSON Schema, parser, tests, SQL, database, Supabase, CI, or production changes.

## 1. Purpose

The [Parameter ACL Schema Design Proposal](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-SCHEMA-DESIGN-PROPOSAL.md) identifies two blocking design decisions:

1. What authoritative identity should identify the cluster source across captures?
2. What exact representation should preserve the original `pg_parameter_acl.paracl` value, including NULL and empty distinctions?

This assessment records what the public PostgreSQL documentation establishes, compares candidate approaches, and defines acceptance evidence. It does not claim that the Mini-Mart collector or hosted Supabase environment exposes any candidate.

## 2. Evidence established from PostgreSQL documentation

### 2.1 Parameter ACL source scope

The PostgreSQL 16 and 17 catalog documentation describes `pg_parameter_acl` as a shared catalog with one copy per cluster, not one per database. Its documented columns include `oid`, `parname text`, and `paracl aclitem[]`.

Sources:
- PostgreSQL 17, [51.36. pg_parameter_acl](https://www.postgresql.org/docs/17/catalog-pg-parameter-acl.html)
- PostgreSQL 16, [53.36. pg_parameter_acl](https://www.postgresql.org/docs/16/catalog-pg-parameter-acl.html)

This confirms the design's cluster-scope classification. It does not establish how the Mini-Mart collector can access the catalog or prove complete visibility in Supabase.

### 2.2 PostgreSQL system identifier candidate

PostgreSQL documents `pg_control_system()` as returning control-file information, including a `system_identifier` of type `bigint`. The control-data functions are described as cluster-wide information, not database-specific information.

Sources:
- PostgreSQL 17, [9.27. System Information Functions](https://www.postgresql.org/docs/17/functions-info.html)
- PostgreSQL 16, [9.26. System Information Functions](https://www.postgresql.org/docs/16/functions-info.html)

This makes `system_identifier` a useful candidate diagnostic for cluster lineage. The documentation cited here does **not** establish that it is a unique identifier for a running service instance after every clone, restore, fork, or provider migration. Nor does it establish that the collector role in the hosted target can execute/read it.

**Conclusion:** do not accept `system_identifier` as the sole portable `cluster_source_id` on this evidence alone.

## 3. Cluster identity options

| Candidate | Advantages | Risks / unresolved questions | Current assessment |
|---|---|---|---|
| PostgreSQL `system_identifier` alone | Server-generated; cluster-level; not database-name dependent | Clone/restore/fork collision and lifecycle behavior not yet established; function access may be restricted | Diagnostic candidate only; not accepted as sole identity |
| Provider-issued project/instance identifier | May represent a service instance and be available to the operator | Provider semantics, rename/restore/fork behavior, and availability to the collector must be documented; a project reference is not automatically a cluster identity | Candidate if provider contract proves semantics |
| Collector-provisioned immutable UUID | Can identify the logical capture target independently of database names and local OIDs | Requires trusted provisioning, persistence, access control, clone/fork rotation policy, and protection against accidental reuse | Strong candidate, but requires an explicit lifecycle contract |
| Composite of provider ID and `system_identifier` | Can detect some mismatches between provider instance and server lineage | Composite semantics and clone/restore transitions must be defined; may still be unavailable | Candidate corroboration, not yet a decision |

### 3.1 Recommended direction for review

Use a **collector-managed immutable source UUID** as the proposed logical `cluster_source_id`, provisioned from a trusted deployment/connection registry rather than generated independently on each capture. Store PostgreSQL `system_identifier` separately as optional diagnostic lineage evidence when it is available and access is authorized.

This is a recommendation, not an accepted project decision. It requires:
- a documented trusted provisioning authority;
- a uniqueness and persistence guarantee;
- a rule for physical replicas and failover members that belong to the same logical cluster;
- a rule for clone, restore, fork, point-in-time recovery, and project migration;
- a rotation/new-identity rule when a copied environment becomes an independent cluster;
- a way for the collector to receive the provisioned UUID without embedding secrets or allowing untrusted clients to choose it;
- a policy for captures where the UUID or system identifier is unavailable.

A missing or unverified source UUID must disable cross-capture portable matching. It must not be filled from a database name, hostname, project slug, or OID.

## 4. Raw `paracl` representation options

The source column is documented as `aclitem[]`. The contract must preserve the source value independently from expanded ACL entries.

| Candidate | Advantages | Risks / unresolved questions | Current assessment |
|---|---|---|---|
| `paracl::text` plus explicit SQL-null flag/state | Simple, preserves PostgreSQL array text including empty-array notation; easy to store as an opaque string | Text output is a PostgreSQL textual representation, not binary storage; escaping/formatting and version stability need fixtures; must never parse and reserialize before retention | Preferred simple raw-evidence candidate |
| Structured JSON array of each `aclitem` text output | Makes entries individually inspectable while preserving array order; JSON null vs empty array can be explicit | Requires a precise collector expression/serializer contract; element text remains textual ACL output; not a binary representation | Viable candidate if raw ordered elements and source-state are retained |
| Expanded `aclexplode` rows only | Convenient normalized privilege model | Loses the independent source envelope and may not preserve exact raw ACL representation or zero-entry state | Not sufficient as the sole raw evidence |
| Custom client reconstruction from grantee/grantor/privilege rows | Portable-looking normalized data | Reconstructs rather than preserves source; may change quoting, role-name representation, ordering, or source distinctions | Reject as raw evidence |

### 4.1 Recommended direction for review

Retain the original source ACL value as an **opaque PostgreSQL textual representation**, with a separate explicit state discriminator:
- `null`: source column is SQL NULL;
- `empty`: source column is an empty ACL array;
- `populated`: source column contains one or more ACL items;
- `unavailable`: row was observed but the collector could not preserve the source value.

For the populated state, the initial candidate is the exact server-returned `paracl::text` value, stored without client parsing, normalization, sorting, or reconstruction. The capture metadata must identify the PostgreSQL major version and the representation method. If a structured JSON array is preferred, it must preserve element order and exact per-element text, and the original SQL NULL versus empty-array distinction must remain explicit.

This is a candidate recommendation, not a verified collector implementation. The exact expression and driver decoding behavior have not been tested or approved. Do not claim byte-for-byte preservation of PostgreSQL's internal array representation; the proposal is preservation of the documented server textual output.

### 4.2 Required source-state safeguards

- Do not infer `null` from a missing row.
- Do not infer `empty` from zero rows returned by `aclexplode`.
- A missing catalog row is recorded only as a request outcome under complete source visibility; it is not an observed ACL record.
- A row with raw state `unavailable` cannot be called a complete raw ACL capture.
- Expanded ACL entries must reconcile with the raw ACL record and must never replace it.
- If raw state is NULL or empty, normalized ACL entry count must be zero.
- Preserve the exact source string, including whitespace and escaping, as returned by the database driver; do not reformat it in the client.

## 5. Acceptance evidence required before either decision is accepted

### 5.1 Cluster identity evidence checklist

- [ ] Written description of the trusted UUID authority and provisioning workflow.
- [ ] Provider documentation or platform-owner confirmation of project/instance identifier lifecycle, if a provider ID is used.
- [ ] Evidence of `pg_control_system()` availability and permissions on the actual supported hosted environment, if `system_identifier` is collected.
- [ ] Documented behavior for primary/replica/failover, physical clone, logical fork, backup restore, PITR, and project migration.
- [ ] A reviewer-approved rule specifying when two captures are the same logical source and when a new source UUID is required.
- [ ] A no-ID behavior that safely disables cross-capture matching.
- [ ] A privacy/security review of whether identifiers may be stored in exported snapshots.

### 5.2 Raw ACL evidence checklist

- [ ] Version-specific evidence that the collector can select and preserve the `paracl` source value.
- [ ] A defined representation contract: raw text or ordered structured array of exact item text.
- [ ] Distinct fixtures for SQL NULL, empty array, populated array, and unavailable capture state. If a source state cannot occur on a supported version, record that as a verified version limitation rather than fabricating a fixture.
- [ ] Driver-level confirmation that SQL NULL and empty array remain distinguishable after transport.
- [ ] Fixtures with PUBLIC, unresolved role names, quoted/escaped role names, grant options, and both supported parameter privileges.
- [ ] Raw-to-expanded reconciliation criteria, including stable handling of source ordering.
- [ ] Confirmation that the client does not parse/reconstruct the raw evidence before storage.
- [ ] A documented cross-major compatibility policy for textual output.

No such fixtures or database checks have been run as part of this documentation task.

## 6. Decision status

| Decision | Recommendation | Status |
|---|---|---|
| Cluster source identity | Collector-managed immutable UUID; optional `system_identifier` as diagnostic lineage evidence | Proposed; evidence missing |
| Raw ACL preservation | Opaque server-returned textual `paracl` plus explicit NULL/empty/populated/unavailable state | Proposed; collector/driver behavior unverified |
| Portable matching without authoritative cluster ID | Disable cross-capture matching | Proposed safety rule |
| Expanded ACL rows as replacement for raw source ACL | Prohibit | Proposed safety rule |

None of these items is marked accepted. A reviewer must record the decision, alternatives, evidence, compatibility impact, required tests, reviewer, and date in the project's decision register before schema drafting.

## 7. Stop conditions

Do not create or modify the v2.3 JSON Schema based solely on these recommendations. Do not write a collector query, execute SQL, access a live or disposable database, query Supabase, install dependencies, add tests, change CI, modify production, merge, or deploy. Those actions remain outside the current documentation-only authorization.

The RFC 8785 parser implementation approval remains a separate blocked item. This assessment does not request or imply that approval.

## 8. Related documents

- [Parameter ACL Schema Design Proposal](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-SCHEMA-DESIGN-PROPOSAL.md)
- [Parameter ACL Schema Gap Analysis](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-SCHEMA-GAP-ANALYSIS.md)
- [Parameter ACL Capture Requirements](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-CAPTURE-REQUIREMENTS.md)
- [Open Decisions and Stop Conditions](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-OPEN-DECISIONS-AND-STOP-CONDITIONS.md)
