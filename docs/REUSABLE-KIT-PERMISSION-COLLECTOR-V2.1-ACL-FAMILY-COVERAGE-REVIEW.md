# PostgreSQL 17 ACL-family coverage review — collector v2.1

**Status: design review only. No SQL execution is authorized.**

This document closes a documentation gap in the v2.1 collector: seven grantable ACL families are absent from Q0–Q19. They must not be represented as empty or implicitly out of scope. The entries below are proposed coverage decisions for human review, not an approved policy manifest.

## Coverage matrix

| ACL family | Catalog evidence to inventory | Owner / default handling | Effective privilege inquiry | Current v2.1 status |
|---|---|---|---|---|
| Database | pg_database.datacl, database OID/name, datdba | Owner OID is datdba; expand NULL ACL with acldefault('d', datdba) | has_database_privilege; enumerate the approved database × principal × privilege matrix | Not collected |
| Large object | pg_largeobject_metadata.lomacl, lomowner, large-object OID | Owner OID is lomowner; expand NULL ACL with acldefault('L', lomowner) | PostgreSQL 17 has no documented has_largeobject_privilege inquiry function. ACL expansion is evidence, not a substitute for a supported effective check | Not collected; effective-check gap |
| Foreign-data wrapper | pg_foreign_data_wrapper.fdwacl, wrapper OID/name, fdwowner | Owner OID is fdwowner; expand NULL ACL with acldefault('F', fdwowner) | has_foreign_data_wrapper_privilege; enumerate applicable approved privileges | Not collected |
| Foreign server | pg_foreign_server.srvacl, server OID/name, srvowner | Owner OID is srvowner; expand NULL ACL with acldefault('S', srvowner) | has_server_privilege; enumerate applicable approved privileges | Not collected |
| Procedural language | pg_language.lanacl, language OID/name, lanowner | Owner OID is lanowner; expand NULL ACL with acldefault('l', lanowner) | has_language_privilege; enumerate applicable approved privileges | Not collected |
| Tablespace | pg_tablespace.spcacl, tablespace OID/name, spcowner | Owner OID is spcowner; expand NULL ACL with acldefault('t', spcowner) | has_tablespace_privilege; enumerate applicable approved privileges | Not collected |
| Configuration parameter | pg_parameter_acl.parname, paracl | No object-owner column; do not invent an owner or call acldefault with a fabricated owner. Catalog rows represent explicit parameter ACL state; missing rows do not establish absence of effective privileges | has_parameter_privilege against an explicitly approved parameter-name set and principal/privilege matrix | Not collected; parameter enumeration and default-state gap |

## Required interpretation rules

1. **Keep catalog evidence separate from effective checks.** Raw ACL state and aclexplode output describe catalog ACL evidence. Inquiry functions report effective privilege for the named principal/object tuple. Neither alone proves hosted catalog completeness or application-level authorization.
2. **Preserve unresolved role evidence.** For every ACL family, retain raw grantee and grantor OIDs, including OID zero for PUBLIC. Use left joins for role-name decoration. A missing role-name mapping must not discard the source row.
3. **Preserve NULL-versus-explicit ACL state.** Record whether the source ACL is NULL before expanding it with the correct acldefault object code. Do not conflate hard-wired defaults with explicit ACL entries.
4. **Use exact, case-sensitive PostgreSQL 17 ACL codes.** The codes relevant here are d database, L large object, F foreign-data wrapper, S foreign server, l language, t tablespace, and p configuration parameter. The uppercase S is foreign server; sequence ACLs use lowercase s.
5. **Do not invent effective checks.** In particular, do not substitute an undocumented PostgreSQL 17 large-object privilege function. Mark the family as effective_check_unavailable (or the exact v2.1 schema enum once confirmed), retain ACL evidence, and block any claim of complete effective-privilege coverage.
6. **Parameter ACLs need their own semantics.** pg_parameter_acl has no owner field. It records explicit ACL entries; absence of a row is not a proof that the parameter has no effective privileges. Parameter names must come from a reviewed allowlist/catalog inventory, and each effective check must record the exact parameter name and privilege tested.
7. **Scope is not automatically global.** Database, tablespace, language, FDW, server and large-object inventories may expose platform-managed or cluster-wide objects. Define reviewed inclusion/exclusion rules and expected family counts. A family excluded from the product-kit baseline still needs an explicit exclusion reason, scope boundary and observed-count/capability record.
8. **Privilege applicability must be explicit.** Do not treat a privilege unsupported for a particular object or parameter as false. Use a schema-approved not-applicable/unsupported status with a reason.
9. **Catalog visibility must be independently assessed.** A successful SELECT, a nonempty result, or an effective privilege inquiry does not prove that the capture role can enumerate every row in a hosted PostgreSQL catalog.

## Proposed decision before collector execution

The v2.1 contract/schema must be checked for exact capability and exclusion enums before any SQL is added. Then the reviewer must choose one of these outcomes per family:

- **Included and observable:** inventory, raw ACL expansion, role OID preservation, effective checks where PostgreSQL 17 supports them, expected counts and visibility evidence are all specified.
- **Included but partially observable:** retain available evidence, declare the exact missing capability (for example, large-object effective inquiry), and prohibit a complete snapshot claim.
- **Excluded by policy:** record a versioned reason, scope boundary, observed count if safely available, and the fact that the family is intentionally outside the product baseline. Exclusion must not be confused with zero objects or zero grants.

No family should be silently omitted. No family should be added to executable SQL until its catalog columns, inquiry-function signatures, scope and schema representation have been independently reviewed against the actual PostgreSQL 17 target.

## Safety boundary

This is a documentation-only design artifact. It does not authorize connecting to either Supabase project, running SQL, changing roles/ACLs/RLS, applying migrations, or touching production. The disposable-project execution gate remains separate and requires fresh exact approval.
## Contract compatibility blocker discovered during schema review

The current v2.1 JSON schema cannot faithfully encode these seven families. This is a hard design blocker, not merely a missing SQL query:

- The required capability object has exactly 17 named properties and rejects additional properties; none represents database, large-object, FDW, foreign-server, language, tablespace or parameter ACL coverage.
- The object inventory and effective-coverage object_type enums allow only schema, relation, column, sequence, routine and type.
- The exclusion manifest observed-count object has exactly those same six keys and rejects additional properties.
- The owner, ACL and default-ACL records require fields that do not cleanly represent ownerless parameter ACL evidence or all cluster-level object identities.

Consequently, the current strict v2.1 contract cannot truthfully mark these families included, partially observable, or excluded with family-level counts. Do not add ad hoc JSON properties, overload existing object types, or claim the v2.1 envelope accounts for them.

**Required resolution:** keep the v2.1 contract immutable. Either (a) formally constrain v2.1 to its six declared families and state that the seven additional families are outside the v2.1 contract—not represented as zero—or (b) design a separately versioned v2.2 contract with explicit capability keys, object-family enums, owner-optional ACL evidence, parameter-specific evidence, effective-coverage statuses and per-family exclusion counts. Any v2.2 work needs its own schema, fixtures, comparator and tests before SQL is expanded.

Until that contract decision is made, the seven-family matrix in this document is a gap register only. It is not a valid v2.1 exclusion manifest and does not authorize modifying Q0–Q19.