# PostgreSQL 17 — Effective Privilege Inquiry Allowlist Evidence

**Purpose:** evidence-backed input to the v2.3 method/privilege allowlist. This is documentation only; it is not collector SQL and authorizes no database execution.

**Target major version:** PostgreSQL 17.

## 1. Source of truth

The allowlist below is derived from the PostgreSQL 17 official documentation:

- System information and access privilege inquiry functions: https://www.postgresql.org/docs/17/functions-info.html
- Object privilege types and privilege abbreviations: https://www.postgresql.org/docs/17/ddl-priv.html

The function names and accepted privilege tokens are documented in the System Information Functions section's Access Privilege Inquiry Functions table. The object privilege summary documents object-family privilege tokens. The comparator must pin the major version; it must not infer that a function available in a later PostgreSQL release exists in PostgreSQL 17.

## 2. PostgreSQL 17 inquiry matrix

| Evidence family | Inquiry function | Permitted privilege tokens | Identity argument notes |
|---|---|---|---|
| schema | `has_schema_privilege` | `USAGE`, `CREATE` | schema OID |
| relation | `has_table_privilege` | `SELECT`, `INSERT`, `UPDATE`, `DELETE`, `TRUNCATE`, `REFERENCES`, `TRIGGER`, `MAINTAIN` | relation OID; only relation kinds supported by the contract |
| column | `has_column_privilege` | `SELECT`, `INSERT`, `UPDATE`, `REFERENCES` | parent relation OID plus `pg_attribute.attnum` |
| sequence | `has_sequence_privilege` | `USAGE`, `SELECT`, `UPDATE` | sequence OID |
| routine | `has_function_privilege` | `EXECUTE` | routine OID; do not resolve overloaded routines by unqualified name |
| type | `has_type_privilege` | `USAGE` | type OID |
| database | `has_database_privilege` | `CONNECT`, `CREATE`, `TEMPORARY` | database OID |
| large_object | **no documented PostgreSQL 17 inquiry function** | none | effective result must be unsupported/unobservable, never fabricated |
| foreign_data_wrapper | `has_foreign_data_wrapper_privilege` | `USAGE` | FDW OID |
| foreign_server | `has_server_privilege` | `USAGE` | server OID |
| language | `has_language_privilege` | `USAGE` | language OID |
| tablespace | `has_tablespace_privilege` | `CREATE` | tablespace OID |
| configuration_parameter | `has_parameter_privilege` | `SET`, `ALTER SYSTEM` | parameter name; documented as case-insensitive |

### Important distinctions

- PostgreSQL 17's documented inquiry-function table does **not** list `has_largeobject_privilege`. Do not add it to a PG17 allowlist. A later-version documentation page may list it; that does not make it available in PG17.
- `has_column_privilege` tests the specified column and also succeeds when the privilege is held at table level. Column-level privilege tokens are narrower than relation-level tokens.
- `has_table_privilege` includes `MAINTAIN` in PostgreSQL 17. Do not back-port this token to older major-version allowlists without checking that version's documentation.
- `TEMP` is documented as an alias for `TEMPORARY` on database inquiry. The v2.3 contract should select one canonical spelling (`TEMPORARY`) for deterministic tuples and reject alias duplication.
- The inquiry functions return whether the specified user has the privilege, including privileges available through role membership and applicable grant paths. They are not a substitute for recording raw ACLs, role membership, ownership, default ACLs or source visibility.
- These checks are ACL-level. They do not establish RLS row visibility, application-level authorization, tenant isolation, or whether an operation succeeds under all runtime conditions.
- Use role OIDs and object OIDs wherever the function signature permits. The parameter inquiry function takes a parameter name, so preserve the exact catalog parameter identity and apply documented case-insensitive comparison semantics.
- The user argument may be omitted to test the current user. For a reviewed principal matrix, specify the intended principal explicitly; omission must not silently bind a result to whichever role executes the collector.

## 3. Allowlist validation requirements

The v2.3 comparator should validate the tuple:

`(postgres_major_version, object_family, privilege_token, inquiry_function, argument_identity_mode)`

Rules:

1. PostgreSQL major version must be explicit and supported by a versioned allowlist.
2. Every evaluated tuple must match exactly one allowlist entry.
3. A family/function mismatch, privilege mismatch, or identity-mode mismatch is invalid.
4. A function name supplied by evidence is not accepted merely because it is a string matching the result row; it must match the versioned allowlist.
5. Unsupported families or checks must have no evaluated boolean result.
6. Large-object effective privilege checks for PostgreSQL 17 must remain unsupported unless new authoritative PostgreSQL 17 evidence is found.
7. Unknown privilege tokens and unknown inquiry functions fail closed.
8. The comparator should test that every allowlist entry has positive fixtures and every invalid family/token/function combination has negative fixtures.

## 4. Offline test vectors to add

- PG17 relation + `MAINTAIN` + `has_table_privilege`: accepted.
- PG17 relation + `MAINTAIN` + `has_sequence_privilege`: rejected.
- PG17 column + `TRIGGER`: rejected.
- PG17 column + `UPDATE` + parent relation OID + attnum: accepted.
- PG17 routine + `EXECUTE` + `has_function_privilege`: accepted.
- PG17 large_object + any boolean result or inquiry function: rejected.
- PG17 database + `TEMPORARY`: accepted; `TEMP` alias is normalized or rejected as a duplicate canonical tuple.
- PG17 parameter + `SET` and `ALTER SYSTEM`: accepted only with parameter-name identity.
- Any PG17 family with a method documented only on a later major version: rejected.
- Same evidence under a different declared PostgreSQL major version: revalidated against that version's allowlist, never silently reused.

## 5. Scope and non-claims

This document verifies what the PostgreSQL 17 documentation lists; it does not prove that a hosted Supabase instance exposes every catalog row or allows every inquiry function to execute for a particular collector role. It does not define a SQL collector, run a query, or change any database.

The permission catalog remains an ACL evidence model. A passing offline allowlist test is not a security certification.
