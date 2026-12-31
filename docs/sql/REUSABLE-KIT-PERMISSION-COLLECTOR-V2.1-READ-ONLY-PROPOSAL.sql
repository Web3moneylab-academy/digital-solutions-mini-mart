/*
Mini-Mart permission catalog v2.1 — PostgreSQL 17 read-only collector proposal
STATUS: REVIEW ONLY. NOT APPROVED FOR EXECUTION.

This file contains SELECT statements only. It is not a complete serializer and
does not assert that the executing role can see every catalog row. Do not run
against production or the disposable project without separate explicit approval.

Before any future execution:
  1. Confirm server_version_num is PostgreSQL 17.
  2. Review and approve the schema scope, principal list, privilege matrix and
     platform/extension exclusion manifest.
  3. Confirm the capture role and catalog visibility expectations.
  4. Treat any visibility uncertainty as incomplete, never as an empty result.
  5. Preserve outputs as a snapshot; do not convert it to an approved baseline
     without independent human review.

The provisional scope below is public/private solely as an example. It must be
reconciled with the approved v2.1 scope before execution.
*/

-- Q0. Engine and capture identity. A mismatch is a hard stop for the operator.
SELECT
  current_setting('server_version') AS server_version,
  current_setting('server_version_num')::integer AS server_version_num,
  current_user AS connection_role,
  current_database() AS database_name,
  statement_timestamp() AS captured_at,
  current_setting('search_path') AS capture_search_path;

-- Q1. Roles exposed by pg_roles. This is not proof of complete cluster-role visibility;
-- do not query pg_authid/rolpassword.
SELECT
  r.rolname AS role_name,
  r.rolcanlogin,
  r.rolsuper,
  r.rolinherit,
  r.rolcreaterole,
  r.rolcreatedb,
  r.rolreplication,
  r.rolbypassrls,
  r.rolconnlimit,
  r.rolvaliduntil
FROM pg_catalog.pg_roles AS r
ORDER BY r.rolname;

-- Q2. Role membership edges and all PostgreSQL 17 option flags.
-- A successful query does not itself prove complete membership visibility.
SELECT
  m.roleid AS granted_role_oid,
  granted.rolname AS granted_role,
  m.member AS member_role_oid,
  member.rolname AS member_role,
  m.grantor AS grantor_role_oid,
  grantor.rolname AS grantor_role,
  CASE WHEN granted.oid IS NULL OR member.oid IS NULL OR grantor.oid IS NULL
       THEN 'unresolved_role_name' ELSE 'resolved' END AS role_resolution_status,
  m.admin_option,
  m.inherit_option,
  m.set_option
FROM pg_catalog.pg_auth_members AS m
LEFT JOIN pg_catalog.pg_roles AS granted ON granted.oid = m.roleid
LEFT JOIN pg_catalog.pg_roles AS member ON member.oid = m.member
LEFT JOIN pg_catalog.pg_roles AS grantor ON grantor.oid = m.grantor
ORDER BY granted.rolname, member.rolname, grantor.rolname;

-- Q3. Schema inventory and raw ACL provenance.
SELECT
  n.nspname AS schema_name,
  n.nspowner AS owner_oid,
  owner_role.rolname AS owner_role,
  CASE WHEN owner_role.oid IS NULL THEN 'unresolved_owner_name' ELSE 'resolved' END AS owner_name_resolution_status,
  n.nspacl IS NULL AS acl_is_null_default,
  CASE WHEN n.nspacl IS NULL THEN 'null_default' ELSE 'explicit' END AS acl_state,
  n.nspacl::text AS raw_acl
FROM pg_catalog.pg_namespace AS n
LEFT JOIN pg_catalog.pg_roles AS owner_role ON owner_role.oid = n.nspowner
ORDER BY n.nspname;

