-- Mini-Mart Cloud: atomic backup worker protocol
-- DESIGN PROPOSAL ONLY. Do not run against production.
-- Depends on business_backup_jobs from BACKUP-JOB-LEDGER-PROPOSAL.sql.
-- Validate syntax, auth.role() behavior, ownership and grants in a disposable project.

begin;

alter table public.business_backup_jobs
  add column claim_token uuid null,
  add column lease_generation bigint not null default 0
    check (lease_generation >= 0);

comment on column public.business_backup_jobs.claim_token is
  'Unpredictable per-attempt fencing token. A worker must present it to finalize the attempt.';
comment on column public.business_backup_jobs.lease_generation is
  'Monotonically increasing per-job attempt generation; fences stale workers after a reclaim.';

-- Claim one due queued job or one job whose previous lease expired.
-- The row lock and UPDATE occur in one database statement.
create or replace function public.claim_next_backup_job(p_lease_seconds integer default 300)
returns setof public.business_backup_jobs
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception using errcode = '42501', message = 'not_authorized';
  end if;

  if p_lease_seconds is null or p_lease_seconds < 30 or p_lease_seconds > 1800 then
    raise exception using errcode = '22023', message = 'invalid_lease_duration';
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
    for update skip locked
    limit 1
  )
  update public.business_backup_jobs as j
  set status = 'running',
      attempt_count = j.attempt_count + 1,
      lease_generation = j.lease_generation + 1,
      claim_token = pg_catalog.gen_random_uuid(),
      started_at = coalesce(j.started_at, pg_catalog.now()),
      lease_expires_at = pg_catalog.now() + pg_catalog.make_interval(secs => p_lease_seconds),
      updated_at = pg_catalog.now(),
      error_code = null
  from candidate
  where j.id = candidate.id
  returning j.*;
end;
$function$;

-- A worker may complete only the current, unexpired attempt.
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
security definer
set search_path = ''
as $function$
declare
  v_updated integer;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception using errcode = '42501', message = 'not_authorized';
  end if;

  if p_storage_object_path is null
     or p_storage_object_path !~ '^[0-9a-fA-F-]{36}/[0-9]{4}/[0-9]{2}/[0-9a-fA-F-]{36}/attempt-[0-9]+[.]json[.]gz$'
     or p_manifest is null
     or pg_catalog.jsonb_typeof(p_manifest) <> 'object'
     or p_checksum_sha256 is null
     or p_checksum_sha256 !~ '^[0-9a-fA-F]{64}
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
    and p_storage_object_path like j.business_id::text || '/' || pg_catalog.to_char(j.created_at at time zone 'UTC', 'YYYY') || '/' || pg_catalog.to_char(j.created_at at time zone 'UTC', 'MM') || '/' || j.id::text || '/attempt-' || j.lease_generation::text || '.json.gz';

  get diagnostics v_updated = row_count;
  return v_updated = 1;
end;
$function$;

-- Retry transient failures with bounded exponential backoff; terminally fail at max attempts.
create or replace function public.fail_backup_job(
  p_job_id uuid,
  p_claim_token uuid,
  p_error_code text,
  p_retryable boolean default true
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_status text;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception using errcode = '42501', message = 'not_authorized';
  end if;

  if p_error_code is null or p_error_code !~ '^[a-z0-9_]{1,64}
    raise exception using errcode = '22023', message = 'invalid_error_code';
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
            secs => least(3600, 30 * (2 ^ least(j.attempt_count - 1, 7))::integer)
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
  returning j.status into v_status;

  return coalesce(v_status, 'stale_or_not_claimed');
end;
$function$;

-- Do not leave exhausted expired leases stuck in 'running'.
create or replace function public.expire_exhausted_backup_jobs()
returns integer
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_count integer;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception using errcode = '42501', message = 'not_authorized';
  end if;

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
      (j.status = 'running' and j.lease_expires_at <= pg_catalog.now())
    );

  get diagnostics v_count = row_count;
  return v_count;
end;
$function$;

