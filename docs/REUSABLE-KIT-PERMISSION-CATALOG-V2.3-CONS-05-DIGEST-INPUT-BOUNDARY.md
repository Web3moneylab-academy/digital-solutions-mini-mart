# v2.3 CONS-05 — Digest Input Boundary and Evidence Envelope

**Status:** Proposed technical resolution; not an accepted contract decision.
**Target branch:** `product-kit-foundation`
**Scope:** Documentation only. No parser, tests, dependency, CI, SQL, database, Supabase, production, merge, or deployment changes.

## 1. Decision question

Which exact JSON value is canonicalized and hashed to produce a portable logical-object identity digest?

The existing design describes the logical tuple as `{format, family, identity}`, while companion documents list canonicalization and digest metadata as stored fields. Without a strict boundary, implementations could accidentally hash different envelopes.

## 2. Proposed boundary

The sole digest input is the complete logical identity tuple:

```json
{
  "format": "pg-object-identity-v1",
  "family": "schema",
  "identity": {
    "schema_name": "app"
  }
}
```

The example above is illustrative. Its exact canonical UTF-8 representation is:

```
{"family":"schema","format":"pg-object-identity-v1","identity":{"schema_name":"app"}}
```

The SHA-256 input is exactly those UTF-8 bytes. No byte-order mark, prefix, suffix, line ending, Markdown fence, or trailing newline is included.

## 3. Evidence envelope is not hashed

Store verification metadata in a separate evidence record, conceptually:

```json
{
  "identity": {
    "format": "pg-object-identity-v1",
    "family": "schema",
    "identity": {
      "schema_name": "app"
    }
  },
  "canonicalization": "RFC8785",
  "digest_algorithm": "SHA-256",
  "digest_hex": "<lowercase 64-character hexadecimal digest>"
}
```

The envelope is a transport/storage structure, not the identity tuple and not the digest input. Changing envelope-only metadata (for example, a future evidence timestamp or collector version) must not change the logical identity digest. A future change to the identity tuple format or digest-input boundary requires a new explicitly versioned contract; it must not silently reuse `pg-object-identity-v1`.

## 4. Normative processing order proposed

1. Decode input bytes as strict UTF-8; reject invalid sequences.
2. Parse JSON while detecting and rejecting duplicate object property names.
3. Validate the exact family-specific identity schema, including rejection of unknown properties and unsupported values.
4. Construct the logical tuple with exactly `format`, `family`, and `identity`.
5. Canonicalize that tuple using RFC 8785 JCS.
6. Encode the canonical JSON text as UTF-8.
7. Compute SHA-256 over those exact bytes.
8. Store the tuple, canonicalization identifier, digest algorithm identifier, and lowercase hexadecimal digest as separate evidence fields.
9. During verification, recompute from the tuple; do not trust the stored digest.

No source-local OID, capture ID, source database ID, comparison-scope label, timestamp, host, connection string, credential, collector version, or diagnostic field may enter the logical identity tuple unless a future family-specific identity contract explicitly includes it.

## 5. Required tests if this proposal is accepted

- Exact canonical byte test for the illustrative schema tuple above.
- Digest test that hashes the exact canonical bytes, excluding a final newline.
- Envelope mutation test: changing only `canonicalization` metadata, collector metadata, or a non-identity evidence field does not change the logical digest.
- Identity mutation test: changing `schema_name` changes the canonical bytes and digest.
- Source-provenance mutation test: changing source-local OID/capture metadata outside the tuple does not change the logical digest.
- Tamper test: a stored digest that does not equal recomputation is rejected.
- Format test: unknown identity format versions and unsupported digest/canonicalization identifiers fail closed.
- JCS conformance tests, including UTF-16 property-name ordering, remain mandatory; this document does not replace upstream RFC 8785 vectors.

## 6. Compatibility and migration implications

This proposal clarifies the already described tuple boundary; it does not authorize changing any existing v2.2 or production format. If a previously published v2.3 vector hashes an envelope rather than the tuple, the vector must be identified and reconciled before acceptance. Do not silently recalculate or overwrite published expected digests.

## 7. Acceptance evidence still required

Before marking CONS-05 accepted, reviewers must:
- compare this boundary against the identity design, decisions/vector document, expanded vectors, traceability matrix, and implementation proposal;
- confirm every published vector identifies the exact hashed JSON value and byte range;
- independently verify each published canonical byte string and digest;
- record reviewer, date, alternatives, rationale, and any compatibility constraints in the decision register.

No acceptance is implied by committing this proposal.

## 8. Authorization boundary

This is a documentation-only proposal. The exact three-file parser approval remains a separate gate. CI/workflow edits require separate approval. SQL, database, Supabase, production, merge, and deployment remain unauthorized.
