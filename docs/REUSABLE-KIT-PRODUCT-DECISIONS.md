# Reusable Kit Product Decisions

**Status:** Approved by product owner in ChatGPT on 2026-12-30  
**Scope:** First customer-hosted DIGITAL SOLUTIONS Mini-Mart Kit release  
**Branch:** `product-kit-foundation`  
**Safety:** This document records product decisions only. It does not authorize or perform production database, application, payment, backup, or deployment changes.

## Recommended decisions

| # | Area | Recommended first-release decision | Reason |
|---|---|---|---|
| 1 | Product archiving | Replace direct browser UPDATE with an owner/manager-authorized `archive_product` RPC. | Centralizes authorization, validation, and audit logging; avoids broad column-level UPDATE grants. |
| 2 | Zero selling price | Require `selling_price > 0` in both the database constraint and product-save RPC. | Aligns the first release with the current save logic and avoids ambiguous free-sale/profit behavior. Revisit if free samples or giveaways become a supported workflow. |
| 3 | Payment methods | Support `cash`, `pos`, `transfer`, and `other` consistently in the UI, RPC, and database. | Preserves the existing schema's supported payment choices and avoids rejecting legitimate checkout records. |
| 4 | Multiple shops | Allow an authenticated user to create multiple shops, each with a distinct onboarding request key. | Matches the multi-shop frontend context and supports owners operating more than one outlet. Replays of the same key and same payload must remain idempotent. |
| 5 | Backup and restore | Exclude backup/restore from the initial customer-hosted Kit release. | Restore needs dedicated tenant-integrity, authorization, idempotency, and recovery testing before it is safe to expose. |
| 6 | Settings and stock operations | Keep permissions and write paths dormant until the corresponding UI workflows and RPCs are implemented and tested. | Prevents unused database capabilities from becoming an unnecessary attack surface or inconsistent user experience. |
| 7 | Business deletion and offboarding | Do not expose self-service business deletion in the first release. Use a controlled support process after an approved export/retention review. | Business deletion cascades across operational data, while Auth-user references and retention obligations need a defined offboarding policy. |

## Implementation consequences

1. The final schema and RPC migrations must enforce the approved decisions server-side; frontend checks alone are insufficient.
2. The archive RPC must verify the caller's current business membership and permitted role, scope the target product to the active business, and write an audit event.
3. The payment-method enum/check constraint, checkout RPC validation, and checkout UI options must agree.
4. The onboarding RPC must derive the user from `auth.uid()`, bind the request key to a normalized payload, and safely replay only matching requests.
5. The initial Kit must not expose the existing restore UI or restore RPC. Backup/restore can be designed as a separately gated later release.
6. No browser grant should be added for dormant settings/stock writes merely because the underlying tables exist.
7. Business deletion must remain unavailable to browser roles until export, retention, legal deletion, Auth-user dependency, and recovery procedures are documented and tested.

## Approval gate

The product owner approved all seven recommended decisions in ChatGPT on 2026-12-30. These decisions are now the baseline for clean-install migration preparation. Approval is limited to the product decisions below; it does not authorize production changes, deployment, merge, or execution of draft SQL. The following controls remain in force:

- No SQL in this proposal is executable.
- No production resources are to be changed.
- No merge to `main` or deployment is authorized.
- Disposable-environment tests remain mandatory before release.