-- Remove any default PUBLIC/anon/authenticated EXECUTE grant.
revoke all on function public.claim_next_backup_job(integer) from public, anon, authenticated;
revoke all on function public.complete_backup_job(uuid, uuid, text, jsonb, text, timestamptz) from public, anon, authenticated;
revoke all on function public.fail_backup_job(uuid, uuid, text, boolean) from public, anon, authenticated;
revoke all on function public.expire_exhausted_backup_jobs() from public, anon, authenticated;

grant execute on function public.claim_next_backup_job(integer) to service_role;
grant execute on function public.complete_backup_job(uuid, uuid, text, jsonb, text, timestamptz) to service_role;
grant execute on function public.fail_backup_job(uuid, uuid, text, boolean) to service_role;
grant execute on function public.expire_exhausted_backup_jobs() to service_role;

commit;

-- Review function ownership, SECURITY DEFINER search_path, effective EXECUTE ACLs,
-- auth.role() behavior under Edge Function service-role calls, and all state transitions.
-- This proposal assumes a Supabase role context where auth.role() = 'service_role'.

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
    and p_storage_object_path like j.business_id::text || '/' || pg_catalog.to_char(j.created_at at time zone 'UTC', 'YYYY') || '/' || pg_catalog.to_char(j.created_at at time zone 'UTC', 'MM') || '/' || j.id::text || '/attempt-' || j.lease_generation::text || '.json.gz';

  get diagnostics v_updated = row_count;
  return v_updated = 1;
end;
$function$;

-- Retry transient failures with bounded exponential backoff; terminally fail at max attempts.
create or replace function public.fail_backup_job(
  p_job_id uuid,
  p_claim_token uuid,
  p_error_code text,
  p_retryable boolean default true
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_status text;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception using errcode = '42501', message = 'not_authorized';
  end if;

  if p_error_code is null or p_error_code !~ '^[a-z0-9_]{1,64}$' then
    raise exception using errcode = '22023', message = 'invalid_error_code';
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
            secs => least(3600, 30 * (2 ^ least(j.attempt_count - 1, 7))::integer)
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
  returning j.status into v_status;

  return coalesce(v_status, 'stale_or_not_claimed');
end;
$function$;

-- Do not leave exhausted expired leases stuck in 'running'.
create or replace function public.expire_exhausted_backup_jobs()
returns integer
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_count integer;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception using errcode = '42501', message = 'not_authorized';
  end if;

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
      (j.status = 'running' and j.lease_expires_at <= pg_catalog.now())
    );

  get diagnostics v_count = row_count;
  return v_count;
end;
$function$;

-- Remove any default PUBLIC/anon/authenticated EXECUTE grant.
revoke all on function public.claim_next_backup_job(integer) from public, anon, authenticated;
revoke all on function public.complete_backup_job(uuid, uuid, text, jsonb, text, timestamptz) from public, anon, authenticated;
revoke all on function public.fail_backup_job(uuid, uuid, text, boolean) from public, anon, authenticated;
revoke all on function public.expire_exhausted_backup_jobs() from public, anon, authenticated;

grant execute on function public.claim_next_backup_job(integer) to service_role;
grant execute on function public.complete_backup_job(uuid, uuid, text, jsonb, text, timestamptz) to service_role;
grant execute on function public.fail_backup_job(uuid, uuid, text, boolean) to service_role;
grant execute on function public.expire_exhausted_backup_jobs() to service_role;

commit;

-- Review function ownership, SECURITY DEFINER search_path, effective EXECUTE ACLs,
-- auth.role() behavior under Edge Function service-role calls, and all state transitions.
-- This proposal assumes a Supabase role context where auth.role() = 'service_role'.
 or p_retryable is null then
    raise exception using errcode = '22023', message = 'invalid_error_code';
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
            secs => least(3600, 30 * (2 ^ least(j.attempt_count - 1, 7))::integer)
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
  returning j.status into v_status;

  return coalesce(v_status, 'stale_or_not_claimed');
end;
$function$;

