# Permission Catalog v2.3 — Pre-Implementation Audit Checklist

**Status:** Documentation-only gate; not an implementation record.  
**Target branch:** `product-kit-foundation`  
**Scope:** Offline canonical-identity parser and tests only, if separately approved.

This checklist translates the v2.3 requirements and implementation proposal into evidence that must be collected before, during, and after the isolated implementation. An unchecked item is not assumed to have passed.

## 1. Authorization and change boundary

- [ ] Obtain explicit approval for the exact isolated parser, offline tests, and pinned development dependency.
- [ ] Confirm the target branch is `product-kit-foundation` and record its current head before editing.
- [ ] Confirm the working diff contains only the approved parser, test, and development-dependency files; CI changes require separate review/approval if not included in the approved scope.
- [ ] Do not access or modify production Supabase, run SQL, apply migrations, change ACLs, or alter production data.
- [ ] Do not merge, deploy, publish, or change the default branch.
- [ ] Do not incur paid service or infrastructure charges.
- [ ] Preserve v2.2 files and behavior; do not refactor unrelated code.

**Stop condition:** If the target branch, approval scope, or repository state differs from these conditions, stop before writing.

## 2. Dependency and supply-chain evidence

- [ ] Verify the exact `rfc8785==0.1.4` package artifact and recorded checksum against the authoritative package index.
- [ ] Record the package source, version, artifact filename, checksum algorithm, checksum value, and license.
- [ ] Confirm the dependency is added only to the development dependency file.
- [ ] Confirm the runtime application dependency set is unchanged.
- [ ] Install from the pinned development dependency file in a clean, isolated environment.
- [ ] Record the Python version and package installation result.
- [ ] Confirm the implementation uses the library's canonical UTF-8 byte output directly.
- [ ] Confirm no fallback to `json.dumps(sort_keys=True)`, custom partial canonicalization, or silent alternate serializer exists.

**Stop condition:** Artifact mismatch, ambiguous provenance, license incompatibility, or non-reproducible installation blocks implementation acceptance.

## 3. Strict input parsing

- [ ] Decode input as strict UTF-8; reject invalid byte sequences.
- [ ] Reject duplicate object keys before conversion to ordinary dictionaries.
- [ ] Reject non-standard JSON constants such as NaN and Infinity.
- [ ] Reject malformed JSON and trailing non-whitespace data.
- [ ] Validate the complete identity schema, including required fields, allowed values, and forbidden extra fields.
- [ ] Preserve exact catalog identifier spelling and case.
- [ ] Do not trim, case-fold, or Unicode-normalize identity strings.
- [ ] Reject unsupported or unresolved identity forms rather than guessing.
- [ ] Keep parsing deterministic and independent of locale, current time, environment variables, network, and database state.

## 4. Canonical identity and digest behavior

- [ ] Serialize valid identity objects using RFC 8785 JCS.
- [ ] Hash the exact canonical UTF-8 bytes with SHA-256.
- [ ] Keep the structured logical identity separate from source-local evidence such as OIDs and capture identifiers.
- [ ] Include the full parent relation identity in column identity.
- [ ] Preserve ordered routine input argument type identities in routine identity.
- [ ] Keep semantic evidence that is intentionally excluded from identity (for example collation or variadic metadata) outside the identity digest.
- [ ] Treat array identity as structured element-type identity and require the documented array-handler evidence; do not infer array status from `typelem` alone.
- [ ] Do not claim large objects have a portable logical identity where only source-local OID evidence exists.

## 5. Required test groups

### RFC 8785 conformance
- [ ] Run the upstream RFC 8785/JCS conformance vectors relevant to the supported JSON domain.
- [ ] Include property ordering behavior that distinguishes UTF-16 code-unit ordering from generic Unicode code-point ordering.
- [ ] Include escaping, control characters, and non-ASCII strings.
- [ ] Verify canonical output is bytes and digest input is exactly those bytes.

