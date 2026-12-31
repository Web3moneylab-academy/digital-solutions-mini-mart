# v2.2 remaining identity and relationship review

**Status: offline design review only.** This note does not change the v2.2 schema, authorize a collector, or approve a database snapshot.

## Column identity and parent relationships

The v2.2 inventory records `parent_identity`, and the v2.1 contract already defines a column's stable identity as including its parent relation. The current v2.2 comparator does not enforce that a column inventory row has a parent identity resolving to an inventoried relation. It also does not enforce column-specific shape for `acl_entries`, `effective_privilege_coverage`, and `effective_privileges` (for example, requiring a non-empty `column_name` for column rows and null for non-column rows).

More importantly, ACL and effective-privilege rows do not carry an explicit `parent_identity`. Their `object_identity` is intended to be the full column identity and their `column_name` is a separate decoration, but the comparator cannot independently prove that those values point to the same parent/column pair. Parsing formatted, quoted PostgreSQL identifiers to reconstruct this relationship is not a safe substitute for explicit evidence.

**Recommendation:** keep v2.2 immutable and record this as a v2.3 contract change. v2.3 should require `parent_identity` on column ACL and effective-privilege rows, validate that it resolves to a relation inventory row, and validate that the column identity and `column_name` are mutually consistent using a documented canonical identity representation. Column inventory rows should require a parent relation identity that resolves to an inventoried relation. Add negative tests for missing parents, wrong-parent references, mismatched column names and column fields on non-column rows.

## Default ACL role-name resolution

The v2.2 default ACL rows preserve creating-role, grantor and grantee OIDs, but do not include explicit name-resolution status fields. The comparator checks positive creating-role/grantor OIDs and the PUBLIC grantee representation, but it cannot distinguish an unresolved role name from an omitted name or validate a resolved name against a resolution state. This is an evidence-quality limitation, not a reason to discard raw OIDs.

**Recommendation:** v2.3 should preserve nullable creating-role, grantor and grantee names with explicit per-identity resolution states, while retaining their raw OIDs. OID zero remains valid only for PUBLIC grantee; creating-role and grantor OIDs must remain real positive role OIDs. The collector must preserve source rows through left joins.

## Default ACL row identity

The existing comparator keys default ACL rows by creating-role OID, schema scope, object type, grantee OID, privilege, grantor OID and global-scope flag. This is a reasonable stable key for the represented fields, but uniqueness and row equality do not prove that the source capture included every applicable `pg_default_acl` row. The contract must continue to distinguish global defaults from schema-specific defaults and must not interpret default ACLs as retroactive grants on existing objects.

**Recommendation:** retain the current key concept for v2.2. In v2.3, document the source catalog row identity and ensure the collector captures all relevant rows visible to the approved capture role; represent incomplete catalog visibility as incomplete rather than an empty default-ACL set.

## Decision

- No v2.2 schema or comparator changes are made by this review.
- Column parent cross-checking and default-ACL role-name resolution are proposed for v2.3.
- v2.2 remains draft evidence only; it is not a complete security assurance or approved permission baseline.
- No SQL was executed and no Supabase project, database, role, ACL, default privilege, RLS policy, migration, production branch, deployment, merge or release was changed.
