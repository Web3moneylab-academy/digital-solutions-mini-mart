# Reusable Kit permission-catalog coverage design

**Status: design proposal only. Not executable SQL, not an approved security baseline.**

## Why this extension is required

The current catalog snapshot records object definitions and a small set of role
attributes. It does not establish who can actually use or modify database
objects after direct grants, PUBLIC grants, role inheritance, membership options,
column-level grants and ownership are combined.

A schema-only comparison can therefore pass while a database remains over-
privileged. Permission inventory must become a separate, explicit comparison
contract before the reusable installer can be treated as security-validated.

## Proposed catalog sections for a future format version

Do not add these sections to format version 1 without a deliberate versioned
change to both snapshot and comparator.

### 1. Role membership edges

Capture each membership edge with at least:

- granted role and member role;
- grantor;
- admin option;
- inherit option;
- set option, where supported by the hosted PostgreSQL version.

Do not infer effective inheritance from the role's `rolinherit` flag alone.
Membership options and version-specific semantics must be represented.

### 2. Raw object ACL entries

Capture explicit ACL entries, preserving the distinction between:

- owner privileges;
- grants to named roles;
- grants to PUBLIC;
- grant options;
- grantor identity;
- null/default ACL state versus explicit ACL entries.

Required object families include:

- schemas;
- tables, partitioned tables and views;
- individual table columns;
- sequences;
- functions and procedures;
- types where application code depends on type usage.

Use stable object identity fields, not OIDs alone. OIDs are useful within one
snapshot but are not stable cross-installation identifiers.

### 3. Effective privilege evaluation

Raw ACLs are not enough. The validation report should separately evaluate
effective privileges for the relevant application roles and object families.

At minimum, assess:

- schema USAGE and CREATE;
- table SELECT, INSERT, UPDATE, DELETE, REFERENCES and TRIGGER;
- column-level SELECT, INSERT, UPDATE and REFERENCES where applicable;
- sequence USAGE, SELECT and UPDATE;
- function/procedure EXECUTE;
- ownership and role membership paths;
- PUBLIC access;
- privileges inherited through memberships.

Record the principal, object identity, privilege, grant path/category and
whether the privilege is expected, denied or requires review.

Avoid treating a single `has_*_privilege` result as a full explanation of the
grant path. Keep raw ACL and membership evidence alongside effective results.

### 4. Role attributes and ownership

Retain role attributes, and additionally inventory application-object owners.
Check the intended properties of the dedicated function-owner role:

- NOLOGIN;
- no superuser, create-role, create-database or replication capability;
- no BYPASSRLS;
- no unintended membership in privileged roles;
- no ownership of tenant data tables unless explicitly justified.

Do not change or normalize platform-managed roles as part of this inventory.

## Required comparison behaviour

A future format version should:

1. Require every permission section to be present, including intentionally
   empty sections.
2. Reject duplicate or incomplete stable keys.
3. Compare raw ACL entries without discarding grantor, grantee or grant-option
   differences.
4. Compare role membership options, not just membership existence.
5. Compare effective privilege results for a documented principal/object
   matrix.
6. Fail on unexpected grants, including PUBLIC and column-level grants.
7. Report unsupported privilege categories or engine features as incomplete,
   never as a clean pass.
8. Include a scope and PostgreSQL major/minor version compatibility declaration.

## Hosted PostgreSQL compatibility

Before writing executable catalog SQL:

- confirm the hosted PostgreSQL version and catalog columns;
- confirm the semantics and availability of membership option fields;
- test catalog visibility for the connection role;
- identify Supabase-managed roles and objects that must be observed but not
  modified;
- verify deterministic serialization across repeated read-only snapshots.

Do not assume catalog visibility is complete merely because a query returns
rows. Missing visibility must be reported as an inventory limitation.

## Security review matrix

| Question | Evidence required |
|---|---|
| Can anon access application tables? | Raw ACLs plus effective table/column privileges and RLS context |
| Can authenticated create objects? | Schema ACLs and effective CREATE privilege |
| Can PUBLIC execute functions? | Function ACLs including PUBLIC |
| Can a role inherit elevated privileges? | Membership edges and effective privilege paths |
| Can a user update a restricted column? | Table and column ACLs together |
| Can a sequence be consumed or advanced? | Sequence ACLs and effective privileges |
| Does function ownership match the trusted-role design? | Function owner, role attributes and membership inventory |
| Is a grant coming from a platform role? | Grantor/grantee and membership path; manual platform review |

## Explicit exclusions

This design does not authorize:

- execution of catalog SQL against any database;
- changes to global or schema default privileges;
- grants, revokes, ownership transfers or role membership changes;
- changes to Supabase-managed roles or schemas;
- production migrations, merge, deployment or release.

A passing permission inventory would still not prove runtime RLS behaviour,
authenticated tenant isolation, race safety or correct business workflows.
Those require separate controlled tests.