-- Q4. Relation inventory: tables, partitioned tables, views, materialized
-- views, foreign tables and sequences. Indexes are not independent grantable
-- relation objects. Keep relkind so unlike object types are not conflated.
SELECT
  n.nspname AS schema_name,
  c.relname AS object_name,
  c.relkind,
  CASE c.relkind
    WHEN 'r' THEN 'table'
    WHEN 'p' THEN 'partitioned_table'
    WHEN 'v' THEN 'view'
    WHEN 'm' THEN 'materialized_view'
    WHEN 'f' THEN 'foreign_table'
    WHEN 'S' THEN 'sequence'
    ELSE 'other_relation'
  END AS object_family,
  c.relowner AS owner_oid,
  owner_role.rolname AS owner_role,
  CASE WHEN owner_role.oid IS NULL THEN 'unresolved_owner_name' ELSE 'resolved' END AS owner_name_resolution_status,
  c.relacl IS NULL AS acl_is_null_default,
  CASE WHEN c.relacl IS NULL THEN 'null_default' ELSE 'explicit' END AS acl_state,
  c.relacl::text AS raw_acl,
  c.oid AS diagnostic_oid,
  format('%I.%I', n.nspname, c.relname) AS quoted_identity
FROM pg_catalog.pg_class AS c
JOIN pg_catalog.pg_namespace AS n ON n.oid = c.relnamespace
LEFT LEFT LEFT JOIN pg_catalog.pg_roles AS owner_role ON owner_role.oid = c.relowner
WHERE c.relkind IN ('r','p','v','m','f','S')
ORDER BY n.nspname, c.relname, c.relkind;

-- Q5. Live user-column inventory, including columns with NULL ACLs.
-- Table-level grants and column-level ACLs are separate evidence.
SELECT
  n.nspname AS schema_name,
  c.relname AS relation_name,
  a.attname AS column_name,
  c.relowner AS owner_oid,
  owner_role.rolname AS relation_owner,
  CASE WHEN owner_role.oid IS NULL THEN 'unresolved_owner_name' ELSE 'resolved' END AS owner_name_resolution_status,
  a.attacl IS NULL AS acl_is_null_default,
  CASE WHEN a.attacl IS NULL THEN 'null_default' ELSE 'explicit' END AS acl_state,
  a.attacl::text AS raw_acl,
  c.oid AS parent_diagnostic_oid,
  format('%I.%I.%I', n.nspname, c.relname, a.attname) AS quoted_identity,
  format('%I.%I', n.nspname, c.relname) AS parent_identity
FROM pg_catalog.pg_attribute AS a
JOIN pg_catalog.pg_class AS c ON c.oid = a.attrelid
JOIN pg_catalog.pg_namespace AS n ON n.oid = c.relnamespace
LEFT JOIN pg_catalog.pg_roles AS owner_role ON owner_role.oid = c.relowner
WHERE c.relkind IN ('r','p','v','m','f')
  AND a.attnum > 0
  AND NOT a.attisdropped
ORDER BY n.nspname, c.relname, a.attnum;

-- Q6. Routine inventory, diagnostic overload identity, ownership and ACL provenance.
-- pg_get_function_identity_arguments() is search_path-sensitive display evidence;
-- it is NOT yet the canonical cross-installation routine identity. A serializer
-- must normalize argument types using their schema-qualified catalog identities.
SELECT
  n.nspname AS schema_name,
  p.proname AS routine_name,
  p.prokind,
  pg_catalog.pg_get_function_identity_arguments(p.oid) AS diagnostic_identity_arguments,
  p.proowner AS owner_oid,
  owner_role.rolname AS owner_role,
  CASE WHEN owner_role.oid IS NULL THEN 'unresolved_owner_name' ELSE 'resolved' END AS owner_name_resolution_status,
  p.proacl IS NULL AS acl_is_null_default,
  CASE WHEN p.proacl IS NULL THEN 'null_default' ELSE 'explicit' END AS acl_state,
  p.proacl::text AS raw_acl,
  p.oid AS diagnostic_oid,
  format('%I.%I(%s)', n.nspname, p.proname,
         pg_catalog.pg_get_function_identity_arguments(p.oid)) AS diagnostic_display_identity
