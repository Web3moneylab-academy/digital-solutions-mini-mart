-- Mini-Mart Cloud: revised backup job ledger
-- DESIGN PROPOSAL ONLY. Do not run against production.
-- Validate in a disposable Supabase project first.
--
-- This replaces docs/sql/BACKUP-JOB-LEDGER-PROPOSAL.sql.
-- It is designed to work with BACKUP-WORKER-PROTOCOL-REVISED-PROPOSAL.sql.
-- Do not apply the worker protocol until this schema and all constraints are tested.

begin;

create table public.business_backup_jobs (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null
    references public.businesses(id) on delete restrict,
  requested_by uuid null
    references auth.users(id) on delete set null,

  trigger_type text not null
    check (trigger_type in ('scheduled', 'owner_manual', 'admin_recovery')),
  status text not null default 'queued'
    check (status in ('queued', 'running', 'succeeded', 'failed', 'expired', 'cancelled')),

  storage_object_path text null,
  manifest jsonb null
    check (manifest is null or jsonb_typeof(manifest) = 'object'),
  checksum_sha256 text null
    check (checksum_sha256 is null or checksum_sha256 ~ '^[0-9a-fA-F]{64}$'),
  error_code text null
    check (error_code is null or error_code ~ '^[a-z0-9_]{1,64}$'),

  idempotency_key text not null
    check (length(idempotency_key) between 1 and 160),

  attempt_count integer not null default 0
    check (attempt_count >= 0),
  max_attempts integer not null default 4
    check (max_attempts between 1 and 10),
  lease_generation bigint not null default 0
    check (lease_generation >= 0),
  claim_token uuid null,

  next_attempt_at timestamptz not null default now(),
  lease_expires_at timestamptz null,
  max_runtime_at timestamptz null,

  requested_at timestamptz not null default now(),
  started_at timestamptz null,
  completed_at timestamptz null,
  retention_until timestamptz null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),

  constraint business_backup_jobs_attempts_bounded
    check (attempt_count <= max_attempts),

  constraint business_backup_jobs_requester_matches_trigger
    check (trigger_type <> 'owner_manual' or requested_by is not null),

  constraint business_backup_jobs_running_claim_complete
    check (
      status <> 'running'
      or (
        started_at is not null
        and claim_token is not null
        and lease_expires_at is not null
        and max_runtime_at is not null
        and lease_expires_at <= max_runtime_at
      )
    ),

  constraint business_backup_jobs_nonrunning_has_no_live_claim
    check (
      status = 'running'
      or (
        claim_token is null
        and lease_expires_at is null
        and max_runtime_at is null
      )
    ),

  constraint business_backup_jobs_success_has_artifact
    check (
      status <> 'succeeded'
      or (
        storage_object_path is not null
        and manifest is not null
        and checksum_sha256 is not null
        and retention_until is not null
        and completed_at is not null
      )
    ),

  constraint business_backup_jobs_terminal_has_completion
    check (
      status not in ('failed', 'expired', 'cancelled')
      or completed_at is not null
    ),

  constraint business_backup_jobs_non_success_has_no_retention
    check (
      status = 'succeeded'
      or retention_until is null
    ),

  constraint business_backup_jobs_path_is_tenant_scoped
    check (
      storage_object_path is null
      or (
        storage_object_path like business_id::text || '/%'
        and position('..' in storage_object_path) = 0
      )
    )
);

comment on table public.business_backup_jobs is
  'Server-managed backup job ledger. Browser users may read authorized tenant history only.';
comment on column public.business_backup_jobs.manifest is
  'Non-secret export metadata only: format/schema version, timestamps, table counts and app version. Never store credentials or row payloads.';
comment on column public.business_backup_jobs.error_code is
  'Safe machine-readable failure code only. Never store raw exceptions, SQL, secrets or personal data.';
comment on column public.business_backup_jobs.idempotency_key is
  'Server-generated stable key. Scheduled jobs must use a unique schedule-window key; owner requests use a unique request key.';
comment on column public.business_backup_jobs.claim_token is
  'Server-only unpredictable fencing token. Never expose in browser responses or logs.';
comment on column public.business_backup_jobs.lease_generation is
  'Monotonically increasing claim generation; each reclaim fences out previous workers.';

create unique index business_backup_jobs_tenant_idempotency_uidx
  on public.business_backup_jobs (business_id, idempotency_key);

create unique index business_backup_jobs_object_path_uidx
  on public.business_backup_jobs (storage_object_path)
  where storage_object_path is not null;

create unique index business_backup_jobs_one_active_per_tenant_uidx
  on public.business_backup_jobs (business_id)
  where status in ('queued', 'running');

create index business_backup_jobs_due_idx
  on public.business_backup_jobs (next_attempt_at, created_at)
  where status = 'queued';

create index business_backup_jobs_expired_lease_idx
  on public.business_backup_jobs (lease_expires_at, max_runtime_at, created_at)
  where status = 'running';

create index business_backup_jobs_tenant_history_idx
  on public.business_backup_jobs (business_id, requested_at desc);

alter table public.business_backup_jobs enable row level security;

create policy "backup_jobs_read_own_tenant_history"
  on public.business_backup_jobs
  for select
  to authenticated
  using (
    (select private.has_business_role(
      business_id,
      array['owner', 'manager']::text[]
    ))
  );

-- No INSERT/UPDATE/DELETE policy for browser roles is intentional.
-- The trusted worker uses service_role from server-side code only.

revoke all on table public.business_backup_jobs
  from public, anon, authenticated, service_role;

grant select on table public.business_backup_jobs to authenticated;
grant select, insert, update, delete on table public.business_backup_jobs to service_role;

revoke truncate, references, trigger on table public.business_backup_jobs
  from public, anon, authenticated, service_role;

commit;

-- Mandatory review before adoption:
-- 1. Verify the table owner and effective grants after applying in a disposable project.
-- 2. Verify authenticated SELECT is tenant-filtered by the existing helper.
-- 3. Verify anon has no access and authenticated has no write/TRUNCATE/REFERENCES/TRIGGER.
-- 4. Verify service_role can perform only the server operations required.
-- 5. Test every status transition against the constraints, including retries and expiry.
-- 6. Confirm the helper function's EXECUTE grant and private schema usage are correct.
-- 7. Review default privileges separately for every role that creates objects.
-- 8. Run database security advisors and inspect the resulting policy/index plan.