-- Do not leave exhausted expired leases stuck in 'running'.
create or replace function public.expire_exhausted_backup_jobs()
returns integer
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_count integer;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception using errcode = '42501', message = 'not_authorized';
  end if;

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
      (j.status = 'running' and j.lease_expires_at <= pg_catalog.now())
    );

  get diagnostics v_count = row_count;
  return v_count;
end;
$function$;

-- Remove any default PUBLIC/anon/authenticated EXECUTE grant.
revoke all on function public.claim_next_backup_job(integer) from public, anon, authenticated;
revoke all on function public.complete_backup_job(uuid, uuid, text, jsonb, text, timestamptz) from public, anon, authenticated;
revoke all on function public.fail_backup_job(uuid, uuid, text, boolean) from public, anon, authenticated;
revoke all on function public.expire_exhausted_backup_jobs() from public, anon, authenticated;

grant execute on function public.claim_next_backup_job(integer) to service_role;
grant execute on function public.complete_backup_job(uuid, uuid, text, jsonb, text, timestamptz) to service_role;
grant execute on function public.fail_backup_job(uuid, uuid, text, boolean) to service_role;
grant execute on function public.expire_exhausted_backup_jobs() to service_role;

commit;

-- Review function ownership, SECURITY DEFINER search_path, effective EXECUTE ACLs,
-- auth.role() behavior under Edge Function service-role calls, and all state transitions.
-- This proposal assumes a Supabase role context where auth.role() = 'service_role'.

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
    and p_storage_object_path like j.business_id::text || '/' || pg_catalog.to_char(j.created_at at time zone 'UTC', 'YYYY') || '/' || pg_catalog.to_char(j.created_at at time zone 'UTC', 'MM') || '/' || j.id::text || '/attempt-' || j.lease_generation::text || '.json.gz';

  get diagnostics v_updated = row_count;
  return v_updated = 1;
end;
$function$;

-- Retry transient failures with bounded exponential backoff; terminally fail at max attempts.
create or replace function public.fail_backup_job(
  p_job_id uuid,
  p_claim_token uuid,
  p_error_code text,
  p_retryable boolean default true
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_status text;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception using errcode = '42501', message = 'not_authorized';
  end if;

  if p_error_code is null or p_error_code !~ '^[a-z0-9_]{1,64}$' then
    raise exception using errcode = '22023', message = 'invalid_error_code';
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
            secs => least(3600, 30 * (2 ^ least(j.attempt_count - 1, 7))::integer)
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
  returning j.status into v_status;

  return coalesce(v_status, 'stale_or_not_claimed');
end;
$function$;

-- Do not leave exhausted expired leases stuck in 'running'.
create or replace function public.expire_exhausted_backup_jobs()
returns integer
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_count integer;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception using errcode = '42501', message = 'not_authorized';
  end if;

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
      (j.status = 'running' and j.lease_expires_at <= pg_catalog.now())
    );

  get diagnostics v_count = row_count;
  return v_count;
end;
$function$;

-- Remove any default PUBLIC/anon/authenticated EXECUTE grant.
revoke all on function public.claim_next_backup_job(integer) from public, anon, authenticated;
revoke all on function public.complete_backup_job(uuid, uuid, text, jsonb, text, timestamptz) from public, anon, authenticated;
revoke all on function public.fail_backup_job(uuid, uuid, text, boolean) from public, anon, authenticated;
revoke all on function public.expire_exhausted_backup_jobs() from public, anon, authenticated;

grant execute on function public.claim_next_backup_job(integer) to service_role;
grant execute on function public.complete_backup_job(uuid, uuid, text, jsonb, text, timestamptz) to service_role;
grant execute on function public.fail_backup_job(uuid, uuid, text, boolean) to service_role;
grant execute on function public.expire_exhausted_backup_jobs() to service_role;

commit;

-- Review function ownership, SECURITY DEFINER search_path, effective EXECUTE ACLs,
-- auth.role() behavior under Edge Function service-role calls, and all state transitions.
-- This proposal assumes a Supabase role context where auth.role() = 'service_role'.