FROM pg_catalog.pg_proc AS p
JOIN pg_catalog.pg_namespace AS n ON n.oid = p.pronamespace
LEFT JOIN pg_catalog.pg_roles AS owner_role ON owner_role.oid = p.proowner
ORDER BY n.nspname, p.proname, diagnostic_identity_arguments;

-- Q7. Type inventory. schema_name + type_name are the stable name components;
-- formatted_type is diagnostic display only and can omit schema qualification
-- depending on search_path. Composite row types tied to relations need deduplication.
SELECT
  n.nspname AS schema_name,
  t.typname AS type_name,
  t.typtype,
  t.typcategory,
  t.typowner AS owner_oid,
  owner_role.rolname AS owner_role,
  CASE WHEN owner_role.oid IS NULL THEN 'unresolved_owner_name' ELSE 'resolved' END AS owner_name_resolution_status,
  t.typacl IS NULL AS acl_is_null_default,
  CASE WHEN t.typacl IS NULL THEN 'null_default' ELSE 'explicit' END AS acl_state,
  t.typacl::text AS raw_acl,
  t.oid AS diagnostic_oid,
  pg_catalog.format_type(t.oid, NULL) AS diagnostic_formatted_type
FROM pg_catalog.pg_type AS t
JOIN pg_catalog.pg_namespace AS n ON n.oid = t.typnamespace
LEFT JOIN pg_catalog.pg_roles AS owner_role ON owner_role.oid = t.typowner
WHERE t.typtype IN ('d','e','r','m','c','p','b')
ORDER BY n.nspname, t.typname;

-- Q8. Expanded schema ACL entries. grantee OID 0 is PUBLIC.
SELECT
  n.nspname AS object_identity,
  'schema' AS object_type,
  x.grantee AS grantee_oid,
  CASE WHEN x.grantee = 0 THEN 'PUBLIC'
       WHEN grantee.oid IS NULL THEN NULL ELSE grantee.rolname END AS grantee,
  x.grantor AS grantor_oid,
  grantor.rolname AS grantor,
  CASE WHEN (x.grantee <> 0 AND grantee.oid IS NULL) OR grantor.oid IS NULL
       THEN 'unresolved_role_name' ELSE 'resolved' END AS role_resolution_status,
  x.privilege_type AS privilege,
  x.is_grantable,
  CASE WHEN n.nspacl IS NULL THEN 'hardwired_default' ELSE 'object_acl' END AS source_acl,
  NULL::text AS column_name
FROM pg_catalog.pg_namespace AS n
CROSS JOIN LATERAL pg_catalog.aclexplode(
  COALESCE(n.nspacl, pg_catalog.acldefault('n', n.nspowner))
) AS x
LEFT JOIN pg_catalog.pg_roles AS grantee ON grantee.oid = x.grantee
LEFT JOIN pg_catalog.pg_roles AS grantor ON grantor.oid = x.grantor
ORDER BY n.nspname, grantee, grantor, privilege;

-- Q9. Expanded relation/sequence ACL entries.
SELECT
  format('%I.%I', n.nspname, c.relname) AS object_identity,
  CASE WHEN c.relkind = 'S' THEN 'sequence' ELSE 'relation' END AS object_type,
  x.grantee AS grantee_oid,
  CASE WHEN x.grantee = 0 THEN 'PUBLIC'
       WHEN grantee.oid IS NULL THEN NULL ELSE grantee.rolname END AS grantee,
  x.grantor AS grantor_oid,
  grantor.rolname AS grantor,
  CASE WHEN (x.grantee <> 0 AND grantee.oid IS NULL) OR grantor.oid IS NULL
       THEN 'unresolved_role_name' ELSE 'resolved' END AS role_resolution_status,
  x.privilege_type AS privilege,
  x.is_grantable,
  CASE WHEN c.relacl IS NULL THEN 'hardwired_default' ELSE 'object_acl' END AS source_acl,
  NULL::text AS column_name
