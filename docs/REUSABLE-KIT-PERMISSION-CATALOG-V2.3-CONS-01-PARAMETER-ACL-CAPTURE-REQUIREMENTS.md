# v2.3 CONS-01 — Configuration Parameter ACL Capture Requirements

**Status:** Proposed capture requirements; not accepted.
**Target branch:** `product-kit-foundation`
**Scope:** Documentation only. No collector SQL, parser, tests, dependency, CI, database, Supabase, production, merge, or deployment changes.

## 1. Purpose and boundary

This document defines the evidence a future permission collector must preserve for PostgreSQL configuration-parameter privileges. It supplements CONS-01 identity reconciliation and the PostgreSQL permission collector source map. It is not an executable query or authorization to access a database.

The source is PostgreSQL's `pg_parameter_acl` catalog. Its documented fields are `parname` and `paracl` (alongside the row OID). The catalog records parameters for which privileges have been granted to one or more roles; it does not record parameters that have default privileges. It is shared across all databases in a cluster, with one catalog copy per cluster.

## 2. Source and identity requirements

A future capture must preserve, at minimum:

- The exact captured `parname` string, without client-side lowercasing, trimming, Unicode folding, locale transforms, or Unicode normalization.
- The exact raw `paracl` value and whether the catalog value was NULL, empty, or populated, without fabricating ACL entries.
- The source catalog identity and cluster/capture identity, distinct from any database identity.
- PostgreSQL server version and collector/capture role as provenance.
- The row OID only as source-local evidence, never as portable logical identity.

For CONS-01, `parname` is the server-normalized comparison key for a captured parameter-ACL row. PostgreSQL 16–18 source review establishes that parameter ACL creation and lookup canonicalize names through the server's configuration-name conversion path (obsolete-name mapping followed by ASCII-only lowercase). The catalog does not preserve the original spelling supplied to GRANT. Therefore, do not attempt to reconstruct that spelling and do not repeat the server's normalization in the client.

This identity rule applies only to the captured parameter ACL record. It does not create a complete inventory of runtime parameters, nor does it settle cross-major alias migration policy.

## 3. Cluster scope and database association

The capture model must represent `pg_parameter_acl` as cluster-shared evidence:

- A cluster-level source key must identify the PostgreSQL cluster/capture context.
- A database name may be retained as the connection/capture context, but must not be used as the catalog row's owning database or as part of the parameter ACL logical identity.
- Captures taken while connected to different databases in the same cluster should not be treated as different parameter ACL inventories solely because the connection database differs.
- If cluster identity cannot be established reliably, mark cluster scope unresolved/incomplete; do not silently substitute database identity.

A future comparison design must define how restored, cloned, or migrated clusters receive new capture identities. OIDs are not portable across clusters.

## 4. Missing-row and NULL semantics

The collector and comparator must distinguish these states:

1. **Row present, ACL populated:** explicit catalog evidence exists and must be expanded while retaining the raw source value.
2. **Row present, ACL NULL or empty:** preserve the exact catalog state; do not fabricate explicit grants or silently equate NULL with an empty array.
3. **No row, catalog visibility complete:** no explicit parameter ACL row was observed for that parameter in this catalog snapshot. This is not evidence that the parameter does not exist. PostgreSQL documents that parameters with default privileges have no catalog entry.
4. **No row, catalog visibility incomplete or unknown:** the result is unknown/incomplete, not “no explicit ACL”.
5. **Parameter not present in a separately verified runtime parameter inventory:** this is a distinct finding and must not be inferred from `pg_parameter_acl`.

The catalog is not a parameter inventory. A future collector must not derive an “all parameters” list from its rows. Any broader parameter-existence inventory requires a separately specified, version-aware source and completeness contract.

## 5. ACL expansion and normalized evidence

When `paracl` is populated, a future collector must preserve both the raw ACL and a normalized representation with one record per granted privilege. PostgreSQL's `aclexplode(aclitem[])` provides:

- `grantor` role OID;
- `grantee` role OID;
- `privilege_type`;
- `is_grantable`.

The normalized representation must retain all four values. Resolve nonzero role OIDs to role identities while preserving the original OIDs as source-local join evidence. The special grantee OID zero represents the pseudo-role `PUBLIC`; serialize it as the literal `PUBLIC`, not as a missing role or an ordinary role named “0”.

For configuration parameters, the supported privilege types are:

- `SET`: allows the parameter to be set to a new value within the current session. PostgreSQL notes that this privilege is meaningful only for parameters that would otherwise require superuser privilege.
- `ALTER SYSTEM`: allows the parameter to be configured using `ALTER SYSTEM`.

Do not invent other parameter privilege types. Preserve grant option exactly. Multiple ACL entries for the same grantee but different grantors must remain distinguishable; do not collapse grantor provenance.

PostgreSQL documents that configuration parameters have no default privileges granted to `PUBLIC`. This does not justify dropping an explicit `PUBLIC` ACL entry if one is present. Capture and report it faithfully.

