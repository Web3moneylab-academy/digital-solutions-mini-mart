-- Mini-Mart Cloud: revised backup worker protocol
-- DESIGN PROPOSAL ONLY. Do not run against production.
-- Depends on docs/sql/BACKUP-JOB-LEDGER-PROPOSAL.sql.
-- This supersedes the earlier claim/retry and lease-heartbeat SQL proposals.
--
-- Security model:
--   * Functions are SECURITY INVOKER, not SECURITY DEFINER.
--   * EXECUTE is granted only to service_role; PUBLIC/anon/authenticated are revoked.
--   * service_role must be used only by trusted server-side Edge Functions.
--   * The worker must never return claim_token to a browser or log it.
-- Validate all behavior in a disposable Supabase project before adoption.

begin;

alter table public.business_backup_jobs
  add column if not exists claim_token uuid null,
  add column if not exists lease_generation bigint not null default 0,
  add column if not exists max_runtime_at timestamptz null;

alter table public.business_backup_jobs
  drop constraint if exists business_backup_jobs_lease_generation_nonnegative;

alter table public.business_backup_jobs
  add constraint business_backup_jobs_lease_generation_nonnegative
  check (lease_generation >= 0);

comment on column public.business_backup_jobs.claim_token is
  'Unpredictable per-attempt fencing token; server-side only.';
comment on column public.business_backup_jobs.lease_generation is
  'Monotonically increasing attempt generation used to fence stale workers.';
comment on column public.business_backup_jobs.max_runtime_at is
  'Hard deadline for the current attempt; heartbeat cannot extend beyond it.';

-- Remove the earlier one-argument overload so there is one unambiguous claim API.
drop function if exists public.claim_next_backup_job(integer);

create or replace function public.claim_next_backup_job(
  p_lease_seconds integer default 300,
  p_max_runtime_seconds integer default 7200
)
returns setof public.business_backup_jobs
language plpgsql
security invoker
set search_path = ''
as $function$
begin
  if p_lease_seconds is null
     or p_lease_seconds < 30
     or p_lease_seconds > 1800
     or p_max_runtime_seconds is null
     or p_max_runtime_seconds < p_lease_seconds
     or p_max_runtime_seconds > 7200 then
    raise exception using errcode = '22023', message = 'invalid_lease_limits';
  end if;

  return query
  with candidate as (
    select j.id
    from public.business_backup_jobs as j
    where j.attempt_count < j.max_attempts
      and (
        (j.status = 'queued' and j.next_attempt_at <= pg_catalog.now())
        or
        (j.status = 'running' and j.lease_expires_at <= pg_catalog.now())
      )
    order by j.next_attempt_at asc, j.created_at asc
    limit 1
    for update of j skip locked
  )
  update public.business_backup_jobs as j
  set status = 'running',
      attempt_count = j.attempt_count + 1,
      lease_generation = j.lease_generation + 1,
      claim_token = pg_catalog.gen_random_uuid(),
      started_at = pg_catalog.now(),
      max_runtime_at = pg_catalog.now()
        + pg_catalog.make_interval(secs => p_max_runtime_seconds),
      lease_expires_at = pg_catalog.now()
        + pg_catalog.make_interval(secs => p_lease_seconds),
      storage_object_path = null,
      manifest = null,
      checksum_sha256 = null,
      retention_until = null,
      completed_at = null,
      error_code = null,
      updated_at = pg_catalog.now()
  from candidate
  where j.id = candidate.id
  returning j.*;
end;
$function$;

create or replace function public.heartbeat_backup_job(
  p_job_id uuid,
  p_claim_token uuid,
  p_lease_seconds integer default 300
)
returns timestamptz
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_new_expiry timestamptz;
begin
  if p_lease_seconds is null
     or p_lease_seconds < 30
     or p_lease_seconds > 1800 then
    raise exception using errcode = '22023', message = 'invalid_lease_duration';
  end if;

  update public.business_backup_jobs as j
  set lease_expires_at = least(
        pg_catalog.now() + pg_catalog.make_interval(secs => p_lease_seconds),
        j.max_runtime_at
      ),
      updated_at = pg_catalog.now()
  where j.id = p_job_id
    and j.status = 'running'
    and j.claim_token = p_claim_token
    and j.lease_expires_at > pg_catalog.now()
    and j.max_runtime_at > pg_catalog.now()
  returning j.lease_expires_at into v_new_expiry;

  -- NULL means the claim is stale, expired, or no longer running.
  return v_new_expiry;
end;
$function$;

create or replace function public.complete_backup_job(
  p_job_id uuid,
  p_claim_token uuid,
  p_storage_object_path text,
  p_manifest jsonb,
  p_checksum_sha256 text,
  p_retention_until timestamptz
)
returns boolean
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_updated integer;
begin
  if p_job_id is null
     or p_claim_token is null
     or p_storage_object_path is null
     or p_manifest is null
     or pg_catalog.jsonb_typeof(p_manifest) <> 'object'
     or p_checksum_sha256 is null
     or p_checksum_sha256 !~ '^[0-9a-fA-F]{64}$'
     or p_retention_until is null
     or p_retention_until <= pg_catalog.now() then
    raise exception using errcode = '22023', message = 'invalid_completion_metadata';
  end if;

  update public.business_backup_jobs as j
  set status = 'succeeded',
      storage_object_path = p_storage_object_path,
      manifest = p_manifest,
      checksum_sha256 = pg_catalog.lower(p_checksum_sha256),
      retention_until = p_retention_until,
      completed_at = pg_catalog.now(),
      lease_expires_at = null,
      claim_token = null,
      updated_at = pg_catalog.now(),
      error_code = null
  where j.id = p_job_id
    and j.status = 'running'
    and j.claim_token = p_claim_token
    and j.lease_expires_at > pg_catalog.now()
    and j.max_runtime_at > pg_catalog.now()
    and p_storage_object_path =
      j.business_id::text || '/'
      || pg_catalog.to_char(j.created_at at time zone 'UTC', 'YYYY') || '/'
      || pg_catalog.to_char(j.created_at at time zone 'UTC', 'MM') || '/'
      || j.id::text || '/attempt-' || j.lease_generation::text || '.json.gz';

  get diagnostics v_updated = row_count;
  return v_updated = 1;
