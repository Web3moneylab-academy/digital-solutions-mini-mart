# Permission catalog v2 amendment — synthetic acceptance matrix

**Status: test-design only. No schema/comparator implementation and no database access.**
**Branch target:** `product-kit-foundation`.

This matrix translates the amendment proposal into offline test cases. It is intentionally not a v2 snapshot and contains no observed production or disposable-project data.

| ID | Synthetic input condition | Required expected result |
| --- | --- | --- |
| INV-01 | In-scope relation has SQL NULL ACL and no expanded entries | Inventory row exists with `acl_state=null_default`; no fabricated ACL row |
| INV-02 | In-scope relation has non-NULL ACL and zero expanded entries | Inventory row exists with `acl_state=explicit`; distinct from INV-01 |
| INV-03 | Relation has explicit PUBLIC and named-role grants from separate grantors | All grant rows retained; grantor and grant-option differences compare |
| INV-04 | Column has UPDATE grant while parent relation ACL has no UPDATE grant | Column inventory and ACL row remain independently visible |
| INV-05 | Two overloaded routines share a name but have different identity arguments | Two unique routine identities; no collision |
| INV-06 | Same creating role has global and schema-specific default ACL rows | Both scopes remain distinct |
| INV-07 | Different creating roles have different default ACLs | Rules never collapse across creator role |
| CAP-01 | Column ACL catalog family cannot be completely observed | Column capability incomplete; approval blocked |
| CAP-02 | Required role is absent or not visible | Explicit not-applicable decision only if reviewed; otherwise incomplete |
| EFF-01 | Expected inquiry executes and returns false | Coverage status evaluated; result row is_granted=false |
| EFF-02 | Expected inquiry cannot execute or object is not observable | Coverage status unsupported/unobservable; no synthetic false result |
| EFF-03 | Expected matrix tuple is absent from both coverage and result arrays | Approval blocked as unaccounted tuple |
| EXC-01 | Platform object is excluded by a versioned manifest entry | Exclusion reason and count recorded; excluded object does not count as covered application object |
| EXC-02 | Object is omitted without matching include/exclude classification | Inventory completeness fails |
| RLS-01 | Effective ACL inquiry returns true for a table operation | Output still labels result ACL-level/pre-RLS; no tenant-isolation conclusion |
| MEM-01 | Membership edge has distinct ADMIN, INHERIT and SET values | All three booleans preserved and compared |
| KEY-01 | Two rows share a normalized stable identity | Duplicate-key validation fails closed |
| KEY-02 | Diagnostic OID changes but normalized identity is stable | Comparator does not treat OID-only change as a different logical object |

## Approval-gate oracle

A synthetic document may be considered structurally complete only when:
- every required inventory family is declared and accounted for;
- every in-scope object has one unique inventory identity;
- ACL provenance is present for every object where ACL state applies;
- all required capability families are complete;
- the effective-privilege expected matrix is fully accounted for;
- exclusions match the reviewed manifest and reported family counts;
- RLS is explicitly separate from ACL-level results.

Any missing or unobservable required tuple, unclassified object, duplicate identity, or incomplete capability must prevent approval.

## Implementation order after contract review

1. Approve or revise the amendment proposal.
2. Freeze the exact v2.1 JSON field names and enums.
3. Add a new v2.1 schema rather than mutating existing v2 silently.
4. Add positive and negative fixtures for every matrix row.
5. Implement a v2.1 comparator with independent inventory, ACL provenance, capability, exclusion and effective-coverage outcomes.
6. Add CI tests and confirm that v2 tests remain unchanged and passing.
7. Only then draft a SELECT-only collector query for review. Query execution still requires separate explicit approval for the named disposable project.

## Safety boundary

All cases above are synthetic. No SQL was run, no Supabase project was contacted, and no role, ACL, ownership, default privilege, RLS policy, application schema, production branch, deployment or release was changed.
