# v2.3 CONS-01 — PostgreSQL Parameter-Name Evidence (16–18)

**Status:** Technical evidence addendum; interpretation remains proposed, not accepted.
**Target branch:** `product-kit-foundation`
**Scope:** Documentation only. No parser, tests, dependency, CI, SQL, database, Supabase, production, merge, or deployment changes.

## 1. Question investigated

Does upstream PostgreSQL 16, 17, and 18 provide an authoritative server-stored parameter-name value, and what semantics does that value represent?

## 2. Findings

### 2.1 Catalog field exists consistently

The official PostgreSQL catalog documentation for all three major versions defines `pg_proc.proargnames` as a `text[]` array containing function argument names. It documents that unnamed arguments are represented by empty strings and that array positions correspond to `proallargtypes` positions when that complete argument array is present. The field is NULL when no argument names exist.

This establishes a common catalog field for routine argument names across PostgreSQL 16, 17, and 18. It does not establish that every external capture API exposes this field or that it is the right field for every kind of parameter-like object.

### 2.2 Identifier parsing supplies server-normalized spelling

The official lexical rules for PostgreSQL 16, 17, and 18 state that unquoted identifiers are folded to lower case, while quoted identifiers preserve case and are case-sensitive.

The upstream source path corroborates the distinction in each stable major branch:
- `src/backend/parser/scan.l` sends ordinary unquoted identifiers through `downcase_truncate_identifier`.
- The quoted-identifier scanner path retains the delimited identifier text (with quoting escapes decoded) rather than applying the unquoted-name downcase path.
- `src/backend/commands/functioncmds.c` takes the parsed `FunctionParameter.name` and converts it to a text datum for the parameter-name array.
- `src/backend/catalog/pg_proc.c` stores that array in `pg_proc.proargnames`.

The examined source revisions were:
- PostgreSQL 16: `scan.l` 8a678f068e66fa90663a1bc6a0a66c1f9fc64304; `scansup.c` ed67f5f5fe25de8da081733805fa9794a222e589; `functioncmds.c` 8d575d5a13ffebaef67fc2a46a6456a336199414; `pg_proc.c` d91126d31989ca931e722dc015293e300ca44548.
- PostgreSQL 17: `scan.l` c97db946110abff0a0fd7d0984e7f7ea5db3e9b1; `scansup.c` 164e61ef8bb3006ad52a65cdb0246c23715f5de4; `functioncmds.c` e0c996f7d503b98c0000aee60f42c260bf7f6c17; `pg_proc.c` 6891e20dca3b8059ceb5d4530560481c7cbcc813.
- PostgreSQL 18: `scan.l` 08990831fe81ad463bceb8a8fcd52e63d230d81c; `scansup.c` 2feb2b6cf5a968e153ff4416e8223302f5702a08; `functioncmds.c` ac093fcd8f4228454d0111ff4965ef3f21219c28; `pg_proc.c` bd41d2f4c2bf0dee6fe4dba472569444b6c33323.

The `scansup.c` implementation is not a general Unicode case-folding algorithm. Therefore the portable contract must not replace PostgreSQL's parsed/stored value with client-side ASCII lowercasing or Unicode case folding.

### 2.3 Meaning of “canonical”

For PostgreSQL routine argument names, `pg_proc.proargnames` is a server-stored result of PostgreSQL's SQL identifier parsing and function-definition processing. It is therefore a defensible authoritative source value **when the target object is a PostgreSQL routine and the capture source demonstrably reads this catalog field (or a lossless server API exposing it)**.

It is not a separate canonical-name service, and it does not retain the original SQL token spelling or whether the identifier was quoted. For example, an unquoted mixed-case identifier is stored in folded form, while a quoted mixed-case identifier retains its case. The original declaration spelling must therefore be kept separately if it is needed as descriptive evidence; it cannot be reconstructed reliably from `proargnames` alone.

## 3. Revised technical assessment

The earlier statement “use a server-reported canonical parameter name” is technically achievable for PostgreSQL routine arguments if all of the following are true:

1. The identity family is explicitly limited to PostgreSQL routine argument metadata.
2. The capture implementation identifies the exact source as `pg_proc.proargnames` or a proven lossless equivalent.
3. It associates names with the correct routine identity and argument positions, accounting for `proargmodes` and `proallargtypes` where present.
4. It treats NULL, empty-string unnamed entries, missing metadata, and incomplete capture distinctly and deterministically.
5. It records PostgreSQL major version and source provenance as evidence outside the portable digest unless the identity schema later says otherwise.
6. It does not claim to recover original SQL source spelling from the catalog value.

If the current catalog/capture inventory does not expose this field, identity remains unresolved. A client-side fold is not an authorized fallback.

## 4. Remaining evidence and acceptance gates

Still required before CONS-01 acceptance:
- Confirm the actual capture query/API used by the Mini-Mart permission catalog and prove it reads `pg_proc.proargnames` without lossy transformation.
- Confirm how the capture model represents routines, procedures, input/output modes, unnamed parameters, and overload identity.
- Verify behavior on the actual hosted Supabase PostgreSQL major version and its supported upgrade path.
- Add reviewed vectors for unquoted mixed-case names, quoted mixed-case names, non-ASCII quoted names, unnamed parameters, and OUT/INOUT argument alignment.
- Reconcile all existing vectors and test 12 against this exact catalog-based rule.

The public upstream source review establishes cross-version implementation behavior, not hosted-environment validation, runtime testing, or project approval.

## 5. Decision status

**CONS-01 remains proposed and not accepted.** This evidence narrows the open question: PostgreSQL has a consistent server-stored routine-argument-name field, but the Mini-Mart capture path must be proven to expose it losslessly before it can be used as the comparison key.

## 6. References

- PostgreSQL 16 `pg_proc` catalog: https://www.postgresql.org/docs/16/catalog-pg-proc.html
- PostgreSQL 17 `pg_proc` catalog: https://www.postgresql.org/docs/17/catalog-pg-proc.html
- PostgreSQL 18 `pg_proc` catalog: https://www.postgresql.org/docs/18/catalog-pg-proc.html
- PostgreSQL 16 lexical structure: https://www.postgresql.org/docs/16/sql-syntax-lexical.html
- PostgreSQL 17 lexical structure: https://www.postgresql.org/docs/17/sql-syntax-lexical.html
- PostgreSQL 18 lexical structure: https://www.postgresql.org/docs/18/sql-syntax-lexical.html
- PostgreSQL 16 source files: https://github.com/postgres/postgres/tree/8a678f068e66fa90663a1bc6a0a66c1f9fc64304/src/backend/parser
- PostgreSQL 17 source files: https://github.com/postgres/postgres/tree/c97db946110abff0a0fd7d0984e7f7ea5db3e9b1/src/backend/parser
- PostgreSQL 18 source files: https://github.com/postgres/postgres/tree/08990831fe81ad463bceb8a8fcd52e63d230d81c/src/backend/parser

## 7. Authorization boundary

This addendum is documentation only. It does not authorize implementation, tests, dependency installation, CI/workflow changes, SQL, database, Supabase, production, merge, or deployment work.