FROM pg_catalog.pg_class AS c
JOIN pg_catalog.pg_namespace AS n ON n.oid = c.relnamespace
CROSS JOIN LATERAL pg_catalog.aclexplode(
  COALESCE(c.relacl, pg_catalog.acldefault(
    CASE WHEN c.relkind = 'S' THEN 's' ELSE 'r' END,
    c.relowner
  ))
) AS x
LEFT JOIN pg_catalog.pg_roles AS grantee ON grantee.oid = x.grantee
LEFT JOIN pg_catalog.pg_roles AS grantor ON grantor.oid = x.grantor
WHERE c.relkind IN ('r','p','v','m','f','S')
ORDER BY n.nspname, c.relname, grantee, grantor, privilege;

-- Q10. Expanded column ACL entries.
SELECT
  format('%I.%I.%I', n.nspname, c.relname, a.attname) AS object_identity,
  'column' AS object_type,
  x.grantee AS grantee_oid,
  CASE WHEN x.grantee = 0 THEN 'PUBLIC'
       WHEN grantee.oid IS NULL THEN NULL ELSE grantee.rolname END AS grantee,
  x.grantor AS grantor_oid,
  grantor.rolname AS grantor,
  CASE WHEN (x.grantee <> 0 AND grantee.oid IS NULL) OR grantor.oid IS NULL
       THEN 'unresolved_role_name' ELSE 'resolved' END AS role_resolution_status,
  x.privilege_type AS privilege,
  x.is_grantable,
  CASE WHEN a.attacl IS NULL THEN 'hardwired_default' ELSE 'object_acl' END AS source_acl,
  a.attname AS column_name
FROM pg_catalog.pg_attribute AS a
JOIN pg_catalog.pg_class AS c ON c.oid = a.attrelid
JOIN pg_catalog.pg_namespace AS n ON n.oid = c.relnamespace
CROSS JOIN LATERAL pg_catalog.aclexplode(
  COALESCE(a.attacl, pg_catalog.acldefault('c', c.relowner))
) AS x
LEFT JOIN pg_catalog.pg_roles AS grantee ON grantee.oid = x.grantee
LEFT JOIN pg_catalog.pg_roles AS grantor ON grantor.oid = x.grantor
WHERE c.relkind IN ('r','p','v','m','f')
  AND a.attnum > 0 AND NOT a.attisdropped
ORDER BY n.nspname, c.relname, a.attnum, grantee, grantor, privilege;

-- Q11. Expanded routine ACL entries. Identity text is diagnostic until the
-- serializer normalizes every argument type to a schema-qualified catalog key.
SELECT
  format('%I.%I(%s)', n.nspname, p.proname,
         pg_catalog.pg_get_function_identity_arguments(p.oid)) AS diagnostic_display_identity,
  'routine' AS object_type,
  x.grantee AS grantee_oid,
  CASE WHEN x.grantee = 0 THEN 'PUBLIC'
       WHEN grantee.oid IS NULL THEN NULL ELSE grantee.rolname END AS grantee,
  x.grantor AS grantor_oid,
  grantor.rolname AS grantor,
  CASE WHEN (x.grantee <> 0 AND grantee.oid IS NULL) OR grantor.oid IS NULL
       THEN 'unresolved_role_name' ELSE 'resolved' END AS role_resolution_status,
  x.privilege_type AS privilege,
  x.is_grantable,
  CASE WHEN p.proacl IS NULL THEN 'hardwired_default' ELSE 'object_acl' END AS source_acl,
  NULL::text AS column_name
FROM pg_catalog.pg_proc AS p
JOIN pg_catalog.pg_namespace AS n ON n.oid = p.pronamespace
CROSS JOIN LATERAL pg_catalog.aclexplode(
  COALESCE(p.proacl, pg_catalog.acldefault('f', p.proowner))
) AS x
LEFT JOIN pg_catalog.pg_roles AS grantee ON grantee.oid = x.grantee
LEFT JOIN pg_catalog.pg_roles AS grantor ON grantor.oid = x.grantor
ORDER BY n.nspname, p.proname, diagnostic_display_identity, grantee, grantor, privilege;

