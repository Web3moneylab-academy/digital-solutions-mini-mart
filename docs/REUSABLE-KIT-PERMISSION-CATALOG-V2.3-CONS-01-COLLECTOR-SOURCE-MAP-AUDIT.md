# v2.3 CONS-01 — Collector Source-Map Audit

**Status:** Documentation audit; findings are limited to the checked-in design documents.
**Target branch:** `product-kit-foundation`
**Scope:** Documentation only. No live collector, database, Supabase, SQL, driver, application, CI, or production inspection was performed.

## 1. Purpose

This audit compares the checked-in PostgreSQL 17 / Supabase permission collector source map with the CONS-01 requirements and decision packet. It answers a narrow question: what does the repository currently document about the collector's intended parameter-ACL source, version, visibility, and evidence handling?

It does **not** establish what a deployed collector currently does, what the hosted Supabase project permits, or whether the proposed capture can be implemented without additional privileges.

## 2. Documents reviewed

- `docs/REUSABLE-KIT-POSTGRES17-SUPABASE-PERMISSION-COLLECTOR-SOURCE-MAP.md`
- `docs/REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-CAPTURE-REQUIREMENTS.md`
- `docs/REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-SCHEMA-DESIGN-PROPOSAL.md`
- `docs/REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-DECISION-RECORDS-AND-ACCEPTANCE-CHECKLIST.md`

The source map identifies itself as design-only and explicitly says it contains no collector SQL. Its stated target is PostgreSQL 17.12 hosted by Supabase, with the version to be reconfirmed from a live disposable project before any future capture.

## 3. What the repository currently establishes

### 3.1 Intended catalog source and scope

The source map names `pg_parameter_acl` as the configuration-parameter ACL source and requires capture of `parname` and raw `paracl`. It describes `parname` as the server-normalized key and prohibits client-side normalization. The capture requirements further classify the catalog as cluster-shared and distinguish it from a complete runtime parameter inventory.

**Assessment:** the intended source and logical scope are documented consistently across the source map and CONS-01 documents.

### 3.2 Intended normalized evidence

The capture requirements call for preserving the raw ACL independently from expanded ACL evidence. They identify the relevant expansion attributes: grantor, grantee, privilege type, and grantability; they also specify PUBLIC handling and the SET / ALTER SYSTEM privilege vocabulary.

**Assessment:** the desired evidence model is documented, but this is a requirements statement—not proof that a collector currently emits these fields.

### 3.3 Version declaration

The source map states PostgreSQL 17.12 as its target, but also explicitly says that target version must be reconfirmed against a live disposable project before capture. The CONS-01 capture requirements discuss PostgreSQL 16–18 source behavior for server-side parameter-name canonicalization.

**Assessment:** PostgreSQL 17.12 is a documented target assumption, not a verified live environment fact. The repository does not establish the actual supported hosted version or the exact version matrix for the future collector.

### 3.4 Collector role and visibility

The source map says the collector must identify its capture role, test visibility for every required catalog family and schema, distinguish zero visible rows from complete visibility, and mark capabilities incomplete where visibility cannot be demonstrated. It specifically warns that successful query execution does not prove all rows were visible.

For CONS-01, the source map also says to preserve parameter-ACL visibility status. The design proposal introduces a source-specific `parameter_acl_source_capability` concept.

**Assessment:** conservative visibility principles are documented. However, no exact role, privilege contract, visibility probe, completeness proof, query result, or hosted Supabase permission behavior is documented as verified.

### 3.5 Cluster identity

The source map requires cluster scope and visibility status but does not itself define an authoritative cluster-source identity lifecycle. The later CONS-01 assessment and decision packet identify this as unresolved and recommend a collector-managed immutable UUID only as a candidate.

**Assessment:** source scope is documented; cross-capture cluster identity is not yet specified or verified.

### 3.6 Raw ACL state and driver behavior

The source map generally requires raw `paracl` capture. The later assessment considers opaque server-returned text and explicit NULL / empty / populated / unavailable states. The decision packet makes driver-level distinction and exact representation contract acceptance requirements.

**Assessment:** the repository documents the need for raw evidence, but it does not verify an actual expression, wire representation, driver decoding, SQL NULL versus empty-array behavior, or byte/text preservation in a collector implementation.