The catalog row's ACL must not be replaced by an inferred `acldefault` value. If a future design elects to model owner or other implicit rights separately, that must be an explicit, versioned semantic layer and must remain distinct from raw catalog ACL evidence.

## 6. Effective privilege inquiries

A future collector may use `has_parameter_privilege` as an independent effective-privilege inquiry. It answers whether a specified role has a specified privilege for a named parameter; the documented privilege keywords are `SET` and `ALTER SYSTEM`, and parameter names are case-insensitive. The inquiry can be performed for explicit principal/parameter/privilege tuples.

This result is complementary to, not a replacement for, raw `pg_parameter_acl` evidence:

- It does not preserve the grantor, direct grantee, grant option, or individual ACL provenance.
- It does not provide a complete parameter inventory.
- It must not be used to infer that a parameter exists merely because a check returned a boolean.
- It must not be used to infer that no direct ACL exists when the result is false.
- The exact principal, privilege, parameter input, server version, and evaluation context must be recorded.

PostgreSQL's privilege inquiry documentation permits checking the `PUBLIC` pseudo-role by using the name `public`. For role-specific checks, document the role being evaluated and do not assume the collector's current role is the intended principal. Effective privilege results can reflect PostgreSQL's privilege evaluation semantics; they are not a direct-grant ledger and do not explain the grant path. Role membership and inheritance evidence must therefore remain a separate captured capability.

## 7. Visibility and completeness requirements

The source map's general catalog visibility warnings apply here. Before a future collector may claim this capability is complete, it must establish:

- the exact server major/minor version;
- that `pg_parameter_acl` exists and has the expected catalog shape on that version;
- that the capture role can observe the required rows and ACL values;
- that the result is cluster-shared and not accidentally scoped to the current database;
- that row counts and ACL expansion outcomes are internally reconcilable;
- that every role OID referenced by expanded ACL evidence is resolved or explicitly marked unresolved;
- that errors, inaccessible data, unsupported catalog shape, or uncertain visibility cause an `incomplete`/unknown capability result, never an empty-success result.

Do not elevate the collector, change role membership, alter catalog privileges, or modify Supabase configuration to make this source visible. Any live validation requires a separate exact approval naming the disposable target and read-only action.

## 8. Required future test and review cases

Before implementation acceptance, design offline fixtures or approved disposable-environment checks for:

1. Two databases in one cluster produce the same cluster-level parameter ACL inventory.
2. Captured `parname` is used unchanged as the comparison key.
3. No client-side case folding, trimming, Unicode normalization, or locale transform occurs.
4. Row absence is not reported as parameter absence.
5. Incomplete catalog visibility is not reported as an empty ACL inventory.
6. NULL and empty ACL states remain distinguishable.
7. `aclexplode` output preserves grantor, grantee, privilege type, and grantability.
8. PUBLIC grantee OID zero is represented as `PUBLIC`.
9. SET and ALTER SYSTEM remain distinct privileges.
10. Multiple grantors are not collapsed.
11. Effective inquiry results are separate from direct ACL evidence.
12. Role-specific and PUBLIC effective checks are not conflated.
13. Unresolved role OIDs or catalog errors make the capability incomplete.

These are requirements, not tests already implemented or executed.

## 9. Open decisions and stop conditions

The following remain unresolved and block implementation claims:

- Actual Mini-Mart collector query/API and whether it can expose all required fields.
- Hosted Supabase PostgreSQL version and catalog visibility for the intended capture role.
- Exact cluster identity mechanism and restore/clone lifecycle.
- Whether the existing v2 snapshot schema can represent cluster-shared records, NULL-vs-empty ACL state, direct ACL provenance, and incomplete visibility without a versioned schema change.
- Cross-major behavior when parameter aliases are added, removed, or remapped.
- Exact principal matrix and coverage contract for effective privilege inquiries.

CONS-01 remains **proposed**, not accepted. This document does not approve parser implementation, collector SQL, database access, tests against a live database, Supabase changes, production changes, CI edits, merge, or deployment.

## 10. References

- PostgreSQL 17, [`pg_parameter_acl`](https://www.postgresql.org/docs/17/catalog-pg-parameter-acl.html): row meaning, fields, absence of rows for default privileges, and cluster-shared scope.
- PostgreSQL 17, [Privileges](https://www.postgresql.org/docs/17/ddl-priv.html): SET and ALTER SYSTEM meanings, no default PUBLIC parameter privileges, and ACL privilege abbreviations.
- PostgreSQL 17, [System Information Functions](https://www.postgresql.org/docs/17/functions-info.html): `has_parameter_privilege`, explicit principal selection, and PUBLIC inquiry semantics.
- PostgreSQL 17, [Functions and Operators](https://www.postgresql.org/docs/17/functions-info.html): ACL inquiry functions and related semantics; the implementation must separately pin and verify the exact `aclexplode` contract for the supported server versions.
- Cross-version PostgreSQL 16–18 upstream source review recorded in [CONS-01 Configuration-Parameter Catalog Evidence](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-CONFIGURATION-PARAMETER-CATALOG-EVIDENCE.md).
