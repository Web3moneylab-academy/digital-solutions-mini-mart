# Permission collector v2.1 — execution review and approval gate

**Status: review plan only. No database execution is authorized by this document.**

## Artifact under review

- SQL proposal: `docs/sql/REUSABLE-KIT-PERMISSION-COLLECTOR-V2.1-READ-ONLY-PROPOSAL.sql`
- Contract: `docs/REUSABLE-KIT-PERMISSION-CATALOG-V2.1-SPEC.md`
- Schema: `docs/schemas/REUSABLE-KIT-PERMISSION-CATALOG-V2.1.schema.json`
- Target engine: PostgreSQL 17.12, subject to a fresh version check at execution time.

## Explicit target boundary

If a later execution is approved, it must be limited to:

- Supabase project name: `MiniMart-Disposable-Validation`
- Project ref: `zynixltcnwnmkwblmwtk`
- Region: `eu-west-1`
- Expected engine: PostgreSQL 17.12.0.012 (must be re-confirmed before capture)

The following are expressly excluded:

- Production project `Digital-Solutions-MiniMart` (`aduhbunvufcrzoqcltgg`).
- Production repository branch `main`, merge, deployment, publication or release.
- Any schema, data, role, membership, ACL, ownership, default privilege, RLS, function, trigger or migration change.
- Any query that writes, calls functions with side effects, takes locks beyond ordinary SELECT requirements, or changes session/database state.
- Any attempt to elevate the capture role or inspect password-bearing role data.

## Proposed execution sequence — not yet approved

1. Confirm the user explicitly approves this exact disposable project and read-only query set.
2. Connect to the named disposable project using its existing authorized connection; do not create a Supabase branch or new billable resource.
3. Execute Q0 alone first. Stop unless the engine major version is 17 and the returned project identity matches the named disposable project.
4. Execute Q1–Q13 as catalog inventory/ACL evidence, preserving raw outputs and query identifiers.
5. Execute Q14–Q19 only after the policy manifest is reviewed and the exact expected principal × object × privilege tuples are fixed. The current candidate lists are illustrative, not approved policy.
6. Record per-family visibility/capability evidence. If a family cannot be proven complete, mark it incomplete/unobservable; do not infer an empty set or false privilege.
7. Do not serialize a complete or approved snapshot until object identity normalization, exclusions, tuple counts and all capability outcomes reconcile with v2.1.
8. Stop after collection. No remediation or follow-up writes are in scope.

## Mandatory preflight decisions

- **Scope:** Replace the illustrative `public` / `private` filter with a reviewed schema/object scope. Include/exclude platform-managed and extension-owned objects by a versioned manifest. Explicitly decide whether database, large-object, foreign-data-wrapper, foreign-server, language, tablespace and parameter ACL families are in scope; otherwise add reviewed exclusions and counts.
- **Principals:** Confirm which named roles actually exist and are in policy scope. Missing roles are not silently skipped.
- **Effective matrix:** Approve each expected privilege tuple and expected tuple count before running Q14–Q19. Do not use the observed grants to define the expected matrix.
- **Role-name resolution:** Preserve catalog object/membership/ACL rows even if a role OID cannot be mapped to a visible role name. Keep raw role OIDs and an explicit unresolved-name status; never use an inner join to `pg_roles` that silently drops the underlying row.
- **Catalog visibility:** Confirm whether the chosen capture role can enumerate each required family. Successful query execution and `has_table_privilege(current_user, ...)` diagnostics alone are insufficient. PostgreSQL `pg_table_is_visible()` and related `*_is_visible()` functions describe search-path name resolution, not catalog row visibility or permission completeness. Hosted-platform catalog filtering/visibility must be assessed separately.
- **Object identities:** Type stable names must include schema + catalog type name; `format_type()` is display-only. Routine identity arguments from `pg_get_function_identity_arguments()` can depend on `search_path`; capture `search_path` and normalize every argument type to a schema-qualified catalog identity before creating the stable overload key. Generated row types need a reviewed inclusion rule.
- **Privilege applicability:** Classify privileges that do not apply to a particular object kind as not-applicable/unsupported with reasons, not false denials.
- **PostgreSQL 17 specifics:** Verify catalog columns and inquiry-function signatures against the actual 17.12 server. Any mismatch is a hard stop.