### Project identity vectors
- [ ] Verify all original canonical identity vectors.
- [ ] Verify expanded vectors V4–V10 and their expected SHA-256 digests.
- [ ] Verify NFC and NFD spellings remain distinct when exact source strings differ.
- [ ] Verify routine argument order changes identity.
- [ ] Verify source OID changes do not alter portable logical identity.
- [ ] Verify capture/source identity changes are reflected only in source-local evidence as specified.

### Rejection vectors
- [ ] Run all documented negative vectors: duplicate keys, invalid UTF-8, missing/empty fields, unknown family, extra properties, missing/wrong parent, unresolved routine type, contradictory array evidence, floating-point values, mismatched algorithm/digest, comparison-scope mismatch, and cross-capture OID confusion.
- [ ] Assert rejection type and a stable, useful error category; avoid brittle full traceback assertions.

### Determinism and isolation
- [ ] Confirm equivalent JSON property order and insignificant whitespace produce the same digest.
- [ ] Confirm case and exact Unicode representation changes produce the expected distinct identity.
- [ ] Confirm repeated runs produce identical output.
- [ ] Confirm tests make no network calls and require no Supabase credentials, database URL, or live service.
- [ ] Confirm tests do not read secrets or depend on developer-specific local files.

## 6. Regression and CI evidence

- [ ] Run the existing v2.2 test suite unchanged.
- [ ] Run the complete repository test suite in a clean checkout.
- [ ] Verify the dependency install and tests work without a developer's pre-existing environment.
- [ ] Inspect the actual CI workflow files before proposing or changing CI configuration; do not guess workflow filenames.
- [ ] If CI changes are proposed, show and review the exact workflow diff separately before applying them.
- [ ] Record exact commands, Python version, dependency versions, exit codes, and test counts.
- [ ] Confirm the final diff has no generated caches, credentials, local configuration, or unrelated edits.

**Important:** A missing workflow run or an unexecuted test is not a pass. Report it as not run/not verified.

## 7. Final review and acceptance record

- [ ] Review the complete diff against the approved file allowlist.
- [ ] Verify every required positive and negative vector is actually exercised by an automated test.
- [ ] Verify no SQL, migration, database collector, production configuration, merge, or deployment change is present.
- [ ] Record commit SHA and changed-file list.
- [ ] Record test results and unresolved limitations.
- [ ] Leave the work on `product-kit-foundation`; do not merge or deploy without separate explicit approval.

## 8. Current evidence status

At the time this checklist was added:

- The v2.3 requirements, identity design, decision/test-vector documents, RFC 8785 review, PostgreSQL 16–18 review, and implementation proposal are documentation artifacts.
- The implementation proposal identifies `rfc8785==0.1.4` as a candidate; it has not been installed as part of this documentation-only work.
- The parser and v2.3 executable tests have not been implemented by this checklist.
- RFC conformance tests using the pinned package have not been run.
- No claim is made that v2.3 CI has passed.
- No database or production operation is authorized by this document.

## Related documents

- [v2.3 requirements and offline test plan](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-REQUIREMENTS-AND-OFFLINE-TEST-PLAN.md)
- [Canonical object identity design](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CANONICAL-OBJECT-IDENTITY-DESIGN.md)
- [Canonical identity decisions and test vectors](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CANONICAL-IDENTITY-DECISIONS-AND-TEST-VECTORS.md)
- [Expanded canonical identity test vectors](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-EXPANDED-CANONICAL-IDENTITY-TEST-VECTORS.md)
- [RFC 8785 Python implementation review](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-RFC8785-PYTHON-IMPLEMENTATION-REVIEW.md)
- [PostgreSQL 16–18 version matrix](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-POSTGRESQL-16-18-VERSION-MATRIX.md)
- [Offline RFC 8785 implementation proposal](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-OFFLINE-RFC8785-TEST-IMPLEMENTATION-PROPOSAL.md)
