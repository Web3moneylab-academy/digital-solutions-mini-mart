# Version 2 permission catalog format — design specification

**Status: proposed data contract only. Not executable SQL, not an approved baseline.**

## 1. Compatibility and versioning

Version 1 remains unchanged and continues to describe structural catalog
objects. Permission coverage must use a distinct `format_version: 2` document.
A version 2 document is not valid under the current version 1 comparator.

The future v2 snapshot should either include the v1 structural sections unchanged
or reference a separately captured v1 document by digest. Prefer one combined
document only after the complete v2 serializer has been reviewed and tested.

Every snapshot must identify:

- `format_version: 2`;
- `engine.product` (PostgreSQL/Supabase);
- `engine.server_version_num` and human-readable server version;
- `scope.schemas`, included object families and excluded platform schemas;
- `capture.connection_role` and whether catalog visibility is known complete;
- `provenance.snapshot_query_revision` and capture timestamp.

If catalog visibility cannot be established, mark the snapshot incomplete. Never
interpret invisible catalog rows as proof that an object or grant does not exist.

## 2. Required sections

All sections below are required arrays or objects, even when intentionally
empty. An absent section is an invalid/incomplete snapshot, not an empty result.

### 2.1 role_memberships

One row per membership edge, with a stable key of
`(granted_role, member_role, grantor)`.

Required fields:

- `granted_role`: role whose privileges may be obtained;
- `member_role`: role receiving membership;
- `grantor`: role that granted the membership;
- `admin_option`;
- `inherit_option`;
- `set_option`.

PostgreSQL 16+ exposes per-membership inherit and set options. The collector
must confirm the target engine version and catalog shape before selecting these
fields. For engines where a field is unavailable, the collector must report an
explicit unsupported capability and mark the relevant coverage incomplete;
never silently substitute a guessed value.

### 2.2 object_owners

One row per in-scope securable object. Stable key:
`(object_type, schema_name, object_name, identity_arguments)`.

Use a normalized object identity, not OIDs alone. `identity_arguments` is an
empty string for object types where it does not apply.

Required fields:

- object type and schema;
- object name;
- identity arguments where needed to distinguish overloaded routines;
- owner role;
- whether the object is in the approved application scope.

Inventory at least schemas, tables/partitioned tables/views, sequences,
functions/procedures and application-defined types used by the application.
Do not attempt ownership changes during collection.

### 2.3 acl_entries

One row per explicit ACL entry, with stable key:
`(object_type, object_identity, privilege, grantee, grantor)`.

Required fields:

- object type;
- normalized object identity;
- privilege name;
- grantee role, using literal `PUBLIC` for OID zero;
- grantor role;
- `is_grantable`;
- `source_acl` (object ACL or default ACL);
- `column_name` for column-level grants, otherwise null.

Inventory explicit ACL entries for schemas, relations, relation columns,
sequences, routines and relevant types. Preserve the difference between a null
ACL (default behaviour) and an explicit ACL array. Record default ACL entries
separately with the creating role and schema context.

Do not collapse multiple grantors or grant-option distinctions. Do not assume
a table-level REVOKE removes a column-level grant.

### 2.4 effective_privileges

One row per evaluated principal/object/privilege tuple, with stable key:
`(principal_role, object_type, object_identity, column_name, privilege)`.

Required fields:

- principal role;
- normalized object identity;
- privilege;
- column name when applicable;
- `is_granted`;
- `evaluation_method`;
- `coverage_status`.

Evaluate direct, PUBLIC, ownership and inherited membership effects for the
documented application principal matrix (at least anon, authenticated,
service_role where relevant, postgres for installation review, and the
dedicated function-owner role). Do not include every platform role by default.

The collector should use PostgreSQL privilege inquiry functions appropriate
to each object family and privilege. It must not infer effective access solely
from raw ACL rows. The report must explain that RLS is an additional runtime
filter for applicable table operations and is not represented by an ACL boolean.

### 2.5 default_acl_entries

One row per default privilege rule, stable key:
`(creating_role, schema_name, object_type, grantee, privilege, grantor)`.

Required fields:

- creating role;
- schema name or explicit global-scope marker;
- object type;
- grantee and grantor;
- privilege;
- grant option;
- whether the rule is global or schema-specific.

Default privileges are creator-specific. Do not infer that a default ACL
configured for one role applies to objects created by another role. Do not
change global defaults as part of snapshotting.

