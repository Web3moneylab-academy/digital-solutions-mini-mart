# Permission catalog v2.2 — design contract

**Status: draft for offline implementation and review. Not an approved permission baseline, collector, SQL authorization, or database approval.**

## Why v2.2 exists
v2.1 is immutable and models six application object families. Its strict schema cannot represent seven additional PostgreSQL ACL families. v2.2 introduces a separately versioned envelope and does not reinterpret or mutate v2.1 documents.

## Supported object families
The v2.2 family vocabulary is: schema, relation, column, sequence, routine, type, database, large_object, foreign_data_wrapper, foreign_server, language, tablespace, configuration_parameter.

Each family has an explicit capability record for catalog inventory, ACL capture, and effective privilege evaluation. A family may be complete, partial, unsupported, unobservable, not applicable, or not in scope as allowed by the relevant field. Approval requires complete catalog inventory and either complete or not-applicable ACL/effective capability. An out-of-scope family must have a reviewed exclusion and count; it is never silently treated as zero.

## Evidence semantics
- Stable object identity is `(object_type, object_identity)`; diagnostic OIDs do not participate in stable comparison.
- Owner name and owner OID are separate. Ownerless objects/parameter ACL evidence may have null owner fields and an explicit `not_applicable` resolution state.
- ACL rows retain raw grantee/grantor OIDs. OID 0 is retained for PUBLIC. Role-name decoration may be unresolved; left joins must preserve source rows.
- ACL provenance distinguishes `null_default`, `explicit`, `no_catalog_row_default_semantics`, `not_applicable`, and `unobservable`. A missing parameter ACL catalog row is not a statement that no effective privilege exists.
- Default ACL evidence records creating-role OID, grantor/grantee OIDs, global versus schema scope, and only object classes supported by PostgreSQL default ACLs. Parameter ACLs are not default ACL entries.
- Effective coverage is a reviewed principal × object × privilege matrix. `evaluated` requires exactly one boolean result; false is an evaluated denial. `unsupported`, `unobservable`, and `not_applicable` are explicit coverage states, never false results.
- The v2.2 schema includes cluster/global families. A deployment may scope them out only through a reviewed exclusion manifest with per-family observed counts and reasons.

## Role-membership evidence limitation (v2.2)

The v2.2 `role_memberships` rows preserve only the granted-role, member-role and grantor names plus the three membership-option booleans. They do not preserve the source `pg_auth_members` role OIDs or per-role-name resolution status. Consequently, the v2.2 representation cannot prove stable source-row identity when a role is renamed, dropped and recreated with the same name, or when a role-name lookup is unresolved. It also cannot distinguish an unresolved role reference from an omitted membership row. A v2.2 comparison of membership rows is therefore name-based evidence only and must not be described as complete role-membership identity or authorization-path assurance.

PostgreSQL exposes the membership identities as `roleid`, `member` and `grantor` OIDs in `pg_auth_members`; the role names are a separate lookup through `pg_roles`/role catalogs. A future version should retain all three raw OIDs, nullable resolved names and explicit resolution states, while retaining `admin_option`, `inherit_option` and `set_option`. Membership row uniqueness should be keyed by the three raw OIDs, with validation that each name/resolution tuple is consistent with its OID. The collector must preserve rows with unresolved names rather than using inner joins. This is a proposed v2.3 contract change, not a v2.2 schema mutation.

Until that version is designed and tested, v2.2 users must treat membership evidence as a documented limitation. Do not infer effective role inheritance, SET ROLE reachability, grant-option delegation paths, or full authorization closure from these name-only rows.

## PostgreSQL 17 notes
- Database, FDW, server, language, tablespace and parameter effective checks must use the PostgreSQL 17 documented inquiry functions with approved privilege enumerations.
- Large-object ACL rows can be captured and expanded, but PostgreSQL 17 has no documented `has_largeobject_privilege` inquiry function. Its effective-check capability must therefore be recorded as unsupported or incomplete; never fabricate a boolean result or substitute a newer-version function.
- Parameter ACL catalog rows represent explicit grants. The parameter name set to be checked must be enumerated and approved; missing `pg_parameter_acl` rows do not mean no privileges.
- Catalog row visibility is distinct from search-path visibility. Capture role, query evidence and platform limitations must be recorded.

## Approval and comparator requirements
The offline comparator must validate the strict schema, all 13 family capability records, object inventory uniqueness, owner/role OID preservation, ACL provenance, exact expected effective tuple accounting, per-family exclusion counts, PostgreSQL major version, scope and the fixed pre-RLS interpretation. Missing results, duplicates, unknown families, unresolved omissions, unsupported effective checks and incomplete catalog visibility fail closed for approval.

The comparator is not proof of hosted catalog completeness, RLS enforcement, tenant isolation, application behavior, or a safe production baseline.

## Safety boundary
No SQL is included or executed by this contract draft. No Supabase project is contacted. No production or disposable database, role, membership, ACL, owner, default privilege, RLS policy, migration, deployment, merge or release is changed. A future SELECT-only collector and any disposable-project test require separate review and exact explicit approval.

## Family capability and scope accounting
Every one of the 13 family capability rows records an exact `observed_object_count`; the comparator reconciles it to `object_inventory`. A family outside `scope.required_object_families` must mark both ACL capture and effective checks `not_in_scope` and have a family-level exclusion-manifest decision. Its catalog inventory capability still needs to be complete so the count is evidence rather than an assumption. A family in scope may not be silently skipped; ACL/effective checks must be complete or explicitly not applicable. Per-family excluded-object counts are independently reconciled to excluded inventory rows.

## Role-name resolution invariants
Owner evidence preserves owner OID independently from role-name resolution. A null owner OID requires a null owner name and `not_applicable`; a non-null owner OID with no resolved name is `unresolved`; a resolved name is `resolved`. Configuration-parameter ACL evidence has no owner and must use null owner fields with `not_applicable` in the owner evidence section.

ACL grantee and grantor OIDs are retained even when role-name lookup fails. Non-PUBLIC grantee and grantor names must agree with the combined resolution status. Grantee OID zero is PUBLIC; when its grantor name is unresolved, the dedicated `public_grantee_grantor_unresolved` status preserves both facts without discarding the ACL row.

An inventory row marked `explicit` must have at least one corresponding ACL entry; ACL entries require `explicit` provenance. `not_applicable` inventory rows cannot carry ACL entries. Effective result methods must exactly match their coverage declaration, and `not_applicable` coverage cannot have a boolean result.