-- Q12. Expanded type ACL entries.
SELECT
  format('%I.%I', n.nspname, t.typname) AS object_identity,
  pg_catalog.format_type(t.oid, NULL) AS diagnostic_formatted_type,
  'type' AS object_type,
  x.grantee AS grantee_oid,
  CASE WHEN x.grantee = 0 THEN 'PUBLIC'
       WHEN grantee.oid IS NULL THEN NULL ELSE grantee.rolname END AS grantee,
  x.grantor AS grantor_oid,
  grantor.rolname AS grantor,
  CASE WHEN (x.grantee <> 0 AND grantee.oid IS NULL) OR grantor.oid IS NULL
       THEN 'unresolved_role_name' ELSE 'resolved' END AS role_resolution_status,
  x.privilege_type AS privilege,
  x.is_grantable,
  CASE WHEN t.typacl IS NULL THEN 'hardwired_default' ELSE 'object_acl' END AS source_acl,
  NULL::text AS column_name
FROM pg_catalog.pg_type AS t
JOIN pg_catalog.pg_namespace AS n ON n.oid = t.typnamespace
CROSS JOIN LATERAL pg_catalog.aclexplode(
  COALESCE(t.typacl, pg_catalog.acldefault('T', t.typowner))
) AS x
LEFT JOIN pg_catalog.pg_roles AS grantee ON grantee.oid = x.grantee
LEFT JOIN pg_catalog.pg_roles AS grantor ON grantor.oid = x.grantor
WHERE t.typtype IN ('d','e','r','m','c','p','b')
ORDER BY n.nspname, t.typname, grantee, grantor, privilege;

-- Q13. Default ACLs. Preserve creator role and global vs per-schema scope.
-- These are future-object defaults, not current object ACLs.
SELECT
  d.defaclrole AS creating_role_oid,
  creator.rolname AS creating_role,
  CASE WHEN d.defaclnamespace = 0 THEN NULL ELSE n.nspname END AS schema_name,
  d.defaclnamespace = 0 AS global_scope,
  CASE d.defaclobjtype
    WHEN 'r' THEN 'relation'
    WHEN 'S' THEN 'sequence'
    WHEN 'f' THEN 'routine'
    WHEN 'T' THEN 'type'
    WHEN 'n' THEN 'schema'
    ELSE 'unknown'
  END AS object_type,
  x.grantee AS grantee_oid,
  CASE WHEN x.grantee = 0 THEN 'PUBLIC'
       WHEN grantee.oid IS NULL THEN NULL ELSE grantee.rolname END AS grantee,
  x.grantor AS grantor_oid,
  grantor.rolname AS grantor,
  CASE WHEN creator.oid IS NULL OR (x.grantee <> 0 AND grantee.oid IS NULL) OR grantor.oid IS NULL
       THEN 'unresolved_role_name' ELSE 'resolved' END AS role_resolution_status,
  x.privilege_type AS privilege,
  x.is_grantable
FROM pg_catalog.pg_default_acl AS d
LEFT JOIN pg_catalog.pg_roles AS creator ON creator.oid = d.defaclrole
LEFT JOIN pg_catalog.pg_namespace AS n ON n.oid = d.defaclnamespace
CROSS JOIN LATERAL pg_catalog.aclexplode(d.defaclacl) AS x
LEFT JOIN pg_catalog.pg_roles AS grantee ON grantee.oid = x.grantee
LEFT JOIN pg_catalog.pg_roles AS grantor ON grantor.oid = x.grantor
ORDER BY creator.rolname, schema_name, object_type, grantee, grantor, privilege;

