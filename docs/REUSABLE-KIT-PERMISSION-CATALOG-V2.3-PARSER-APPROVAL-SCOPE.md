# v2.3 Parser Approval Scope — Exact File and Action Boundary

**Status:** Documentation-only clarification. No implementation is authorized by this document.
**Target branch:** `product-kit-foundation`
**Applies to:** Mini-Mart Permission Catalog v2.3 canonical identity parser proposal.

## 1. Purpose

This document removes ambiguity between the proposed parser implementation and the separate CI/workflow work mentioned in the implementation proposal. It records the narrow scope that may be considered for a future explicit approval.

## 2. Exact proposed implementation scope

If, and only if, the user explicitly approves the exact scope, the implementation is limited to these three paths:

1. `scripts/permission_catalog_v2_3_identity.py` — isolated strict JSON parsing, identity validation, RFC 8785 canonical UTF-8 serialization, and SHA-256 digest calculation.
2. `tests/test_permission_catalog_v2_3_identity.py` — offline synthetic tests for parser rejection, RFC 8785 conformance, project vectors, deterministic output, and isolation.
3. `requirements-dev.txt` — add the exact reviewed development dependency `rfc8785==0.1.4`, only after package provenance, license, supported Python versions, and artifact checksum have been verified.

No other path is included in this proposed approval.

## 3. Explicit exclusions

The following remain outside this approval, even if they appear useful for verification:

- Any GitHub Actions workflow, CI configuration, or test-matrix change.
- Any change to v2.2 comparator code, schemas, fixtures, or tests.
- Any database collector, SQL, migration, schema, role, ACL, policy, or permission change.
- Any Supabase project, credential, configuration, or data access/change.
- Any production application code or data change.
- Any merge, deployment, release, publication, or paid infrastructure action.
- Any network-dependent test or runtime behavior.

A workflow/CI change requires its own review and separate explicit approval.

## 4. Preconditions before implementation

Even after approval of the three-path scope:

1. Verify the dependency's exact source, release artifact, license, supported Python versions, and checksum before installation.
2. Inspect the repository's current test layout and Python version without modifying workflow files.
3. Confirm the current branch head and clean working tree/diff boundary.
4. Keep all tests offline and use synthetic fixtures only.
5. Record exact commands and observed results; do not claim tests or CI passed unless actually run.
6. Stop if the required changes cannot be kept within the three-path allowlist.

## 5. Required verification

The isolated test suite must cover:

- Strict UTF-8 decoding and duplicate-key rejection.
- Malformed JSON, trailing content, and non-standard constants.
- Exact identity schema validation, including missing, extra, empty, and unsupported fields.
- RFC 8785 upstream vectors, including UTF-16 property-name ordering.
- All documented project positive vectors and negative cases.
- Exact canonical UTF-8 bytes and SHA-256 digest inputs.
- Determinism, Unicode preservation, and source-local OID separation.
- No network, database, Supabase, secrets, or production dependency.
- Existing v2.2 suite remains untouched and passes.

No CI/workflow pass is required or claimed by this scope because workflow changes are excluded.

## 6. Approval wording

The exact approval request for this narrow implementation is:

> I approve implementing the isolated v2.3 RFC 8785 parser, offline conformance and project-vector tests, and pinned development dependency on `product-kit-foundation` only, limited to the three paths listed in this document. I do not approve CI/workflow changes, SQL, database or Supabase access/changes, production changes, merges, or deployments.

A response such as “Continue” does not satisfy this exact approval gate.

## 7. Current status

- Documentation clarification only.
- Parser implementation: **Blocked pending exact approval**.
- Executable tests: **Blocked pending exact approval**.
- Dependency installation: **Blocked pending exact approval and provenance verification**.
- CI/workflow changes: **Not included; separate approval required**.
- SQL, database, Supabase, production, merge, and deployment: **Not authorized**.
