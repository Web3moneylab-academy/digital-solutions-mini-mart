# Permission catalog v2.1 — offline test plan

The v2.1 schema and comparator are synthetic/offline only. Tests must not connect to PostgreSQL or Supabase.

| Case | Fixture | Required result |
|---|---|---|
| INV-01 | SQL NULL ACL, zero expanded rows | Inventory says null_default; no fabricated ACL row |
| INV-02 | Explicit empty ACL, zero expanded rows | Inventory says explicit; distinct from INV-01 |
| INV-03 | PUBLIC and multiple grantors | All grant rows and grantor/grant option differences retained |
| INV-04 | Column UPDATE grant without table UPDATE | Column inventory and ACL compared independently |
| INV-05 | Overloaded routines | Distinct stable routine identities |
| INV-06 | Global and schema default ACLs | Scope and creator preserved |
| INV-07 | Different creator roles | Creator roles never collapse |
| CAP-01 | Column ACL capability incomplete | Completeness blocked |
| CAP-02 | Required role visibility absent | Not complete unless explicitly reviewed as not applicable; otherwise blocked |
| EFF-01 | Evaluated false inquiry | Explicit false result accepted as evaluated |
| EFF-02 | Unsupported/unobservable inquiry | No fabricated false result; completeness blocked |
| EFF-03 | Expected tuple missing from coverage/results | Completeness blocked |
| EXC-01 | Platform object with manifest entry | Counted as excluded, not covered |
| EXC-02 | Unclassified object | Inventory/exclusion completeness blocked |
| RLS-01 | ACL inquiry true for table operation | Still explicitly pre-RLS |
| MEM-01 | Distinct ADMIN/INHERIT/SET flags | All preserved and compared |
| KEY-01 | Duplicate normalized identity | Fail closed |
| KEY-02 | OID-only change | Stable logical identity remains unchanged |

The tests also verify strict schema validation, missing sections, unknown fields, comparator mismatches, approved policy tuple counts, diagnostic OID stability, and unchanged v2 compatibility. No test result certifies a live database or tenant isolation.