-- Q14. Effective privilege probes for named principals on schemas.
-- This is only a candidate probe set. The approved policy manifest must
-- define exact principal/object/privilege tuples and expected_tuple_count.
WITH principals(role_name) AS (
  VALUES ('anon'), ('authenticated'), ('service_role'), ('postgres')
),
schema_privileges(privilege) AS (
  VALUES ('USAGE'), ('CREATE')
),
target_schemas AS (
  SELECT n.oid, n.nspname
  FROM pg_catalog.pg_namespace AS n
  WHERE n.nspname IN ('public','private')
)
SELECT
  p.role_name AS principal_role,
  s.nspname AS object_identity,
  'schema' AS object_type,
  sp.privilege,
  CASE WHEN r.oid IS NULL THEN 'unobservable_or_missing_principal'
       ELSE 'evaluated' END AS evaluation_status,
  CASE WHEN r.oid IS NULL THEN NULL
       ELSE pg_catalog.has_schema_privilege(r.oid, s.oid, sp.privilege) END AS is_granted,
  'has_schema_privilege' AS evaluation_method
FROM principals AS p
CROSS JOIN target_schemas AS s
CROSS JOIN schema_privileges AS sp
LEFT JOIN pg_catalog.pg_roles AS r ON r.rolname = p.role_name
ORDER BY p.role_name, s.nspname, sp.privilege;

-- Q15. Effective relation privilege probes. The policy manifest must decide
-- which object kinds and privileges are relevant; do not treat this broad
-- candidate set as an approved matrix.
WITH principals(role_name) AS (
  VALUES ('anon'), ('authenticated'), ('service_role'), ('postgres')
),
relation_privileges(privilege) AS (
  VALUES ('SELECT'), ('INSERT'), ('UPDATE'), ('DELETE'),
         ('TRUNCATE'), ('REFERENCES'), ('TRIGGER'), ('MAINTAIN')
),
targets AS (
  SELECT c.oid, n.nspname, c.relname, c.relkind
  FROM pg_catalog.pg_class AS c
  JOIN pg_catalog.pg_namespace AS n ON n.oid = c.relnamespace
  WHERE c.relkind IN ('r','p','v','m','f')
    AND n.nspname IN ('public','private')
)
SELECT
  p.role_name AS principal_role,
  format('%I.%I', t.nspname, t.relname) AS object_identity,
  'relation' AS object_type,
  rp.privilege,
  CASE WHEN r.oid IS NULL THEN 'unobservable_or_missing_principal'
       ELSE 'evaluated' END AS evaluation_status,
  CASE WHEN r.oid IS NULL THEN NULL
       ELSE pg_catalog.has_table_privilege(r.oid, t.oid, rp.privilege) END AS is_granted,
  'has_table_privilege' AS evaluation_method
FROM principals AS p
CROSS JOIN targets AS t
CROSS JOIN relation_privileges AS rp
LEFT JOIN pg_catalog.pg_roles AS r ON r.rolname = p.role_name
ORDER BY p.role_name, object_identity, rp.privilege;

-- Q16. Effective column privilege probes. Do not infer these from Q15.
WITH principals(role_name) AS (
  VALUES ('anon'), ('authenticated'), ('service_role'), ('postgres')
),
column_privileges(privilege) AS (
  VALUES ('SELECT'), ('INSERT'), ('UPDATE'), ('REFERENCES')
),
targets AS (
  SELECT c.oid AS relation_oid, n.nspname, c.relname, a.attnum, a.attname
  FROM pg_catalog.pg_attribute AS a
  JOIN pg_catalog.pg_class AS c ON c.oid = a.attrelid
  JOIN pg_catalog.pg_namespace AS n ON n.oid = c.relnamespace
  WHERE c.relkind IN ('r','p','v','m','f')
    AND n.nspname IN ('public','private')
    AND a.attnum > 0 AND NOT a.attisdropped
)
SELECT
  p.role_name AS principal_role,
  format('%I.%I.%I', t.nspname, t.relname, t.attname) AS object_identity,
  'column' AS object_type,
  t.attname AS column_name,
  cp.privilege,
  CASE WHEN r.oid IS NULL THEN 'unobservable_or_missing_principal'
       ELSE 'evaluated' END AS evaluation_status,
  CASE WHEN r.oid IS NULL THEN NULL
       ELSE pg_catalog.has_column_privilege(r.oid, t.relation_oid, t.attnum, cp.privilege) END AS is_granted,
  'has_column_privilege' AS evaluation_method
