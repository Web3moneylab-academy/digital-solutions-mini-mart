# PostgreSQL 17 ACL-family scope decision — v2.1 review

**Status: design recommendation only. No family is approved for exclusion, and no database query is authorized by this note.**

## Why this decision is needed

The current read-only collector proposal Q0–Q19 covers schema, relation, column, routine and type ACLs, sequence privilege checks, role/membership/default-ACL evidence, and effective privilege probes. It does not capture seven other PostgreSQL 17 ACL families. Their absence from the current query set must never be interpreted as an empty ACL or zero privileges.

The current v2.1 schema's object_inventory.object_type and exclusion_manifest.observed_excluded_counts only represent six application object families: schema, relation, column, sequence, routine and type. Therefore, the present contract cannot honestly serialize excluded counts for the seven additional ACL families. A reviewed exclusion list alone is not sufficient until the contract can represent those family counts.

## Family-by-family recommendation

| PostgreSQL ACL family | PostgreSQL 17 evidence | Effective privilege inquiry | Proposed treatment |
|---|---|---|---|
| Database (pg_database.datacl) | Database identity, owner datdba, raw ACL; acldefault('d', datdba) for NULL ACL | has_database_privilege | **Include in a follow-on contract revision.** Database CONNECT/CREATE/TEMP privileges can affect whether application principals can connect or create objects. It is cluster-level, not schema-scoped, so the inventory schema must be extended. |
| Large object (pg_largeobject_metadata.lomacl) | Large-object OID, owner lomowner, raw ACL; acldefault('L', lomowner) for NULL ACL | No documented PostgreSQL 17 has_largeobject_privilege inquiry function | **Candidate reviewed exclusion for the application baseline**, only if the product has no large-object use. Preserve object counts and raw ACL evidence if captured; do not claim effective access has been evaluated. |
| Foreign data wrapper (pg_foreign_data_wrapper.fdwacl) | Wrapper identity, owner fdwowner, raw ACL; acldefault('F', fdwowner) | has_foreign_data_wrapper_privilege | **Candidate reviewed platform/admin exclusion.** Include only if the product intentionally uses foreign data wrappers. |
| Foreign server (pg_foreign_server.srvacl) | Server identity, owner srvowner, raw ACL; acldefault('S', srvowner) | has_server_privilege | **Candidate reviewed platform/admin exclusion.** Include only if the product intentionally uses foreign servers. |
| Procedural language (pg_language.lanacl) | Language identity, owner lanowner, raw ACL; acldefault('l', lanowner) | has_language_privilege | **Candidate reviewed platform/admin exclusion.** Extension/platform-managed language grants must not be silently ignored. |
| Tablespace (pg_tablespace.spcacl) | Tablespace identity, owner spcowner, raw ACL; acldefault('t', spcowner) | has_tablespace_privilege | **Candidate reviewed platform/admin exclusion.** This is cluster infrastructure, not tenant data access. |
| Configuration parameter (pg_parameter_acl) | parname and explicit paracl grants; no owner column; catalog has no row for parameters that retain default privileges | has_parameter_privilege for an explicitly approved parameter set | **Candidate reviewed platform/admin exclusion.** An absent row is not proof of no grants; the catalog records explicit grants only. |

## Required contract changes before a complete snapshot

1. Add a database inventory family and database ACL capability/effective-privilege coverage if database ACLs are included.
2. Extend exclusion accounting so each additional family has its own observed count. Do not fold large objects, database objects or cluster-global objects into the existing relation or type counts.
3. Represent large-object effective privilege evaluation as unsupported/unobservable under PostgreSQL 17 unless a separately validated, version-supported method is identified. Raw ACL inspection alone is not an effective privilege result.
4. Represent parameter ACL evidence as explicit grants only, with a separate capability note that absence of a pg_parameter_acl row means the parameter has no explicit ACL row—not that it has no effective privileges.
5. Require an approved family-by-family scope decision and reviewer reference. A candidate treatment in this document is not an exclusion decision.
6. Keep cluster-global families distinct from the public/private application schema filter. Schema filtering cannot define their inventory scope.
7. Validate catalog visibility and effective inquiry functions on the exact hosted PostgreSQL 17 minor version before any collector execution.

## Hard stops

- No missing family may be reported as an observed count of zero unless the family inventory was actually enumerated and its visibility was assessed.
- No unsupported effective privilege check may be converted into is_granted = false.
- No pg_parameter_acl absence may be interpreted as absence of default privileges.
- No PostgreSQL 18+ function may be assumed to exist on PostgreSQL 17.
- No platform-managed object or grant may be modified as part of this inventory work.

## Boundary

This is offline design work only. It does not change the v2.1 JSON schema, add SQL queries, connect to Supabase, execute SQL, change roles/ACLs/RLS, touch production, merge, deploy or publish. Any future collector execution still requires a new explicit approval naming the exact disposable project and query revision.
