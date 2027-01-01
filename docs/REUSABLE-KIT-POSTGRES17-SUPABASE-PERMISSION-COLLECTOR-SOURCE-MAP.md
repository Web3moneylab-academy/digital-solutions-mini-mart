# PostgreSQL 17 / Supabase permission collector source map

**Status: design-only source map. No collector SQL is included or authorized.**
**Target under review:** PostgreSQL 17.12 hosted by Supabase. The target version
must be re-confirmed from the live disposable project before any future capture.

This document maps the v2 JSON contract to PostgreSQL catalog sources and
records known interpretation and visibility hazards. It is not an executable
query, security baseline, or claim that a hosted Supabase role can observe every
row required by the contract.

## 1. Contract-to-catalog map

| v2 section | PostgreSQL source | Required interpretation |
| --- | --- | --- |
| Engine/version | `current_setting('server_version')`, `current_setting('server_version_num')` | Record exact values; reject a major-version mismatch rather than guessing catalog shape. |
| Role identities | `pg_roles` | Use role names as external identities. Record the collector role separately. Visibility of role attributes and role membership must be tested, not assumed. |
| Role memberships | `pg_auth_members` joined to `pg_roles` twice and grantor role | Preserve each edge and all three option flags. PG16+ has per-edge `inherit_option` and `set_option`; PG17 also has `admin_option`. |
| Schemas and ownership | `pg_namespace` | `nspowner` is ownership; `nspacl` is explicit schema ACL or NULL. Exclude platform schemas by declared scope, not by silently dropping rows. |
| Relations and ownership | `pg_class` joined to `pg_namespace` and owner role | Cover ordinary/partitioned tables, views, materialized views, foreign tables, and sequences. Classify `relkind`; do not treat every relation as a table. |
| Column ACLs | `pg_attribute` joined to relation and namespace | Expand non-NULL `attacl` per live user column. Preserve column identity and privilege; table-level ACL inspection does not subsume this source. |
| Routine ACLs and ownership | `pg_proc` joined to namespace and owner role | Include functions, procedures, aggregates and window routines as appropriate. Use schema + routine name + identity arguments; names alone are ambiguous under overloading. |
| Type ACLs and ownership | `pg_type` joined to namespace and owner role | Include relevant application-defined types and distinguish array/composite/domain/enum/range types. Avoid counting automatically generated row types as unrelated application objects. |
| Object ACL expansion | `aclexplode(aclitem[])` | Preserve grantor, grantee, privilege type and grantability. Map grantee OID 0 to literal `PUBLIC`; resolve other OIDs to role names. |
| Default ACLs | `pg_default_acl` joined to creating role, namespace (when nonzero), and grantor/grantee roles | Preserve creator role and distinguish global rows (`defaclnamespace = 0`) from schema-specific rows. Expand `defaclacl`; do not infer defaults from an object's current ACL. |
| Configuration-parameter ACLs | `pg_parameter_acl` | Capture `parname` and raw `paracl` as cluster-shared parameter-ACL evidence. `parname` is the server-normalized key; do not client-normalize it. The catalog records parameters with explicit ACL records, not every runtime parameter. Distinguish no catalog row from a confirmed parameter inventory; preserve cluster scope and visibility status. See [CONS-01 Parameter ACL Capture Requirements](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-CAPTURE-REQUIREMENTS.md). |
| Effective privileges | PostgreSQL `has_*_privilege` inquiry functions | Evaluate explicit principal/object/privilege tuples. Store the exact function/method used and coverage status. These checks do not evaluate RLS row predicates. |

## 2. ACL provenance and NULL handling

PostgreSQL ACL columns can be NULL. NULL is not equivalent to an explicit empty
ACL array and must not be serialized as a fabricated list of grants. It means
the object uses PostgreSQL's default ACL behaviour for that object class; the
effective result can also be affected by ownership, PUBLIC, and role
membership. The collector design must therefore keep two separate facts:

