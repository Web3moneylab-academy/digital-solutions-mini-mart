# v2.3 CONS-01 — Configuration Parameter Identity Rule Reconciliation

**Status:** Proposed resolution; not accepted.
**Target branch:** `product-kit-foundation`
**Scope:** Documentation only. No parser, tests, dependency, CI, SQL, database, Supabase, production, merge, or deployment changes.

## 1. Conflict identified

The canonical identity decision record currently contains two incompatible rules:

- Section 7 says to preserve source spelling and use the server-reported canonical parameter name as the comparison key; if that canonical name is unavailable, logical identity remains unresolved.
- Section 10, required offline test 12, says parameter comparison keys fold ASCII case only and preserve original spelling.

These rules are not equivalent. ASCII folding is a client-side transformation. A server-reported canonical name is authoritative source metadata and may have behavior not captured by an ASCII-only transform. Implementing both would create ambiguous behavior; choosing one silently would weaken the contract.

## 2. Proposed resolution

Adopt the server-canonical-name rule as the sole source of the comparison key:

1. Preserve the exact parameter spelling returned by the source as descriptive/source evidence, if the source actually exposes it.
2. Use a server-reported canonical parameter name only when the capture contract can identify it as authoritative and stable for the supported PostgreSQL version.
3. Do not apply client-side ASCII lowercasing, Unicode case folding, locale-aware transforms, trimming, or Unicode normalization.
4. If authoritative canonical-name evidence is unavailable, mark the parameter's portable logical identity unresolved. Do not guess a comparison key.
5. Record server version and provenance of the canonical-name field as source evidence, outside portable logical identity unless a later versioned identity contract explicitly requires otherwise.

This is deliberately conservative: it avoids inventing a normalization rule from the general statement that parameter names are case-insensitive.

## 3. Required corrections if accepted

- Replace required test 12 in the canonical identity decisions document. The test must assert that an authoritative canonical name is used unchanged, original source spelling is retained where available, and missing canonical-name evidence yields unresolved identity.
- Add negative tests proving that ASCII lowercasing and Unicode case folding are not fallback behaviors.
- Update the cross-document consistency review and open-decision register to show CONS-01 as proposed, not accepted.
- Ensure fixtures clearly distinguish original source spelling from the canonical comparison key.
- Review whether PostgreSQL exposes the claimed canonical name in the intended capture interface; do not assume a catalog column exists.

## 4. Evidence still required

Before acceptance, reviewers must establish:
- the exact source field/API from which canonical parameter names are obtained;
- availability and stability across PostgreSQL 16, 17, and 18 and the intended hosted environment;
- behavior for mixed-case and non-ASCII input spellings;
- how unavailable or ambiguous canonical-name evidence is represented;
- consistency with the identity schema and every published vector.

If no authoritative canonical-name field exists, this proposal is not implementable as written and must return to the decision stage. No client-side fold is authorized as an automatic substitute.

## 5. Acceptance record

No reviewer approval or decision date is asserted in this document. The proposal remains open until the evidence above is documented and an authorized reviewer accepts the exact rule.

## 6. Authorization boundary

This proposal does not authorize executable implementation or dependency installation. The parser approval gate remains blocked. CI/workflow edits require separate approval. SQL, database, Supabase, production, merge, and deployment remain unauthorized.

## 7. Superseded and out-of-scope evidence

The separately linked routine-argument evidence addendum concerning `pg_proc.proargnames` was an incorrect investigation for CONS-01. CONS-01 concerns PostgreSQL configuration-parameter ACL identity; the routine-argument addendum must not be cited as evidence for this decision. Its existence is retained for audit history only.

## 8. Correct configuration-parameter evidence

The correct catalog is `pg_parameter_acl`. Its `parname` field stores the server-normalized parameter name for explicit parameter ACL records. PostgreSQL 16, 17 and 18 source code routes parameter ACL creation and lookup through `convert_GUC_name_for_parameter_acl()`, which applies obsolete-name mapping followed by ASCII-only lowercase conversion. See [CONS-01 Configuration-Parameter Catalog Evidence](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-CONFIGURATION-PARAMETER-CATALOG-EVIDENCE.md).

The proposed comparison key is the exact captured `pg_parameter_acl.parname` value, with no client-side normalization. The catalog does not preserve the original spelling supplied to the GRANT operation. It is cluster-shared and does not enumerate every runtime parameter; absence of an ACL row is not proof that the parameter is absent. The actual Mini-Mart capture query, catalog visibility, cluster identity, and cross-version alias policy remain open.

See [CONS-01 Parameter ACL Capture Requirements](REUSABLE-KIT-PERMISSION-CATALOG-V2.3-CONS-01-PARAMETER-ACL-CAPTURE-REQUIREMENTS.md) for required cluster-scope, missing-row, ACL-expansion, PUBLIC, and effective-privilege evidence. CONS-01 remains proposed and unaccepted.
