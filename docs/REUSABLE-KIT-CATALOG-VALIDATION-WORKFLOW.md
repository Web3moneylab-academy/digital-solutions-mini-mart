# Schema snapshot, expected manifest and comparison workflow

**Status: implementation guidance; not a release approval.**

## Purpose

The catalog workflow is intended to detect structural drift between a reviewed
expected database contract and an actual installation. It is a verification
aid, not a complete security proof or migration runner.

## Files

- `docs/sql/REUSABLE-KIT-READ-ONLY-CATALOG-SNAPSHOT.sql`: SELECT-only catalog
  inventory query. It has not yet been executed as part of this workflow.
- `docs/REUSABLE-KIT-EXPECTED-CATALOG-MANIFEST-DRAFT.json`: deliberately
  unapproved starter template. Empty required sections are intentional.
- `scripts/schema_catalog_compare.py`: fail-closed comparison command.
- `tests/test_schema_catalog_compare.py`: synthetic unit tests for comparator
  behaviour; no database is used.

## Intended sequence

1. Resolve the schema acceptance checklist and all outstanding product/security
   decisions.
2. Review the snapshot SQL for the target hosted PostgreSQL version.
3. Obtain explicit approval for a read-only run against the named disposable
   validation project. Never point this workflow at production by default.
4. Preserve the returned JSON document and its digest with project, engine
   version, capture date and source commit metadata.
5. Build a complete expected manifest from the approved schema contract.
   Include intentional absence decisions; do not silently omit objects.
6. Keep the manifest at `status: "draft"` until the expected inventory has
   been independently reviewed and approved.
7. Run the comparator against the approved manifest and actual snapshot.
8. Investigate every mismatch. Do not normalize away unexpected drift without
   a documented, reviewed decision.

## Local unit tests

From the repository root:

```sh
python3 -m unittest discover -s tests -p 'test_schema_catalog_compare.py' -v
```

These tests exercise the comparator with synthetic objects. They do not prove
that the SQL snapshot executes on the hosted engine or that a real installation
matches the contract.

## Comparison command

```sh
python3 scripts/schema_catalog_compare.py expected.json actual.json
```

Exit codes:

- `0`: all required catalog sections match an explicitly approved manifest.
- `1`: comparison failed closed because of drift, missing expectations or
  incompatible metadata.
- `2`: input/usage error.

## Known coverage gaps

The current snapshot/comparator contract does not yet establish:

- Effective privileges after role inheritance and membership options.
- Table, column, sequence, schema and function ACLs, including PUBLIC.
- Role membership edges and grant options.
- Complete extension inventory and hosted platform compatibility.
- API exposure and runtime RLS behaviour.
- Tenant isolation under real authenticated sessions.
- Concurrency, transaction rollback, checkout idempotency or business workflow
  correctness.

These gaps must be addressed through separate reviewed inventory and runtime
tests before the catalog comparison can be treated as a release gate.

## Safety boundaries

- No database connection is made by the unit tests or comparator.
- The snapshot SQL is read-only, but still requires explicit approval before
  execution against a database.
- No production SQL, migration, merge, deployment or release is authorized by
  this workflow.
- A passing catalog comparison is necessary evidence only; it is not sufficient
  evidence for production readiness.
