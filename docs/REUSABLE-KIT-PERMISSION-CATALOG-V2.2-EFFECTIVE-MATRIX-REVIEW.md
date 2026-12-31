# v2.2 effective-privilege matrix and default-ACL semantics review

**Status: offline design review only.** No schema, comparator, collector, SQL or database is changed or approved by this document.

## Effective-privilege policy matrix

The current contract records a policy manifest identifier, revision and expected tuple count, while the actual principal × object × privilege tuples live in `effective_privilege_coverage`. The comparator checks count equality, duplicate tuple keys, inventory references, evaluation status and result-method equality. It does not independently bind the matrix to an immutable policy artifact or verify that a principal role is present in a role inventory. There is no independent role inventory section in v2.2; membership rows are name-only and can be empty even when principals are evaluated.

This creates two limits:
- A manifest ID/revision/count is an assertion, not a cryptographically or structurally verified link to the reviewed policy content.
- A principal name in coverage can be misspelled, unresolved, or refer to a role absent from the captured role set without the comparator detecting it.

**Recommendation for v2.3:** include a canonical policy manifest digest (algorithm and digest) or embed the exact reviewed policy tuples as a separately keyed section. Add a role inventory with raw role OID, nullable name and explicit resolution state. Coverage principals should use a stable role OID and retain a display name separately. Validate every evaluated principal against that role inventory, and preserve unresolved source identities rather than silently omitting them. Define how PUBLIC is represented if the effective inquiry API accepts it as a principal.

## Effective privilege method and privilege vocabulary

The comparator verifies only that the result method string equals the coverage method string. It does not verify that a method is supported for the object family, that the privilege token is valid for that family and PostgreSQL major version, or that the method's argument semantics match the object identity being tested. A fabricated or inappropriate method label could therefore pass structural checks when paired consistently.

**Recommendation for v2.3:** define a versioned allowlist mapping each object family and privilege token to its documented PostgreSQL 17 inquiry method and argument form. Reject unsupported combinations. Treat large-object effective evaluation as unsupported for PostgreSQL 17 unless a documented supported inquiry method is established. Keep false results as explicit evaluated denials; never infer false from missing results.

## Coverage cardinality and duplicate result handling

The comparator already rejects duplicate coverage tuples and duplicate effective-result keys, and it requires one result for each evaluated tuple. This is sound for the represented key. It should remain. However, the current key uses principal role name rather than stable role identity, and does not carry a separate parent relation identity for column targets. Those limitations align with the earlier v2.3 identity review.

## Default ACL semantics

The contract correctly distinguishes `pg_default_acl` from ACLs on existing objects. Default ACLs affect future objects created by the relevant role and do not retroactively change existing object ACLs. The comparator's current key and global-versus-schema checks are useful, but name-resolution status is absent for creating-role, grantor and grantee names. It also cannot independently demonstrate source catalog visibility or completeness from row equality alone.

**Recommendation:** retain current v2.2 behavior and limitation disclosure. In v2.3 add OID-backed resolution states and a collector evidence record for catalog visibility. Do not merge default ACL rows into current-object ACL rows or use an empty default-ACL result as proof that no effective access exists.

## Decision and boundaries

1. Keep v2.2 immutable; no code change is warranted solely to conceal these limitations.
2. Carry stable principal identity, policy artifact binding, family-specific method/privilege validation, and explicit default-ACL role resolution into v2.3 design.
3. A comparator pass remains a structural evidence comparison, not proof of complete catalog visibility, RLS enforcement, tenant isolation or runtime authorization.
4. No SQL was executed. No Supabase production or disposable project, role, membership, ACL, default privilege, RLS policy, migration, deployment, merge or release was changed.