1. whether the catalog ACL column was NULL or explicitly populated; and
2. the expanded explicit ACL entries, if any.

The current v2 `acl_entries` rows have `source_acl`, but do not encode the
original NULL-vs-explicit state for an object with zero expanded entries. A
future serializer must add an object-level ACL provenance section/field or
another unambiguous representation before claiming full provenance. Do not
silently alter the v2 schema in a collector implementation.

Default ACLs are independent creator-specific rules. The absence of a row in
`pg_default_acl` is not a global statement that no future object can acquire
privileges: built-in defaults still apply. Capture the creator role, global vs
schema scope, object class, and expanded rules. Never combine default ACL rows
with current object ACL rows.

## 3. Object-family coverage

The source map must explicitly account for:

- schemas: `pg_namespace.nspacl`;
- relations: `pg_class.relacl`, with relation kind preserved;
- columns: `pg_attribute.attacl`, excluding dropped/system columns as
  appropriate but retaining enough metadata to prove the intended column set;
- sequences: relation ACLs plus sequence-specific effective privilege checks;
- routines: `pg_proc.proacl`, with overload-safe identity;
- types: `pg_type.typacl` and type ownership;
- default privileges: `pg_default_acl` for each supported object class.

Unsupported families must be marked `unsupported` or `incomplete`; they must
not be silently omitted while the capability says `complete`. Extension-owned
and platform-managed objects require an explicit include/exclude rule and
reviewable count/reason. An exclusion is not proof that the excluded object is
safe.

## 4. Membership semantics

The v2 membership row key is
`(granted_role, member_role, grantor)`. The source is
`pg_auth_members`, where `roleid` is the granted role, `member` is the
member, and `grantor` identifies the grantor. On PostgreSQL 16 and later,
capture `admin_option`, `inherit_option`, and `set_option` exactly.

Do not replace per-edge `inherit_option` with the member role's
`rolinherit` setting. Do not infer SET capability from INHERIT. Do not assume
a role can see every membership edge simply because it can list role names.
Any catalog-column mismatch or visibility uncertainty makes this capability
incomplete.

## 5. Effective privilege inquiry matrix

The planned inquiry functions include:

| Object family | Inquiry function candidates | Important limitation |
| --- | --- | --- |
| Schema | `has_schema_privilege` | Reports schema ACL privilege, not row-level access. |
| Table/view/relation | `has_table_privilege` | Does not establish that RLS permits a row operation. |
| Column | `has_column_privilege` | Evaluate each in-scope column and relevant privilege; do not infer from table-only checks. |
| Any column | `has_any_column_privilege` | Useful cross-check, not a substitute for per-column results. |
| Sequence | `has_sequence_privilege` | Keep sequence USAGE/SELECT/UPDATE distinctions. |
| Function/procedure | `has_function_privilege` | Check EXECUTE and routine identity; does not prove SECURITY DEFINER safety. |
| Type | `has_type_privilege` | Include only type privileges supported by the engine. |
| Configuration parameter | `has_parameter_privilege` | Check explicit principal × captured parameter × SET/ALTER SYSTEM tuples. This is effective inquiry evidence, not a substitute for raw `pg_parameter_acl` rows or a parameter inventory. |

The principal matrix is a reviewed application list, not every platform role.
Candidate principals include `anon`, `authenticated`, `service_role`,
`postgres`, and the proposed dedicated function-owner role when it exists.
Do not assume the candidate role exists or is visible. Missing principals are
a capture failure or an explicitly reviewed not-applicable case, not an empty
permission result.

Inquiry functions answer whether PostgreSQL recognizes a privilege for a
principal. They do not prove tenant isolation, RLS policy correctness, API
exposure, function call safety, or business workflow correctness. For table
operations under RLS, separate authenticated runtime tests remain mandatory.

## 6. Supabase visibility and managed-role hazards

Supabase is a hosted PostgreSQL environment with platform-managed roles,
schemas, extensions and objects. The collector must:

