# Permission catalog v2.1 — approved contract amendment

**Status: contract accepted for offline implementation. This is not a permission baseline, collector, SQL authorization, or database approval.**

## Versioning
- v2 remains immutable and continues to use its existing schema, fixtures, comparator and tests.
- v2.1 is a separate format with `format_version: "2.1"`.
- The v2.1 schema is strict; unknown fields fail validation.
- No real database snapshot or approved expected manifest is supplied by this change.

## Required evidence sections
The v2.1 document retains the v2 role membership, ownership, ACL, default ACL and effective privilege arrays, and adds:
1. `object_inventory`: one row per in-scope or explicitly excluded securable object. `acl_state` records raw ACL provenance: `null_default`, `explicit`, `not_applicable`, or `unobservable`. Zero expanded ACL rows never determine this value.
2. `capabilities`: 17 independently declared capability families: schema/relation/column/routine/type ACLs, sequence privileges, role/schema/object inventory/membership/default ACL visibility, and effective privilege evaluation by schema/relation/column/sequence/routine/type. All are required and must be `complete` for a complete snapshot.
3. `effective_privilege_coverage`: principal × object × optional column × privilege expected tuples, with status `evaluated`, `unsupported`, `unobservable`, or `not_applicable`. Evaluated false grants require an explicit result row with `is_granted: false`; missing results are never false.
4. `exclusion_manifest`: versioned manifest ID/revision, reviewed entries, and observed excluded-object counts for each family. Excluded inventory rows must match an entry; unknown omissions fail closed.
5. `rls_boundary`: fixed ACL-level/pre-RLS interpretation. RLS acceptance evidence is tracked separately and cannot be inferred from ACL results.

## Inventory identity and rules
- Stable identity is `(object_type, object_identity)`; OIDs are optional diagnostic metadata only and are ignored for stable comparison; they are not part of identity.
- Column identities include their parent relation in `object_identity` and use `parent_identity`.
- Routine identities include overload identity arguments in their normalized identity.
- Inventory includes objects even when ACL arrays are NULL or explicitly empty.
- `unobservable` ACL provenance blocks completeness. `not_applicable` is reserved for families with no ACL concept.
- Every required family in `scope.required_object_families` must have inventory evidence.
- Every excluded object requires a matching reviewed manifest entry and contributes to exactly one family count.

## Effective coverage rules
- The expected matrix must come from a reviewed policy manifest, not observed grants. The document identifies that source with `effective_privilege_policy_manifest.manifest_id`, `revision`, and `expected_tuple_count`; the explicit tuple rows are in `effective_privilege_coverage`.
- Every evaluated coverage tuple has exactly one matching effective result using the same method; a false result is a real evaluated denial.
- Unsupported and unobservable tuples block completeness. Not-applicable tuples require a reason.
- Every effective result must have a declared coverage tuple; duplicate or unaccounted tuples fail closed.

## Comparator behaviour
The offline comparator validates both documents, compares all stable-keyed sections and full row values, checks all 17 capabilities, inventory uniqueness/family coverage, effective matrix accounting, exclusion manifest/count consistency, PostgreSQL major version, scope, and the fixed RLS interpretation. It does not connect to a database or prove that an external collector observed every catalog object.

## Approval semantics
A `snapshot` may remain incomplete, but the comparator will not pass it as a complete comparison if required evidence is incomplete. An `approved` document is structurally blocked by schema rules if visibility, capabilities, inventory ACL provenance or effective coverage are incomplete. A successful comparison still does not establish runtime RLS, tenant isolation, application behaviour or a safe production permission baseline.

## Safety boundary
No collector SQL is included or executed. No Supabase project is contacted. No production or disposable database, role, membership, ACL, owner, default privilege, RLS policy, migration, deployment, merge or release is changed. Any later SELECT-only collector requires separate review and explicit approval for the named disposable project.
