# Tenant Isolation Audit

Status: initial review only — not a security certification.

## Confirmed initial finding

- [ ] Replace the hard-coded Supabase project URL in `index.html` with customer-specific public configuration.
- [ ] Remove the hard-coded business ID in `index.html`. The current value points to the original Mini-Mart business and must never ship in a customer kit.
- [ ] Replace fixed-business assumptions with server-validated membership discovery and an explicit selected-business context.

## Database objects to inspect

For every object below, record its tenant key, RLS status/policies, grants, and any privileged access path.

- [ ] `businesses`
- [ ] `business_members`
- [ ] `business_settings`
- [ ] `products`
- [ ] `sales`
- [ ] `sale_items`
- [ ] `expenses`
- [ ] `stock_movements`
- [ ] `audit_logs`
- [ ] `profiles`

## Server-side functions and other access paths

- [ ] `checkout_sale`
- [ ] `void_sale`
- [ ] `save_product`
- [ ] `restore_business_backup`
- [ ] `private.has_business_role(...)`
- [ ] All triggers, views, scheduled jobs and any other SECURITY DEFINER functions.
- [ ] Storage buckets and policies, including backup upload/download paths.
- [ ] Edge Functions and scheduled backup workflows.

## Required negative tests

Use two test businesses and separate users in an isolated test environment.

- [ ] User A cannot select Business B's products, sales, expenses, stock movements or audit records.
- [ ] User A cannot insert, update or delete records under Business B.
- [ ] User A cannot invoke an RPC against Business B by changing a submitted business ID.
- [ ] A staff user cannot perform owner-only actions.
- [ ] A user removed from a business immediately loses access.
- [ ] Backup and restore for Business A cannot read, overwrite or restore Business B data.
- [ ] Unauthenticated requests cannot access private business records.

## Release gate

Do not advertise or launch multi-business cloud hosting until every relevant check is completed and negative tests pass. Frontend filters and hidden buttons are not security boundaries.
