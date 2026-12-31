# Permission Catalog v2.3 — RFC 8785 Python Implementation Review

**Status: implementation recommendation for review; no executable dependency or test change.**

## 1. Recommendation

Use the PyPI distribution `rfc8785==0.1.4` as the first candidate for the offline Python conformance harness, subject to the acceptance gates below. The package is a pure-Python, dependency-free implementation, exposes `rfc8785.dumps(value)` returning canonical UTF-8 `bytes`, and raises `CanonicalizationError` (or a subclass) for unsupported values. Its declared minimum Python version is 3.8, compatible with the repository's current Python 3.12 GitHub Actions job.

Proposed exact dependency line, **not yet added**:

```text
rfc8785==0.1.4
```

The PyPI wheel SHA-256 published for version 0.1.4 is:

`520d690b448ecf0703691c76e1a34a24ddcd4fc5bc41d589cb7c58ec651bcd48`

The source distribution SHA-256 is:

`e545841329fe0eee4f6a3b44e7034343100c12b4ec566dc06ca9735681deb4da`

PyPI currently lists 0.1.4 as the latest release, uploaded 2024-09-27. PyPI reports no provenance attestation for either release artifact. The package is Apache-2.0 licensed and identifies Trail of Bits as maintainer/author. These facts support candidate selection, not a security certification.

## 2. Why this candidate

- The project explicitly identifies itself as an RFC 8785/JCS implementation.
- It returns UTF-8 bytes directly, matching the identity digest contract without a second text encoding step.
- It has no runtime dependencies, limiting dependency-supply-chain surface.
- Python >=3.8 supports the repository's Python 3.12 CI runtime.
- Its published API is small enough to isolate behind a project-owned wrapper.

Do not treat the package name, README statement or successful ordinary vectors as proof of conformance. The implementation must pass the RFC's published examples and the project's rejection, metamorphic and byte-for-byte fixtures before adoption.

## 3. Required parsing and validation boundary

The canonicalizer accepts Python values; duplicate JSON object names can already have been lost if input JSON was parsed into a normal dictionary. Therefore:

1. For raw JSON input, parse with an `object_pairs_hook` that rejects duplicate keys at every nesting level before creating dictionaries.
2. Reject invalid UTF-8 at the byte-decoding boundary.
3. Reject lone UTF-16 surrogate code points in all string values and property names before canonicalization.
4. Reject non-JSON constants such as NaN and Infinity in the parser's `parse_constant` callback.
5. Validate the strict typed identity schema before canonicalization; reject unknown properties.
6. Enforce the v2.3 identity rule that logical identity payloads contain no numeric values. Keep OIDs and catalog counters in source-evidence fields, not in the portable logical identity tuple.
7. Pass only validated JSON-compatible dict/list/string/boolean/null values to `rfc8785.dumps`.
8. Assert the result is `bytes`, hash those exact bytes with SHA-256, and store lowercase hexadecimal output.

A canonicalizer cannot recover duplicate-key evidence after a permissive parser has discarded it. Duplicate-key rejection is therefore a parser responsibility and a required separate test.

## 4. Required conformance gates

### RFC 8785 library conformance

- Run every published RFC 8785 Appendix B sample where applicable.
- Run the RFC's non-ASCII property-name sorting example. Verify UTF-16 code-unit order, including the supplementary-plane character/surrogate-pair case.
- Verify canonical output bytes exactly, not just parsed-object equality.
- Verify invalid Unicode and unsupported values raise the expected canonicalization exception.
- Verify no Unicode normalization is applied: NFC and NFD strings remain distinct.
- Verify arrays preserve order.

### Project fixtures

- Initial vectors A, B and C.
- Expanded positive vectors V4–V10.
- Rejection vectors R1–R15, with R1 and R2 tested at the raw parser boundary.
- All metamorphic assertions, including key-order/whitespace invariance and routine input argument order sensitivity.
- Independently recompute SHA-256 over returned canonical bytes using Python's standard `hashlib`.

### Build reproducibility

- Pin exact package version in `requirements-dev.txt` only after review approval.
- Pin or constrain the Python runtime consistently with CI (currently 3.12).
- Consider a hash-locked requirements file or pip hash-checking mode for the selected wheel; if adopted, include both platform-independent wheel hash and source distribution policy explicitly.
- Record the resolved package artifact, SHA-256, Python version, test command and test result in the implementation review.
- Keep CI offline with respect to database and Supabase services; installing the test dependency from the package index is the only network-dependent build step.

## 5. Security and maintenance caveats

- PyPI's 0.1.4 release metadata shows no provenance attestation. Verify the wheel hash against PyPI metadata and consider independently reviewing the exact source archive before introducing the dependency.
- The package is small and dependency-free, but its published metadata classifies development status as Beta. Treat it as a candidate that must be tested, not as an automatically trusted primitive.
- The package's API does not replace strict JSON parsing, duplicate-key detection, schema validation, Unicode scalar validation, or project-specific type restrictions.
- No implementation has yet been executed against this repository's fixture set. This review does not claim a passing conformance result.
- The alternative `jcs` PyPI package is also described as an RFC 8785 implementation, but this project should not add both libraries. Keep one canonical implementation and use independent digest recomputation plus RFC fixtures as verification.

## 6. Existing repository integration points

The repository currently has:
- `requirements-dev.txt` with `jsonschema>=4.20,<5`;
- GitHub Actions running Python 3.12;
- offline `unittest` discovery across `tests/test_*.py`;
- no v2.3 executable identity implementation or v2.3 test module.

When separately approved, the smallest integration should add the exact pinned dependency, a dedicated v2.3 test module, strict duplicate-key/Unicode parser helpers, fixture-driven canonical-byte and digest tests, and the RFC Appendix B property-ordering test. Do not alter the v2.2 comparator or production application code as part of that isolated work.

## 7. Decision and safety boundary

**Recommended candidate:** `rfc8785==0.1.4`, pending approval and fixture execution.

**Not done:** no dependency file changed; no Python module or test added; no CI workflow changed; no package installed; no application code changed; no SQL, database, Supabase, production, merge, deployment or release action occurred.

This is a review record only.