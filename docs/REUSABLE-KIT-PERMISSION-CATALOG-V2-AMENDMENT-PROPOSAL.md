# Permission catalog v2 contract amendment proposal

**Status: proposal only. The current v2 schema, fixtures, and comparator remain unchanged.**
**Scope: design and synthetic-data planning only. No database connection or SQL execution is authorized.**

## 1. Purpose

The PostgreSQL 17 / Supabase source-map review identified six gaps that prevent the current v2 document from proving complete permission-catalog coverage. This proposal defines the smallest additive v2.1-style contract amendment to address them before collector implementation.

This is not an approved security baseline, migration, collector query, or authorization to inspect any Supabase project.

## 2. Proposed additive sections

### 2.1 object_inventory

Add a required `object_inventory` array containing one row for every in-scope securable object, whether or not it has an explicit ACL entry.

Each row should contain:

- `object_type`: normalized family (schema, relation, column, routine, type);
- `object_identity`: stable schema-qualified identity; routine identity includes identity arguments;
- `parent_identity`: parent relation identity for column rows, otherwise null;
- `owner_role`: owner identity;
- `acl_source`: catalog field or source family used;
- `acl_state`: exactly one of `null_default`, `explicit`, `not_applicable`, `unobservable`;
- `in_approved_scope`: boolean;
- `exclusion_reason`: null unless explicitly excluded.

Interpretation:
- `null_default` means the source ACL column was SQL NULL; it is not an empty ACL.
- `explicit` means the source ACL column was non-NULL, including an explicitly empty ACL array if the engine/catalog permits that state.
- `not_applicable` is only for object families without that ACL concept.
- `unobservable` is a visibility failure and must make the related capability incomplete.

The collector must not infer `acl_state` from the count of expanded ACL rows. The raw source nullness must be captured independently.

### 2.2 family-level capability matrix

Replace the single coarse raw-ACL capability with explicit capability keys for:

- `schema_acl`
- `relation_acl`
- `column_acl`
- `sequence_privileges`
- `routine_acl`
- `type_acl`
- `role_visibility`
- `schema_visibility`
- `object_inventory_visibility`
- `membership_visibility`
- `default_acl_visibility`
- `effective_schema_privileges`
- `effective_relation_privileges`
- `effective_column_privileges`
- `effective_sequence_privileges`
- `effective_routine_privileges`
- `effective_type_privileges`

Each entry retains `status` (`complete`, `unsupported`, or `incomplete`) and `reason`. If a required family is unsupported or incomplete, the overall capture cannot be approved. The legacy aggregate key may be retained temporarily for compatibility, but must equal the conservative aggregate: complete only when every required family is complete.

### 2.3 effective_privilege_coverage

Add an explicit coverage declaration for the intended principal × object × privilege evaluation matrix. A result row records a boolean grant; the coverage declaration records which tuples were expected and whether they were evaluated.

Each coverage item should include:
- principal role;
- object type and stable object identity;
- optional column name;
- privilege name;
- evaluation status (`evaluated`, `unsupported`, `unobservable`, `not_applicable`);
- evaluation method or a stable method identifier;
- reason when not evaluated.

A missing effective result must never be interpreted as `false`. A tuple is a negative grant only when the inquiry was actually evaluated and returned false.

The expected matrix must be generated from a reviewed policy manifest, not from whichever rows happen to be visible during collection.

### 2.4 exclusion_manifest

Add a versioned, reviewable exclusion manifest containing:
- manifest identifier and revision;
- excluded schema/object-family or explicit object identity;
- exclusion category (platform-managed, extension-managed, outside approved application scope, other reviewed reason);
- reason and reviewer decision reference;
- observed excluded-object count by family.

An exclusion must be visible in the output and must not count as successful coverage. Any object that cannot be classified against the manifest is an incomplete-capture condition. Do not silently suppress managed roles or platform objects.

### 2.5 RLS boundary declaration

Add a fixed interpretation declaration stating that effective privilege inquiry results are PostgreSQL ACL-level/pre-RLS results. The catalog must not label them as row access or tenant-isolation proof.

The declaration should identify RLS as a separate acceptance suite and include a status/reference for that suite only when such test evidence exists. No claim of RLS correctness may be derived from ACL inquiry results.

## 3. Approval and overall status rules

An approved catalog must require all of the following:

1. Every required object family has complete inventory and visibility.
2. Every in-scope object has exactly one inventory row.
3. Every object ACL state is explicit, including NULL-vs-non-NULL provenance.
4. Every required capability is complete.
5. Every expected effective privilege tuple is accounted for as evaluated, unsupported, unobservable, or not applicable; unsupported/unobservable required tuples block approval.
6. Every exclusion is represented by the reviewed manifest and reported count.
7. No required source family is omitted from the comparison.
8. RLS/runtime acceptance is reported separately and is not implied by this catalog.

The status `snapshot` may represent incomplete collection, but must retain explicit incompleteness. `approved` must be impossible when any required visibility, capability, matrix coverage, or exclusion accounting is incomplete.

## 4. Stable identity and comparator implications

- Keep OIDs as optional diagnostic metadata only; stable comparison keys use normalized names and identities.
- Include relation kind in object identity metadata so tables, views, materialized views, foreign tables, and sequences cannot collide.
- Include column identity with its parent relation.
- Use overload-safe routine identity arguments.
- Preserve grantor and grant-option values in raw ACL comparison.
- Preserve default ACL creator role and global/schema scope independently from current object ACL.
- Compare inventory and ACL provenance separately. Zero ACL entries does not imply no object or a NULL ACL.
- Compare effective coverage separately from effective result values. Missing coverage is not a false grant.

Comparator changes should be implemented only after the amendment is reviewed and accepted. Do not silently reinterpret existing v2 fixtures as if they contained the new evidence.

## 5. Synthetic fixture and test plan

Before any collector SQL is drafted, build offline synthetic fixtures for:

1. an object with a NULL ACL and zero expanded entries;
2. an object with a non-NULL explicit ACL and zero expanded entries;
3. an object with one or more explicit ACL entries, including PUBLIC and multiple grantors;
4. a relation with a column-level grant not represented by the table ACL;
5. a routine overload pair with distinct identity arguments;
6. global and schema-specific default ACL entries for different creating roles;
7. one object family with incomplete visibility;
8. one excluded platform-managed object with a manifest entry and count;
9. an expected effective-privilege tuple that is evaluated false;
10. an expected tuple that is unobservable or unsupported and therefore blocks approval;
11. a role membership edge with distinct ADMIN, INHERIT, and SET flags;
12. an ACL-level privilege result accompanied by an explicit statement that RLS is not evaluated.

Tests must verify schema validation, stable-key uniqueness, completeness gates, null-vs-explicit ACL provenance, expected-matrix accounting, exclusion accounting, and comparator fail-closed behaviour.

## 6. Non-goals

This proposal does not:
- implement or run a collector;
- connect to the production or disposable Supabase project;
- execute even SELECT-only SQL;
- modify roles, memberships, ACLs, ownership, default privileges, RLS, policies, or application schema;
- approve a permission baseline;
- merge, deploy, or release the branch.

## 7. Review decision required

Before schema/comparator changes, review and explicitly accept or revise:
- the `object_inventory` representation and ACL state enum;
- the family-level capability names and required-family list;
- the expected effective-privilege coverage manifest;
- exclusion manifest governance and count semantics;
- the fixed ACL/pre-RLS interpretation boundary;
- the proposed synthetic fixture cases.

Until that review, the existing v2 contract remains unchanged and must not be described as fully capturing ACL provenance or complete family-level visibility.