## Known limitations of the current SQL proposal

The file is a review draft, not a validated collector or serializer:

- It contains illustrative schema and role lists.
- It does not yet emit the complete v2.1 JSON envelope, 17 capability declarations, reviewed exclusion manifest, or policy-manifest tuple rows.
- Type inventory includes candidate implicit/generated types and requires normalization and deduplication. The SQL now emits schema-qualified catalog type names as the provisional stable name, while formatted type text is diagnostic only.
- Routine overload identity is not yet canonical: `pg_get_function_identity_arguments()` is retained as diagnostic text and may vary with `search_path`. The serializer must normalize argument type identities before it can produce stable cross-installation keys.
- Relation privilege probes are broad; privilege applicability needs a policy-driven filter.
- The current query set does not cover database, large-object, foreign-data-wrapper, foreign-server, procedural-language, tablespace, or parameter ACL families. Each must be explicitly scoped in or accounted for by a reviewed exclusion entry and observed family count; absence from the query set is not a zero-object finding.
- A successful catalog query does not prove that the capture role saw every row. Role-name joins must not filter evidence: unresolved owner/grantee/grantor names retain their catalog OIDs and explicit status.
- ACL inquiry functions are pre-RLS evidence and do not test tenant isolation or runtime row access.
- Static tests guard obvious read-only shape and key contract markers only. They are not a PostgreSQL parser or hosted-engine validation.


## ACL-family coverage decision record

- Review the companion document `docs/REUSABLE-KIT-PERMISSION-COLLECTOR-V2.1-ACL-FAMILY-COVERAGE-REVIEW.md` before changing Q0–Q19 or approving a capture.
- Record one explicit outcome for each of the seven families: included and observable, included but partially observable, or excluded by policy.
- The large-object family must not claim an effective privilege result using an inquiry function that is not documented for PostgreSQL 17. Parameter ACLs must not infer zero effective access from a missing `pg_parameter_acl` row and must not fabricate an owner/default ACL.
- Confirm the exact capability/exclusion status values against the v2.1 JSON schema before using them. The companion review is a design proposal, not an authorization to execute new queries.

## v2.1 schema compatibility blocker

The strict v2.1 schema currently models only six object families and its capability, inventory, effective-coverage and exclusion-count structures reject additional family keys. The seven ACL families in the companion coverage review therefore cannot be represented faithfully in the existing v2.1 envelope. Do not add SQL for them or claim they are covered by a v2.1 exclusion manifest. Keep v2.1 immutable; resolve the product scope as a documented six-family boundary or design a separately versioned v2.2 contract with matching fixtures, comparator and tests. This is a design gate, not execution approval.

## Stop conditions

Stop without further queries if project identity or engine version mismatches, required roles are absent unexpectedly, catalog visibility is uncertain, the policy manifest is not approved, any query errors, or any statement is not demonstrably read-only.

## Approval record required before execution

A new user approval must name the disposable project and explicitly authorize:
- the exact query file/revision;
- Q0–Q13 inventory capture;
- whether Q14–Q19 effective probes are included, with the approved tuple matrix;
- preservation of returned catalog data for the v2.1 offline review;
- the stop conditions above.

Prior approvals for temporary role/ACL feasibility tests do not authorize this collector run. The word “Continue” is not execution approval.

## Post-run verification

If separately approved and run, report the exact project ref, engine version, query groups completed, capability gaps, and whether any query failed. Confirm that no writes, role changes, migrations, deployments or production access occurred. A collector snapshot is evidence for review, not a security certification or permission baseline.