- run with the explicitly identified capture role and record that role;
- test visibility for every required catalog family and schema;
- distinguish zero visible rows from confirmed complete visibility;
- record inaccessible schemas/objects and mark related capabilities
  `incomplete`;
- maintain a reviewed platform-schema and managed-role exclusion inventory;
- never grant elevated membership, change role attributes, alter defaults,
  or change object ownership to make collection easier;
- never assume `postgres`, `supabase_admin`, `service_role`, or a custom
  owner has interchangeable powers;
- avoid querying password-bearing `pg_authid` data; `pg_roles` is the
  intended role metadata view for this inventory.

A query that returns successfully is not evidence that all rows were visible.
Completeness needs explicit scope accounting, expected schema/object-family
coverage, and a reasoned visibility assessment. If that cannot be demonstrated,
the v2 snapshot remains `incomplete` or `pending_review`.

## 7. v2 contract gaps to resolve before implementation

1. **ACL provenance:** v2 currently lacks an object-level record distinguishing
   NULL ACL from explicit ACL with zero expanded entries.
2. **Object inventory coverage:** v2 has owner rows but no explicit inventory
   row for every object whose ACL is NULL or empty. Define an object manifest
   before using absence of ACL rows in comparisons.
3. **Capability granularity:** one `raw_acl_entries` capability is too coarse
   if schema, relation, column, sequence, routine, or type visibility differs.
   Either add per-family capability entries or require a conservative aggregate
   that is incomplete if any family is incomplete.
4. **Effective privilege completeness:** define the full principal × object ×
   privilege matrix and the handling of unsupported privileges before
   interpreting missing tuples.
5. **Platform exclusions:** persist a reviewed exclusion manifest/version and
   report excluded object counts by family; avoid treating exclusions as
   successful coverage.
6. **RLS boundary:** explicitly label effective ACL results as pre-RLS
   privilege checks. RLS acceptance remains a separate test suite.
7. **Cluster-shared parameter ACLs:** ensure the snapshot contract can store
   `pg_parameter_acl` outside a database-local object namespace and preserve
   the distinct states for absent rows, incomplete visibility, NULL ACL, and
   explicit ACL entries. Do not alter the v2 schema until a versioned
   migration is reviewed.

These are contract/design issues. Do not change the schema or comparator until
the revised contract and migration path have been reviewed.

## 8. Safe next implementation sequence

1. Review and approve the v2 contract changes for ACL provenance, object
   inventory and capability granularity.
2. Build synthetic fixture documents and serializer tests only; no database
   connection.
3. Review a SELECT-only collector query as source text, including its version
   guards and incomplete-visibility behaviour.
4. Request separate explicit approval before running that read-only query on
   the named disposable Supabase project.
5. Validate the captured result as a snapshot, review evidence completeness,
   and only then consider any production plan under separate authorization.


## 9. Configuration-parameter schema boundary

The v2.2 schema includes the configuration-parameter family but does not yet fully encode the proposed cluster-shared source identity, requested-versus-observed parameter names, raw ACL state/provenance, source-specific visibility, or inquiry-to-canonical-identity linkage. See [CONS-01 Parameter ACL Snapshot-Schema Gap Analysis](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-SCHEMA-GAP-ANALYSIS.md). Do not infer that the existing family enum makes the capture contract complete, and do not modify the v2.2 schema in place.

## 10. CONS-01 source-map audit

A documentation-only audit of this source map against the v2.3 parameter-ACL capture requirements found that the intended `pg_parameter_acl` source, cluster scope, raw-evidence requirement, and conservative visibility principles are documented. The actual hosted PostgreSQL version, collector role, source-specific catalog visibility, query behavior, driver representation, NULL/empty distinction, and cross-capture cluster identity are not verified.

See [v2.3 CONS-01 Collector Source-Map Audit](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-COLLECTOR-SOURCE-MAP-AUDIT.md). This audit does not add collector SQL or authorize live access.