FROM principals AS p
CROSS JOIN targets AS t
CROSS JOIN column_privileges AS cp
LEFT JOIN pg_catalog.pg_roles AS r ON r.rolname = p.role_name
ORDER BY p.role_name, object_identity, cp.privilege;

-- Q17. Effective sequence privilege probes.
WITH principals(role_name) AS (
  VALUES ('anon'), ('authenticated'), ('service_role'), ('postgres')
),
sequence_privileges(privilege) AS (
  VALUES ('USAGE'), ('SELECT'), ('UPDATE')
),
targets AS (
  SELECT c.oid, n.nspname, c.relname
  FROM pg_catalog.pg_class AS c
  JOIN pg_catalog.pg_namespace AS n ON n.oid = c.relnamespace
  WHERE c.relkind = 'S' AND n.nspname IN ('public','private')
)
SELECT
  p.role_name AS principal_role,
  format('%I.%I', t.nspname, t.relname) AS object_identity,
  'sequence' AS object_type,
  sp.privilege,
  CASE WHEN r.oid IS NULL THEN 'unobservable_or_missing_principal'
       ELSE 'evaluated' END AS evaluation_status,
  CASE WHEN r.oid IS NULL THEN NULL
       ELSE pg_catalog.has_sequence_privilege(r.oid, t.oid, sp.privilege) END AS is_granted,
  'has_sequence_privilege' AS evaluation_method
FROM principals AS p
CROSS JOIN targets AS t
CROSS JOIN sequence_privileges AS sp
LEFT JOIN pg_catalog.pg_roles AS r ON r.rolname = p.role_name
ORDER BY p.role_name, object_identity, sp.privilege;

-- Q18. Effective routine EXECUTE probes. Procedures and overloaded routines
-- remain distinct by identity arguments.
WITH principals(role_name) AS (
  VALUES ('anon'), ('authenticated'), ('service_role'), ('postgres')
),
targets AS (
  SELECT p.oid, n.nspname, p.proname,
         pg_catalog.pg_get_function_identity_arguments(p.oid) AS identity_arguments
  FROM pg_catalog.pg_proc AS p
  JOIN pg_catalog.pg_namespace AS n ON n.oid = p.pronamespace
  WHERE n.nspname IN ('public','private')
)
SELECT
  p.role_name AS principal_role,
  format('%I.%I(%s)', t.nspname, t.proname, t.identity_arguments) AS diagnostic_display_identity,
  'routine' AS object_type,
  'EXECUTE' AS privilege,
  CASE WHEN r.oid IS NULL THEN 'unobservable_or_missing_principal'
       ELSE 'evaluated' END AS evaluation_status,
  CASE WHEN r.oid IS NULL THEN NULL
       ELSE pg_catalog.has_function_privilege(r.oid, t.oid, 'EXECUTE') END AS is_granted,
  'has_function_privilege' AS evaluation_method
FROM principals AS p
CROSS JOIN targets AS t
LEFT JOIN pg_catalog.pg_roles AS r ON r.rolname = p.role_name
ORDER BY p.role_name, diagnostic_display_identity;

