# v2.3 CONS-01 — Configuration-Parameter Catalog Evidence

**Status:** Upstream technical evidence; proposal remains unaccepted.
**Target:** PostgreSQL 16, 17 and 18.
**Scope:** Documentation only. No collector SQL, tests, dependencies, CI, SQL execution, database, Supabase, production, merge or deployment changes.

## 1. Correct object family

CONS-01 applies to the `configuration_parameter` family. It does not apply to PostgreSQL routine argument names. The earlier routine-argument evidence addendum is out of scope for this decision and must not be used to justify configuration-parameter normalization.

## 2. Authoritative catalog source

The PostgreSQL 16, 17 and 18 system catalog documentation describes `pg_parameter_acl` as the catalog recording configuration parameters for which privileges have been granted. Its relevant columns are:
- `parname` (`text`): the configuration parameter name;
- `paracl` (`aclitem[]`): access privileges.

The catalog is shared across all databases in a cluster. The documentation also says no entry is made for parameters that have default privileges. Therefore, `pg_parameter_acl` is the direct source for the parameter names associated with explicit parameter ACL records, not a complete inventory of every runtime configuration parameter.

The documented `has_parameter_privilege` inquiry accepts a parameter name as text, treats that name case-insensitively, and supports `SET` and `ALTER SYSTEM` privilege checks in PostgreSQL 16–18.

## 3. Server canonicalization path verified in upstream source

In each upstream stable branch (PostgreSQL 16, 17 and 18), `src/backend/utils/misc/guc.c` implements `convert_GUC_name_for_parameter_acl()`. Its documented purpose is to convert a GUC name into the form used in `pg_parameter_acl`.

The function:
1. checks the old-GUC-name mapping and replaces an obsolete name with its mapped current name when a match exists;
2. applies ASCII-only lowercase conversion to the resulting name;
3. returns the canonicalized string.

The function's source comment explicitly says the case conversion matches `guc_name_compare()`. That comparator itself performs ASCII-only lowercase comparisons, rather than locale-dependent `strcasecmp()`, to keep the hash mapping stable across `setlocale()` calls.

In `src/backend/catalog/pg_parameter_acl.c`, both `ParameterAclCreate()` and `ParameterAclLookup()` call `convert_GUC_name_for_parameter_acl()`. Creation stores the converted value in `pg_parameter_acl.parname`; lookup uses the converted value to find the catalog entry.

This is direct server implementation evidence that `pg_parameter_acl.parname` is a server-normalized catalog value, rather than an arbitrary client-side display spelling.

### Examined upstream source revisions

| Major version | `guc.c` | `pg_parameter_acl.c` |
|---|---|---|
| PostgreSQL 16 | `5e9d31c417c9ce52caa3bf6df384fdd676898cc8` | `073392e2c4fec77ac2c54d3b999b2dd0af21b097` |
| PostgreSQL 17 | `20718bdd45bf909e2fae1f86b365fb0c597b9a59` | `e50f2666643e406f5f6d2c8ef9cbc8a97af765f3` |
| PostgreSQL 18 | `0f20d3251af190f4f9637c6f948eb1d1de556264` | `62a05783eb3334a41d821b27e55e62f8e1f05919` |

## 4. Important limits

- `pg_parameter_acl.parname` contains the normalized catalog value. It does not preserve the original spelling supplied by the role issuing a GRANT or other parameter-ACL operation. The catalog alone cannot recover that original spelling.
- The canonicalization includes old-name alias mapping as well as ASCII lowercase conversion. A client must not reproduce only the lowercase step and claim equivalence to the server rule.
- The catalog represents parameter ACL records, not all available configuration parameters. Absence of a row must not be interpreted as absence of the parameter or as a complete privilege result.
- Because `pg_parameter_acl` is cluster-shared, the source-local capture identity must account for cluster scope rather than incorrectly treating the catalog as database-local.
- PostgreSQL source review does not prove that the Mini-Mart collector role can read every relevant row in hosted Supabase, or that the current collector proposal actually queries this catalog.

## 5. Revised proposed identity rule

For the `configuration_parameter` family:

