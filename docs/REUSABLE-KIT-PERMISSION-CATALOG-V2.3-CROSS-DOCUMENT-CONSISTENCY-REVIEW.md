# v2.3 Canonical Identity — Cross-Document Consistency Review

**Status:** Documentation-only audit; findings are not accepted design decisions.
**Target branch:** `product-kit-foundation`
**Scope:** Reconcile the canonical identity design, decisions/test vectors, traceability matrix, and approval boundary before implementation.

## 1. Purpose

A cross-document review identified areas where requirements are ambiguous or not fully aligned. This register records the issue, its implementation risk, and the evidence or decision needed. No parser, test code, SQL, database, Supabase, production, CI, merge, or deployment changes are authorized.

## 2. Findings

### CONS-01 — Configuration-parameter comparison key

**Conflicting statements**
- The canonical identity decisions document says to preserve source spelling and use a server-reported canonical parameter name where reliably available; otherwise identity is unresolved.
- Its required-test list says “Parameter comparison keys fold ASCII case only and preserve original spelling.”
- The canonical identity design says case-insensitive comparison semantics apply only to this family.

**Risk**
An implementation could apply ASCII folding even when the server-provided canonical name is available, or apply folding to non-ASCII input without a fully specified contract. That could create false matches or false unresolved results.

**Proposed resolution for review**
Use the server-reported canonical parameter name as the sole logical comparison key, provided the capture source and server version define that field as canonical and the collector records its provenance. Preserve the exact reported/source spelling separately as evidence. Do not apply an additional client-side case-folding or Unicode-normalization algorithm. If canonical-name provenance or availability cannot be established, mark the logical identity unresolved.

**Required evidence**
- Identify the exact PostgreSQL metadata source/API that supplies the canonical parameter name for each supported major version.
- Confirm whether it is guaranteed canonical for all supported parameter names, including extension-defined settings.
- Add positive and negative vectors for ASCII case variants, non-ASCII names, and unavailable canonical names.

**State:** Open — proposal only.

### CONS-02 — Comparison-scope authority and matching

**Current statements**
- The decisions document defines `comparison_scope_id` as a caller-declared opaque identifier.
- The design says logical identity is used for cross-snapshot comparison.
- The open-decisions register still marks comparison-scope serialization and differing-scope behavior as open.

**Risk**
A caller could accidentally or deliberately assign the same scope identifier to unrelated databases, causing the comparator to make unsupported cross-source equivalence claims.

**Proposed resolution for review**
Treat `comparison_scope_id` as an explicit authorization/context label, not proof that sources correspond. Require a separately documented source-pair or environment mapping assertion for each comparison. A scope mismatch, missing mapping, or ambiguous source pairing must fail closed for cross-source matching. The tool must not infer correspondence from database names, hostnames, project refs, or OIDs.

**Required evidence**
- Define who is allowed to assign and change scope IDs.
- Define how source-pair mapping is created, persisted, reviewed, and invalidated.
- Define behavior for restore, clone, rename, migration, and environment replacement.
- Add tests for same scope with missing mapping, different scope with an explicit mapping, duplicate source IDs, and capture reuse.

**State:** Open — proposal only.

### CONS-03 — Source database and capture identifier lifecycle

**Current statements**
The decisions document requires opaque `source_database_id` and unique `capture_id` UUIDs, while the identity design treats source identity as capture-local evidence.

**Risk**
Without lifecycle rules, restored or cloned databases may inherit identifiers and create accidental source identity collisions, or new captures may be incorrectly treated as the same immutable capture.

**Proposed resolution for review**
Define capture IDs as unique per immutable capture artifact. Define source database IDs as operator/capture-system assigned identities with an explicit clone/restore policy. A clone or restore must not silently inherit a source ID when it represents a distinct source lineage. Any intentional lineage continuity must be recorded as a separate reviewed relationship, not inferred from copied database contents.

**Required evidence**
- Define UUID generation and uniqueness guarantees.
- Define behavior for restore-in-place, point-in-time restore, clone, fork, and logical migration.
- Define immutability and retention requirements for capture manifests.
- Add tests for copied identifiers and accidental capture reuse.

**State:** Open — proposal only.

### CONS-04 — Relation inventory and ACL-bearing scope

**Current statements**
The decisions document describes the five relation kinds as the allowlist for objects modeled for relation-level ACLs and excludes indexes, TOAST relations, and composite-row catalog entries from that family.

**Risk**
The term “ACL-bearing” could be read as a claim that every allowlisted relation kind has identical privilege semantics or that excluded objects never have relevant privileges. Identity-family membership must not be mistaken for a complete privilege-coverage claim.

**Proposed resolution for review**
Name this an identity family allowlist for the current permission-catalog scope, not a universal PostgreSQL ACL inventory. Document privilege inquiry and supported privilege types separately for each family. Explicitly record exclusions as out-of-scope evidence, not as proof that no privilege or security concern exists.

**Required evidence**
- Per-kind privilege inquiry coverage for ordinary, partitioned, view, materialized-view, and foreign-table objects across PostgreSQL 16–18.
- Explicit treatment of sequence privileges and any separately modeled index/large-object privileges.
- Negative tests for unknown and excluded catalog kinds.

**State:** Open — proposal only.

### CONS-05 — Digest and identity-format envelope

**Current statements**
The identity tuple is described as `{format, family, identity}`; algorithm and digest metadata are stored separately. The decisions document also lists `identity_format`, `canonicalization`, `digest_algorithm`, and lowercase hex digest as stored fields.

**Risk**
It is unclear whether these fields are part of a single serialized evidence envelope, external manifest metadata, or the hash input. If included inconsistently, two implementations could hash different payloads while appearing to use the same identity format.

**Proposed resolution for review**
Keep the logical identity tuple as the sole digest input. Define a separate evidence record containing the tuple, canonicalization identifier, digest algorithm, and computed digest. Explicitly state that the evidence-record wrapper is not included in the identity digest unless a future format version says otherwise.

**Required evidence**
- One complete example showing identity tuple, exact canonical bytes, digest, and outer evidence record.
- Tests proving that changing wrapper-only metadata does not silently change the logical identity digest, while changing the tuple does.
- Version migration and unknown-algorithm rejection rules.

**State:** Open — proposal only.

## 3. Ordering recommendation

Resolve these in order before parser implementation:
1. CONS-05 — determine the exact hash-input boundary.
2. CONS-01 — settle parameter-name comparison.
3. CONS-02 and CONS-03 — settle source pairing and capture lifecycle.
4. CONS-04 — settle the distinction between identity inventory and privilege coverage.

Each accepted decision must be reflected consistently in the design, decision record, test vectors, traceability matrix, and open-decisions register. Do not mark a finding accepted without evidence and rationale.

## 4. Safety and authorization boundary

This review is documentation only. It does not authorize:
- parser or executable test implementation;
- dependency installation;
- CI/workflow changes;
- SQL, database, catalog, or Supabase access;
- schema, role, ACL, policy, or production changes;
- merge, deployment, release, or publication.

The exact three-file parser approval boundary remains separate and unchanged. CI/workflow changes require separate approval.

## 5. Current conclusion

The v2.3 identity design is progressing, but these cross-document ambiguities should be resolved before implementation. All findings in this review remain **Open** and all proposed resolutions remain **Proposed**.
