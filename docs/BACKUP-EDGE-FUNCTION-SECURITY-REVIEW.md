# Mini-Mart Cloud Backup Edge Function Security Review

**Review date:** 2026-12-30  
**Scope:** Read-only review of the deployed production backup Edge Function, its scheduled invocation, and backup bucket metadata.  
**Production changes:** None. No secrets or key values were retrieved.

## Deployed function

- Function: `mini-mart-cloud-backup`
- Status: ACTIVE
- Version: 1
- JWT verification: disabled (`verify_jwt=false`)
- Authentication in function code: compares the `x-backup-secret` request header with server-side `BACKUP_CRON_SECRET`.
- Service-role key: read from `SUPABASE_SERVICE_ROLE_KEY` in Edge Function environment; not embedded in the source.
- Request method: POST only.
- Export scope: hard-coded business UUID `d12552c0-ac0f-40d5-825d-62f8b154d05d`.
- Tables exported: products, sales, sale_items, expenses, business_settings.
- Pagination: 1,000 rows per page.
- Destination: private `mini-mart-backups` Storage bucket, path prefixed by the business UUID.
- Upload uses `upsert: false`.

## Scheduled invocation

The active pg_cron job `mini-mart-cloud-storage-backup-3pm-wat` runs at `0 14 * * *` (14:00 UTC / 15:00 WAT). Its command calls the deployed Edge Function and reads the custom header value from Vault secret `mini_mart_backup_secret`. The secret value was not queried or exposed.

## Storage

- Bucket `mini-mart-backups` exists and is private (`public=false`).
- The read-only policy inspection did not return any object policy explicitly scoped to this bucket. Confirm actual access behavior in acceptance tests, especially authenticated users and service-role access.

## Findings and risk

1. **Single-tenant implementation:** hard-coded business ID is acceptable for the current one-shop production backup, but cannot be copied as-is into a multi-tenant subscription product. A reusable service must derive tenant scope from trusted server-side authorization, never from an untrusted request parameter.
2. **Custom-secret endpoint:** JWT verification is disabled. The secret comparison is constant-length checked but uses ordinary string equality, not a timing-safe comparison. Anyone who obtains the custom secret can invoke this privileged backup operation. Keep the secret exclusively in Vault/Edge Function secrets, rotate it through a planned procedure if exposure is suspected, and avoid logging it.
3. **Privileged service-role client:** current use is server-side only, which is correct. Do not move this key into frontend code or return it in responses.
4. **Error disclosure:** caught errors return the underlying message to the caller. Review whether database/storage error text could disclose internal schema or operational details; prefer detailed server logs plus a generic client error.
5. **Resource controls:** there is no explicit request-body size check, rate limit, or execution lock. The endpoint ignores the body today, but repeated calls with a valid secret could trigger overlapping full exports and storage costs.
6. **Data consistency:** the five tables are fetched in parallel without a shared database snapshot. A sale or stock update during export could produce a logically inconsistent backup. A future implementation should use a database-side snapshot/export routine or another documented consistency strategy.
7. **Coverage:** current backup omits profiles, business membership, audit logs, stock movements, and other operational/configuration data. This may be intentional for a narrow restore format, but must be clearly documented before selling the backup feature as a complete disaster-recovery backup.

## Required release tests

- Confirm unauthenticated requests are rejected and no response leaks secrets.
- Confirm invalid, missing, and wrong-length secrets are rejected.
- Confirm only the intended business rows are exported.
- Confirm private bucket objects cannot be read by anonymous or unrelated authenticated users.
- Confirm overlapping invocations and large datasets behave safely.
- Confirm backup consistency during concurrent sales and stock changes.
- Confirm backup restore round-trip and clearly document excluded data.
- Confirm scheduled invocation success from logs and verify a real backup object is created; schedule configuration alone does not prove a successful run.

## Recommendation

Do not change the production function yet. Keep it as the existing single-business scheduled backup until the above checks are completed. For the commercial multi-tenant edition, design a separate backup workflow with tenant authorization enforced server-side, per-tenant isolation, safe operational limits, and tested restore coverage. Test in a disposable environment before any production deployment.
