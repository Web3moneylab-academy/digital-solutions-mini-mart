# Permission catalog v2 comparator

The v2 comparator is deliberately separate from `schema_catalog_compare.py`;
the v1 structural comparator remains unchanged.

## Usage

```bash
python -m pip install -r requirements-dev.txt
python scripts/permission_catalog_v2_compare.py approved_expected_v2.json actual_snapshot_v2.json
```

The expected document must be an approved v2 manifest. The actual document must
be a v2 snapshot. Both must pass the v2 JSON Schema, declare complete catalog
visibility and complete required capabilities, and use the same PostgreSQL
major version and scope.

The comparator checks stable keys and complete row values for role membership
edges (including ADMIN/INHERIT/SET options), object ownership, raw ACL entries
(including grantor, grant option as a compared value, and column-level grants), default ACL entries
(including creating role and global-vs-schema scope, with grant options compared as values), and effective privileges.

## Deliberate limitations

- Synthetic/offline only; no database connection or SQL execution.
- It compares supplied evidence; it cannot prove the collector saw every
  catalog row or that catalog visibility is genuinely complete.
- It does not compute effective privileges from ACLs; those must be captured
  using PostgreSQL privilege inquiry functions by a separately reviewed
  collector.
- It does not model RLS policies or prove runtime tenant isolation.
- Null ACL versus explicit ACL semantics must be preserved by the collector;
  the v2 row model records expanded entries, while the structural/raw snapshot
  provenance must retain enough information to distinguish these states.
- It does not auto-correct drift, whitelist differences or mutate permissions.
