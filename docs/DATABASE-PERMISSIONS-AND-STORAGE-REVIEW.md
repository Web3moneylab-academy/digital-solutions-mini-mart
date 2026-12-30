# Database Permissions and Storage Security Review

Status: read-only production review completed 2026-12-30. No production changes made.
Branch for product work: `product-kit-foundation`.

## Scope reviewed

- Effective schema privileges for `public`, `private` and `storage`.
- Public-schema sequences.
- Function EXECUTE privileges, ownership, SECURITY DEFINER flags and search_path.
- Trigger functions and their attached triggers.
- Private backup bucket configuration and Storage object policies.
- Supabase security advisor findings.

## Findings

### 1. Schema privileges

- `public`: anon and authenticated have USAGE, neither has CREATE.
- `private`: anon and authenticated have neither USAGE nor CREATE.
- `storage`: anon and authenticated have USAGE, neither has CREATE.

The private schema is not exposed to browser roles through schema USAGE.

### 2. Sequences

No sequences were found in the public schema at the time of inspection. No sequence grants were therefore identified for this application schema.

### 3. Function EXECUTE grants

- Application RPC wrappers `checkout_sale`, `save_product`, `void_sale` are SECURITY INVOKER, use an empty search_path, and are executable by authenticated users only.
- Internal `private.checkout_sale`, `private.save_product`, `private.void_sale`, and `private.has_business_role` are SECURITY DEFINER with an empty search_path. They are executable by authenticated users only and are hidden from anon/PUBLIC.
- `public.restore_business_backup` is SECURITY DEFINER, has an empty search_path, and is executable by authenticated users only. It checks for an owner membership inside the function, but Supabase's security advisor flags it because authenticated users can invoke a SECURITY DEFINER routine in the exposed public schema.
- `public.handle_new_user` and `public.rls_auto_enable` are not executable by anon/authenticated/PUBLIC in the effective privilege check.
- `public.set_updated_at` is a SECURITY INVOKER trigger function with an empty search_path. Its effective EXECUTE privilege is available to anon, authenticated and PUBLIC. It is attached only as a BEFORE UPDATE trigger to `business_settings`, `businesses`, `products` and `profiles`. PostgreSQL trigger-returning functions cannot be invoked as ordinary RPC functions; nevertheless, consider tightening its EXECUTE ACL to the minimum required by trigger execution after confirming the behavior in a disposable environment.

### 4. Storage backup bucket

- Bucket `mini-mart-backups` exists and is configured private (`public=false`).
- Maximum file size is 50 MiB.
- Allowed MIME type is `application/json`.
- No policies were found on `storage.objects` in the current project query. This means browser-role access through Storage policies is not currently granted by application-specific policies. The backup Edge Function uses its server-side execution context; verify that its service-role credential is never exposed to the browser and that object paths are tenant-scoped before product release.

### 5. Supabase security advisor

Current advisor findings:
- Warning: authenticated users can execute `public.restore_business_backup(p_business_id uuid, p_backup jsonb)` as SECURITY DEFINER. Remediation guidance: https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable
- Warning: leaked-password protection is disabled. Guidance: https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection

The advisor did not report an anonymous-executable application SECURITY DEFINER RPC in this scan.

## Recommendations — proposal only

1. Move privileged restore implementation into the unexposed `private` schema and expose only a carefully reviewed SECURITY INVOKER wrapper if the Data API must call it. Verify whether the wrapper can call the private function under the intended ownership/grants without accidentally granting browser roles direct access to private internals. Another option is a narrowly scoped server-side Edge Function, but it must authenticate the caller and independently verify owner membership.
2. Re-check function ACLs after the chosen design. Keep anon/PUBLIC EXECUTE revoked for all privileged routines.
3. Evaluate tightening `set_updated_at` EXECUTE grants to remove anon/PUBLIC while preserving trigger operation. Test before applying.
4. Enable leaked-password protection in Auth after reviewing its user impact and availability on the project's plan.
5. Review the deployed backup Edge Function source and logs to confirm service-role handling, object path construction, tenant boundaries, retention and error handling.
6. Preserve the private bucket. If user-facing restore/download is later required, use a server-verified owner check and short-lived signed URLs rather than making the bucket public or adding broad Storage policies.

## Release boundary

- This review used read-only SQL and the Supabase security advisor.
- No grants, schema privileges, functions, Storage policies, bucket settings or Auth settings were changed.
- Findings are based on the current production state and must be rechecked in the disposable customer-like environment before release.
