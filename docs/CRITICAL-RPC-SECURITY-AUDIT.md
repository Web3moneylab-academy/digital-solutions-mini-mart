# Critical RPC Security Audit

Status: read-only audit completed; no database changes made.
Target: current Mini-Mart production project, inspected read-only on 2026-12-30.
Product work branch: `product-kit-foundation`.

## Scope

Inspected the public RPC wrappers and their internal implementations:
- `checkout_sale`
- `save_product`
- `void_sale`
- `restore_business_backup`
- Shared authorization helper `private.has_business_role`

Also inspected function owners, SECURITY DEFINER flags, fixed search_path settings, EXECUTE ACLs, and relevant foreign-key constraints.

## Positive findings

- Public wrappers for checkout, product saving, sale voiding and restore are owned by `postgres`, use an empty `search_path`, and are SECURITY INVOKER wrappers.
- Internal checkout, product-save and sale-void implementations are SECURITY DEFINER functions with an empty `search_path`.
- All three internal functions require `auth.uid()` and call `private.has_business_role` with the appropriate roles:
  - Checkout: owner, manager, cashier.
  - Product save: owner, manager.
  - Sale void: owner, manager.
- The helper is SECURITY DEFINER with an empty `search_path`, and checks membership using both the requested business ID and `auth.uid()`.
- The public wrappers and inspected private helpers have EXECUTE granted to `authenticated`, with no PUBLIC or anon grant shown in their ACLs.
- Checkout constrains product reads, sale rows, sale items, stock updates, stock movements and audit entries to the supplied business ID.
- Product save constrains product reads/updates and all associated stock/audit writes to the supplied business ID.
- Sale void constrains the sale, sale items, product stock restoration, stock movements and audit entry to the supplied business ID.
- Restore requires an authenticated owner membership, checks that the backup's top-level business ID exactly matches the requested business ID, validates required arrays, and applies row-count limits.

## Restore-specific hardening opportunity

The restore function is SECURITY DEFINER, so its inserts bypass ordinary caller RLS checks. It correctly overwrites each restored row's `business_id` with the authorized target business ID. However, the read-only source review found relationship checks that should be strengthened before this becomes a reusable customer kit:

1. For restored `sale_items`, the function checks that the parent sale exists in the target business, but it does not explicitly verify that a non-null `product_id` belongs to that same business before inserting the reference. The current product foreign key checks product identity, not the composite (business_id, product_id) relationship.
2. Restored historical `cashier_id`, `voided_by`, and expense `recorded_by` values are accepted from the backup. Their foreign keys verify user identity, not that those users were members of the target business. Historical staff may have been removed, so the correct rule needs a product decision: preserve historical user references while validating the backup's origin/tenant, or require active membership and accept that older records may not restore.
3. The restore loop currently attempts sale-item insertion whenever a sale_items array is present, including when the corresponding sale insert was skipped due to conflict. The existing existence check allows an item to attach to an already-present sale with the same ID in the target business. This may be intentional idempotent behavior, but it should be tested and explicitly documented.

These are data-integrity and tenant-reference hardening items; the audit did not demonstrate a cross-tenant read or write exploit. Do not label them as a confirmed tenant data breach.

## Recommended next work (proposal only)

- Add a preflight validation phase to restore before any writes.
- Reject every non-null restored sale-item product reference unless the product ID exists in the target business; alternatively, deliberately null references only if the product is optional and that behavior is approved.
- Decide and document the historical staff identity policy for cashier, voided_by and recorded_by fields. Preserve valid historical identities without allowing arbitrary malformed or nonexistent user IDs.
- Decide whether restore should be strictly idempotent and whether child rows may be inserted for a sale that already existed.
- Add disposable two-business tests for:
  - A user with no membership invoking each RPC.
  - A cashier attempting product save, sale void and backup restore.
  - A manager attempting backup restore.
  - An owner restoring a backup for another business.
  - A target-business backup containing a product ID from another business.
  - Duplicate restore, malformed IDs, oversized arrays and invalid foreign references.
- Keep production unchanged until the proposed SQL is reviewed and tested in a disposable project.

## Change boundary

This document records observations and recommendations only. No SQL writes, migrations, production data changes, ACL changes or live deployment changes were made.
