# PostgreSQL 16–18 — Versioned Effective Privilege Inquiry Matrix

**Status: documentation and design evidence only.** This document compares the official PostgreSQL 16, 17 and 18 access-privilege inquiry function tables for the v2.3 permission catalog. It does not authorize SQL execution, database access, migrations, production changes, merge, deployment or release.

## 1. Authoritative references

- PostgreSQL 16, §9.26.2: https://www.postgresql.org/docs/16/functions-info.html
- PostgreSQL 17, §9.27.2: https://www.postgresql.org/docs/17/functions-info.html
- PostgreSQL 18, §9.27.2: https://www.postgresql.org/docs/18/functions-info.html
- PostgreSQL 16 privileges: https://www.postgresql.org/docs/16/ddl-priv.html
- PostgreSQL 17 privileges: https://www.postgresql.org/docs/17/ddl-priv.html
- PostgreSQL 18 privileges: https://www.postgresql.org/docs/18/ddl-priv.html

The allowlist must be keyed by the server's actual PostgreSQL major version. Do not infer support from the newest documentation or from a hosted provider's marketing version.

## 2. Version differences confirmed

| Capability | PostgreSQL 16 | PostgreSQL 17 | PostgreSQL 18 |
|---|---|---|---|
| `has_largeobject_privilege` | Not listed | Not listed | Listed; `SELECT`, `UPDATE` |
| Table `MAINTAIN` inquiry | Not listed as allowable | Listed | Listed |
| `has_parameter_privilege` | Listed; `SET`, `ALTER SYSTEM` | Listed; same | Listed; same |
| `has_column_privilege` | Listed; `SELECT`, `INSERT`, `UPDATE`, `REFERENCES` | Same | Same |
| Database `TEMP` alias | Listed as equivalent to `TEMPORARY` | Same | Same |

**Interpretation:** Large-object effective inquiry is unsupported by the documented PG16 and PG17 function tables, but documented for PG18. The function accepts a large-object OID and only `SELECT` or `UPDATE`. Table `MAINTAIN` is not an allowable PG16 table privilege inquiry token in the PG16 table, but is documented for PG17 and PG18.

## 3. Common inquiry families across all three versions

The following mapping appears in all three versioned function tables. The listed privilege tokens are the documented allowable tokens.

| Family | Function | Privileges |
|---|---|---|
| schema | `has_schema_privilege` | `CREATE`, `USAGE` |
| relation/table | `has_table_privilege` | `SELECT`, `INSERT`, `UPDATE`, `DELETE`, `TRUNCATE`, `REFERENCES`, `TRIGGER`; add `MAINTAIN` only for PG17+ |
| column | `has_column_privilege` | `SELECT`, `INSERT`, `UPDATE`, `REFERENCES` |
| sequence | `has_sequence_privilege` | `USAGE`, `SELECT`, `UPDATE` |
| routine/function | `has_function_privilege` | `EXECUTE` |
| type | `has_type_privilege` | `USAGE` |
| database | `has_database_privilege` | `CREATE`, `CONNECT`, `TEMPORARY`, `TEMP` (alias) |
| foreign data wrapper | `has_foreign_data_wrapper_privilege` | `USAGE` |
| foreign server | `has_server_privilege` | `USAGE` |
| language | `has_language_privilege` | `USAGE` |
| tablespace | `has_tablespace_privilege` | `CREATE` |
| configuration parameter | `has_parameter_privilege` | `SET`, `ALTER SYSTEM` |
| large object | `has_largeobject_privilege` | PG18 only: `SELECT`, `UPDATE` |

## 4. Identity and evaluation semantics

- The documentation permits the principal argument as role name or role OID. The v2.3 evidence model should retain stable role OIDs and pass the intended principal explicitly; never omit the principal and accidentally evaluate `current_user`.
- The documentation permits object name or OID where the signature allows it. Prefer OIDs for object identity. Large-object inquiry takes a large-object OID.
- Column inquiry accepts a column name or attribute number (`pg_attribute.attnum`); prefer parent relation OID plus attribute number in the evidence identity.
- Routine name input follows `regprocedure` input rules; overloaded routines must not be identified by an ambiguous unqualified name.
- Parameter names are case-insensitive. Canonicalize parameter identity consistently, while preserving the exact source spelling as evidence.
- Database `TEMP` is an alias for `TEMPORARY`; v2.3 should use one canonical tuple spelling to prevent duplicate semantic tuples.
- Inquiry functions can accept multiple privilege names and return true if any listed privilege is held. For a per-privilege matrix, issue one privilege per tuple; do not combine tokens because that loses per-privilege evidence.
- A function being documented does not prove that a hosted database role can execute it or that catalog visibility is complete.

## 5. Required v2.3 allowlist rules

1. Key every entry by PostgreSQL major version, object family, privilege token, function name and identity-argument mode.
2. PG16 rejects `MAINTAIN` for table inquiry and rejects large-object effective inquiry.
3. PG17 accepts `MAINTAIN` for table inquiry and rejects large-object effective inquiry.
4. PG18 accepts `MAINTAIN` for table inquiry and accepts large-object `SELECT`/`UPDATE` via `has_largeobject_privilege`.
5. Reject unknown major versions until a version-specific source review is complete.
6. Reject undocumented family/function/privilege combinations even if the function exists.
7. Use canonical `TEMPORARY` for database privilege tuples; reject duplicate `TEMP` aliases or normalize them before digesting.
8. Preserve unsupported/unobservable as explicit states; never fabricate a boolean result.
9. Keep ACL-level inquiry distinct from RLS and application authorization conclusions.

## 6. Offline test vectors

- PG16 table + `TRIGGER` + `has_table_privilege`: accepted.
- PG16 table + `MAINTAIN`: rejected.
- PG17 and PG18 table + `MAINTAIN`: accepted.
- PG16 and PG17 large object + any effective boolean or `has_largeobject_privilege`: rejected.
- PG18 large object + `SELECT` or `UPDATE` + `has_largeobject_privilege`: accepted.
- PG18 large object + `INSERT`: rejected.
- All three versions column + `REFERENCES`: accepted.
- All three versions column + `TRIGGER`: rejected.
- All three versions database + `TEMPORARY`: accepted; `TEMP` alias must normalize or reject as duplicate canonical tuple.
- All three versions parameter + `SET` and `ALTER SYSTEM`: accepted.
- A valid function paired with the wrong family or identity mode: rejected.
- Missing or unknown server major version: rejected before evaluation.

## 7. Scope and non-claims

This is a documentation-based version comparison. It does not test a live server, hosted Supabase capabilities, collector permissions, catalog visibility or SQL behavior. It is not a collector proposal and contains no executable SQL. No database has been queried or changed.