end;
$function$;

create or replace function public.fail_backup_job(
  p_job_id uuid,
  p_claim_token uuid,
  p_error_code text,
  p_retryable boolean default true
)
returns text
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_status text;
begin
  if p_job_id is null
     or p_claim_token is null
     or p_error_code is null
     or p_error_code !~ '^[a-z0-9_]{1,64}$'
     or p_retryable is null then
    raise exception using errcode = '22023', message = 'invalid_failure_metadata';
  end if;

  update public.business_backup_jobs as j
  set status = case
        when p_retryable and j.attempt_count < j.max_attempts then 'queued'
        else 'failed'
      end,
      error_code = p_error_code,
      next_attempt_at = case
        when p_retryable and j.attempt_count < j.max_attempts
          then pg_catalog.now() + pg_catalog.make_interval(
            secs => least(
              3600::double precision,
              30::double precision * pg_catalog.power(2::double precision,
                least(j.attempt_count - 1, 7))
            )
          )
        else j.next_attempt_at
      end,
      completed_at = case
        when p_retryable and j.attempt_count < j.max_attempts then null
        else pg_catalog.now()
      end,
      lease_expires_at = null,
      claim_token = null,
      updated_at = pg_catalog.now()
  where j.id = p_job_id
    and j.status = 'running'
    and j.claim_token = p_claim_token
    and j.lease_expires_at > pg_catalog.now()
    and j.max_runtime_at > pg_catalog.now()
  returning j.status into v_status;

  return coalesce(v_status, 'stale_or_not_claimed');
end;
$function$;

create or replace function public.expire_exhausted_backup_jobs()
returns integer
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_count integer;
begin
  update public.business_backup_jobs as j
  set status = 'failed',
      error_code = 'attempts_exhausted',
      completed_at = pg_catalog.now(),
      lease_expires_at = null,
      claim_token = null,
      updated_at = pg_catalog.now()
  where j.status in ('queued', 'running')
    and j.attempt_count >= j.max_attempts
    and (
      (j.status = 'queued' and j.next_attempt_at <= pg_catalog.now())
      or
      (j.status = 'running' and (
        j.lease_expires_at <= pg_catalog.now()
        or j.max_runtime_at <= pg_catalog.now()
      ))
    );

  get diagnostics v_count = row_count;
  return v_count;
end;
$function$;

-- Trigger helper: clear attempt deadline whenever a claim stops being active.
create or replace function public.clear_backup_job_deadline_after_status_change()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $function$
begin
  if new.status is distinct from 'running' then
    new.max_runtime_at := null;
  end if;
  return new;
end;
$function$;

drop trigger if exists business_backup_jobs_clear_deadline on public.business_backup_jobs;

create trigger business_backup_jobs_clear_deadline
before update of status on public.business_backup_jobs
for each row
when (old.status is distinct from new.status)
execute function public.clear_backup_job_deadline_after_status_change();

-- Function EXECUTE is the API boundary. No browser role or PUBLIC access.
revoke all on function public.claim_next_backup_job(integer, integer) from public, anon, authenticated;
revoke all on function public.heartbeat_backup_job(uuid, uuid, integer) from public, anon, authenticated;
revoke all on function public.complete_backup_job(uuid, uuid, text, jsonb, text, timestamptz) from public, anon, authenticated;
revoke all on function public.fail_backup_job(uuid, uuid, text, boolean) from public, anon, authenticated;
revoke all on function public.expire_exhausted_backup_jobs() from public, anon, authenticated;
revoke all on function public.clear_backup_job_deadline_after_status_change() from public, anon, authenticated;

grant execute on function public.claim_next_backup_job(integer, integer) to service_role;
grant execute on function public.heartbeat_backup_job(uuid, uuid, integer) to service_role;
grant execute on function public.complete_backup_job(uuid, uuid, text, jsonb, text, timestamptz) to service_role;
grant execute on function public.fail_backup_job(uuid, uuid, text, boolean) to service_role;
grant execute on function public.expire_exhausted_backup_jobs() to service_role;

commit;

-- Required disposable-project tests:
-- 1. Verify service_role can execute and anon/authenticated cannot.
-- 2. Verify service_role has the required table privileges.
-- 3. Verify concurrent claims, fencing, heartbeat expiry and hard deadline.
-- 4. Verify completion requires exact server-generated path and current token.
-- 5. Verify retries, exhausted attempts and all status/constraint interactions.
-- 6. Run Supabase database advisors and inspect effective ACLs after applying.
--
-- This proposal does not change default privileges for future objects. Review
-- those separately for every role that creates objects in public.