## 4. Evidence classification

| Topic | What is documented | What is not established | Audit status |
|---|---|---|---|
| Source catalog | `pg_parameter_acl` | Actual deployed collector reads it | Design documented; runtime unverified |
| Source scope | Cluster-shared | Actual capture groups captures by authoritative cluster ID | Scope documented; identity unresolved |
| Target version | PostgreSQL 17.12 target assumption | Live version and supported version matrix | Unverified |
| Collector role | Must be identified and assessed | Actual role and its catalog visibility | Unverified |
| Catalog visibility | Source-specific completeness must be demonstrated | Exact probe, permissions, and completeness result | Unverified |
| Raw ACL | Preserve raw `paracl` separately | Exact selected representation and driver behavior | Unverified |
| NULL / empty | Must be distinguished | Version-specific source fixtures and transport behavior | Unverified |
| ACL expansion | Grantor, grantee, privilege, grantability | Collector output and raw-to-expanded reconciliation | Unverified |
| Parameter inventory | ACL catalog is not a full runtime inventory | Any separately approved inventory source | Out of initial scope |
| Cross-capture identity | Must be cluster-scoped | Trusted ID authority and lifecycle | Open |

## 5. Required documentation corrections / additions before collector design can be accepted

These are proposed follow-up documentation tasks, not implementation instructions:

1. Add a collector capability contract naming the exact capture component, its supported PostgreSQL major/minor versions, and the capture role identity source.
2. Define how source-specific `pg_parameter_acl` visibility is evidenced. A successful SELECT or zero row count alone must not be accepted as completeness evidence.
3. Define whether source visibility can be complete when catalog rows are hidden by platform privilege boundaries, and how unknown visibility affects per-request no-row outcomes.
4. Resolve CONS-01-A cluster-source identity independently, including clone, restore, replica, failover, fork, PITR, and migration lifecycle.
5. Resolve CONS-01-B raw ACL representation independently, including server expression, driver type mapping, exact retention, NULL/empty distinction, and cross-major compatibility.
6. Define a source-to-normalized reconciliation rule that does not use expanded rows as a substitute for raw evidence.
7. Keep parameter inventory as a separate capability; do not infer it from `pg_parameter_acl`.
8. Require a reviewed evidence bundle before calling the source capability complete: exact engine version, collector identity/role, method/version, source-specific visibility basis, row-count basis, raw-state fixtures, and any limitations.

## 6. Decision impact

The source-map audit does not resolve either blocking decision:

- **CONS-01-A — logical cluster-source identity:** Open. The source map describes cluster scope but no authoritative ID lifecycle.
- **CONS-01-B — raw ACL representation:** Open. The source map requires raw evidence but does not specify a verified collector/driver contract.

The v2.3 JSON Schema must remain undrafted until both decisions and the field-level compatibility review are accepted. The v2.2 schema remains unchanged.

## 7. Explicit non-actions

This audit did not:
- inspect a live or deployed collector;
- inspect repository application code or runtime configuration;
- connect to Supabase or PostgreSQL;
- run SQL or test catalog visibility;
- verify the hosted PostgreSQL version;
- install or inspect a database driver;
- create collector SQL, parser code, serializer code, or tests;
- modify CI, production, permissions, roles, grants, or database objects;
- merge or deploy.

The source map remains a design-only document. All runtime and hosted-platform claims remain unverified unless supported by a separately approved evidence collection.

## 8. Related documents

- [PostgreSQL 17 / Supabase permission collector source map](REUSABLE-KIT-POSTGRES17-SUPABASE-PERMISSION-COLLECTOR-SOURCE-MAP.md)
- [CONS-01 parameter ACL capture requirements](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-CAPTURE-REQUIREMENTS.md)
- [CONS-01 cluster identity and raw ACL evidence assessment](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-CLUSTER-IDENTITY-AND-RAW-ACL-EVIDENCE-ASSESSMENT.md)
- [CONS-01 decision records and acceptance checklist](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-DECISION-RECORDS-AND-ACCEPTANCE-CHECKLIST.md)
- [CONS-01 open decisions and stop conditions](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-OPEN-DECISIONS-AND-STOP-CONDITIONS.md)