### 2.6 capability and completeness

A required `capabilities` object must report support and completeness for:

- membership inherit/set options;
- raw ACL expansion for each object family;
- default ACL visibility;
- effective privilege evaluation by object family;
- role visibility;
- schema/object visibility.

Each capability has `status` = `complete`, `unsupported`, or `incomplete`,
plus a concise reason. Any unsupported or incomplete capability required by the
acceptance contract prevents a security-validation pass.

## 3. Proposed document skeleton

This is illustrative JSON shape, not a production manifest and not a real
snapshot. Empty arrays are examples only; they must not be treated as a valid
approved baseline.

```json
{
  "format_version": 2,
  "status": "snapshot",
  "engine": {
    "product": "PostgreSQL",
    "server_version": "17.x",
    "server_version_num": 170000
  },
  "scope": {
    "schemas": ["public", "private"],
    "platform_schemas_excluded": true
  },
  "capture": {
    "connection_role": "validation_reader",
    "catalog_visibility": "pending_review",
    "captured_at": "REPLACE_WITH_CAPTURE_TIMESTAMP"
  },
  "capabilities": {
    "role_membership_options": {"status": "incomplete", "reason": "Not yet collected"},
    "raw_acl_entries": {"status": "incomplete", "reason": "Not yet collected"},
    "default_acl_entries": {"status": "incomplete", "reason": "Not yet collected"},
    "effective_privileges": {"status": "incomplete", "reason": "Not yet collected"},
    "object_ownership": {"status": "incomplete", "reason": "Not yet collected"}
  },
  "role_memberships": [],
  "object_owners": [],
  "acl_entries": [],
  "default_acl_entries": [],
  "effective_privileges": []
}
```

## 4. Comparator requirements

A future v2 comparator must:

1. Reject a missing or unsupported format version.
2. Require every section and capability declaration.
3. Reject incomplete or unsupported required capabilities.
4. Reject malformed rows, null key components and duplicate stable keys.
5. Compare raw ACL rows without discarding grantee, grantor, privilege or grant
   option differences.
6. Compare membership edges including admin, inherit and set options.
7. Compare default ACLs by creating role and scope.
8. Compare effective privilege results for every required principal/object
   tuple.
9. Fail on unexpected PUBLIC privileges and unexpected column-level grants.
10. Distinguish a missing row from an unobservable catalog area.
11. Never auto-correct, normalize away or silently whitelist drift.

A v2 comparison should produce separate structural, ownership, raw-ACL,
membership, default-ACL and effective-privilege outcomes. One overall pass is
permitted only when every required outcome is complete and passing.

## 5. PostgreSQL 17 / Supabase review checklist

Before writing the collector SQL:

- verify the disposable project is still on the expected PostgreSQL major
  version; do not rely on a historical version value;
- inspect the actual catalog columns available for membership options;
- confirm `aclexplode` behaviour and ACL item representation for each object
  family;
- verify routine identity handling for overloaded functions and procedures;
- verify default ACL creator-role and schema semantics;
- verify the connection role can see all in-scope catalog records;
- identify Supabase-managed roles and platform-owned objects that must not be
  changed;
- test stable ordering and repeat-capture digest determinism;
- test empty ACL, null ACL and explicit ACL cases separately.

The query should be SELECT-only and should not create temporary objects, change
settings, or modify privileges. Query execution still requires explicit approval
for the named disposable project.

## 6. Acceptance examples

The future permission comparator must fail if:

- anon receives an unexpected table or sequence privilege;
- PUBLIC receives EXECUTE on a function that should be private;
- authenticated receives schema CREATE unexpectedly;
- a column-level UPDATE grant survives a table-level revoke;
- a role membership gains INHERIT, SET or ADMIN OPTION unexpectedly;
- a default privilege rule is configured for the wrong object-creating role;
- the function-owner role can log in, bypass RLS or inherit an unapproved role;
- a trusted function is owned by a table owner or an unexpected role;
- a required permission category cannot be observed.

A clean raw ACL comparison does not prove runtime tenant isolation. Runtime
RLS, authenticated API access, SECURITY DEFINER behaviour, concurrency and
business workflows remain separate acceptance gates.

## 7. Explicit safety boundaries

This document authorizes no SQL execution, role changes, grants, revokes,
ownership transfers, default-privilege changes, production work, merge,
deployment or release. It is a format proposal for review only.