1. Use the exact server-stored `pg_parameter_acl.parname` value as the comparison key when the capture source is demonstrably this catalog.
2. Do not apply client-side lowercasing, Unicode case folding, locale transforms, trimming, or Unicode normalization.
3. If descriptive input spelling is separately available from a trusted source, retain it as evidence only; do not treat it as canonical identity and do not claim it can be recovered from `pg_parameter_acl`.
4. Record PostgreSQL major version, cluster/source identity, catalog provenance and capture scope outside the portable logical identity unless a later reviewed schema decision says otherwise.
5. Treat missing catalog visibility or an unverified source as incomplete/unresolved, not as an empty or successfully canonicalized identity.
6. Reconcile old-name alias behavior and cross-major-version comparison semantics before accepting portable cross-version equivalence.

This rule supersedes the earlier proposal to preserve exact catalog/source spelling as if the catalog retained it, and supersedes test-vector wording that described a client-side ASCII-fold operation as the canonicalization algorithm.

## 6. Required Mini-Mart capture-path verification

The repository's current PostgreSQL 17/Supabase source map does not yet list `pg_parameter_acl` in its contract-to-catalog map or identify a query for the `configuration_parameter` family. It only identifies `has_parameter_privilege` as an effective privilege inquiry candidate elsewhere in the version matrix.

Before CONS-01 can be accepted, documentation must establish:
- whether the intended collector reads `pg_parameter_acl.parname` and `paracl` directly;
- whether it captures all rows visible within the approved scope and how visibility is assessed;
- whether the collector's source-local identity models the catalog's cluster-shared scope;
- how it records the absence of an explicit ACL row without claiming the parameter does not exist;
- how `has_parameter_privilege` is evaluated for a reviewed principal/parameter/privilege matrix;
- how old-name aliases and major-version changes are treated in cross-version comparison;
- what descriptive source spelling, if any, is separately available and what its provenance is.

No SQL query is proposed or authorized by this document.

## 7. Decision status

**CONS-01 remains proposed and not accepted.** The upstream evidence supports `pg_parameter_acl.parname` as the authoritative server-normalized key for captured parameter ACL entries on PostgreSQL 16–18. The actual Mini-Mart capture path, hosted Supabase visibility, cluster scope and cross-version alias policy remain unverified.

## 8. References

- PostgreSQL 16 `pg_parameter_acl`: https://www.postgresql.org/docs/16/catalog-pg-parameter-acl.html
- PostgreSQL 17 `pg_parameter_acl`: https://www.postgresql.org/docs/17/catalog-pg-parameter-acl.html
- PostgreSQL 18 `pg_parameter_acl`: https://www.postgresql.org/docs/18/catalog-pg-parameter-acl.html
- PostgreSQL 16 configuration parameter naming: https://www.postgresql.org/docs/16/config-setting.html
- PostgreSQL 17 configuration parameter naming: https://www.postgresql.org/docs/17/config-setting.html
- PostgreSQL 18 configuration parameter naming: https://www.postgresql.org/docs/18/config-setting.html
- PostgreSQL 16 parameter privilege inquiry: https://www.postgresql.org/docs/16/functions-info.html
- PostgreSQL 17 parameter privilege inquiry: https://www.postgresql.org/docs/17/functions-info.html
- PostgreSQL 18 parameter privilege inquiry: https://www.postgresql.org/docs/18/functions-info.html
- PostgreSQL 16 source: https://github.com/postgres/postgres/blob/5e9d31c417c9ce52caa3bf6df384fdd676898cc8/src/backend/utils/misc/guc.c and https://github.com/postgres/postgres/blob/073392e2c4fec77ac2c54d3b999b2dd0af21b097/src/backend/catalog/pg_parameter_acl.c
- PostgreSQL 17 source: https://github.com/postgres/postgres/blob/20718bdd45bf909e2fae1f86b365fb0c597b9a59/src/backend/utils/misc/guc.c and https://github.com/postgres/postgres/blob/e50f2666643e406f5f6d2c8ef9cbc8a97af765f3/src/backend/catalog/pg_parameter_acl.c
- PostgreSQL 18 source: https://github.com/postgres/postgres/blob/0f20d3251af190f4f9637c6f948eb1d1de556264/src/backend/utils/misc/guc.c and https://github.com/postgres/postgres/blob/62a05783eb3334a41d821b27e55e62f8e1f05919/src/backend/catalog/pg_parameter_acl.c

## 9. Authorization boundary

Documentation only. No executable code, tests, dependencies, CI/workflow changes, SQL, database access, Supabase changes, production changes, merge or deployment is authorized.