-- Q19. Effective type USAGE probes. Filter and deduplicate generated row
-- types before mapping to the final approved type inventory.
WITH principals(role_name) AS (
  VALUES ('anon'), ('authenticated'), ('service_role'), ('postgres')
),
targets AS (
  SELECT t.oid, n.nspname, t.typname
  FROM pg_catalog.pg_type AS t
  JOIN pg_catalog.pg_namespace AS n ON n.oid = t.typnamespace
  WHERE n.nspname IN ('public','private')
    AND t.typtype IN ('d','e','r','m','c','p','b')
)
SELECT
  p.role_name AS principal_role,
  format('%I.%I', t.nspname, t.typname) AS object_identity,
  pg_catalog.format_type(t.oid, NULL) AS diagnostic_formatted_type,
  'type' AS object_type,
  'USAGE' AS privilege,
  CASE WHEN r.oid IS NULL THEN 'unobservable_or_missing_principal'
       ELSE 'evaluated' END AS evaluation_status,
  CASE WHEN r.oid IS NULL THEN NULL
       ELSE pg_catalog.has_type_privilege(r.oid, t.oid, 'USAGE') END AS is_granted,
  'has_type_privilege' AS evaluation_method
FROM principals AS p
CROSS JOIN targets AS t
LEFT JOIN pg_catalog.pg_roles AS r ON r.rolname = p.role_name
ORDER BY p.role_name, object_identity;

/*
Known limits / required review before any execution:
- The provisional schema/principal/privilege lists are not an approved policy.
- `pg_table_is_visible()` / `pg_function_is_visible()` report search_path name
  resolution only; they do not measure catalog row visibility or SELECT access.
  Do not use those functions as completeness checks. A successful catalog SELECT
  and a current-role SELECT privilege check are diagnostics, not proof that a
  hosted platform exposes every row needed by the inventory.
- These SELECTs do not prove catalog visibility completeness. Missing roles,
  hidden rows, unsupported catalog families and managed objects need explicit
  capability outcomes and review; never silently turn them into empty arrays.
- PostgreSQL 17 acldefault() object codes are case-sensitive: 'n' schema,
  'r' table-like relation, 's' sequence, 'c' column, 'f' routine, and 'T' type.
  The relation ACL branch maps relkind='S' (sequence) to acldefault('s', ...);
  uppercase 'S' is the FOREIGN SERVER code, not sequence.
- Expanded ACL queries use acldefault() when an object's ACL is NULL, so the
  built-in default grants are represented with source_acl='hardwired_default';
  explicit ACLs remain source_acl='object_acl'. This is still not a complete
  privilege serializer and must be validated with PostgreSQL 17 fixtures.
- The type query intentionally returns candidates. Generated table row types
  and other implicit types require a deterministic, reviewed inclusion rule.
- Type identities now use schema-qualified catalog names; formatted_type is
  diagnostic only. Generated row types still require a reviewed inclusion rule.
- Routine identity arguments are captured as diagnostic display text and can be
  search_path-sensitive. A canonical overload identity must be normalized from
  argument type catalog identities before serialization; do not key snapshots
  on diagnostic_identity_arguments or diagnostic_display_identity.
- The broad relation privilege probe includes privileges not meaningful for
  every relation kind; unsupported combinations must be classified, not
  converted into false denials.
- PostgreSQL ACL checks are pre-RLS. They do not prove tenant isolation,
  policy correctness, SECURITY DEFINER safety or Data API exposure.
- pg_default_acl rows are future-object defaults only. A NULL object ACL means
  hard-wired defaults for that object; it does not mean current pg_default_acl
  rows are retroactively applied.
- The current candidate collector does not inventory these separate ACL families:
  database ACLs (pg_database.datacl), large objects (pg_largeobject_metadata.lomacl),
  foreign-data wrappers (pg_foreign_data_wrapper.fdwacl), foreign servers
  (pg_foreign_server.srvacl), procedural languages (pg_language.lanacl),
  tablespaces (pg_tablespace.spcacl), or parameter ACLs (pg_parameter_acl).
  Each family must be explicitly included with identity/visibility/effective
  privilege coverage, or listed in the reviewed exclusion manifest with a
  reason and observed count. Their absence from Q0-Q19 is not evidence of zero.
- No approved v2.1 expected manifest or serializer is included here.
*/
