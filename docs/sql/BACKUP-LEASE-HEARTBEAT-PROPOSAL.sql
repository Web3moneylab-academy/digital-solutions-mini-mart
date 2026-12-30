-- Mini-Mart Cloud: lease heartbeat extension
-- DESIGN PROPOSAL ONLY. Do not run against production.
-- Apply only after the backup-job ledger and worker-claim proposal have been
-- reviewed and corrected in a disposable Supabase project.

begin;

alter table public.business_backup_jobs
  add column max_runtime_at timestamptz null;

comment on column public.business_backup_jobs.max_runtime_at is
  'Hard deadline for one claimed attempt. Heartbeats may extend the lease only up to this timestamp.';

-- Replace the original claim function with a version that sets a hard attempt deadline.
drop function if exists public.claim_next_backup_job(integer);

create function public.claim_next_backup_job(
  p_lease_seconds integer default 300,
  p_max_runtime_seconds integer default 7200
)
returns setof public.business_backup_jobs
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception using errcode = '42501', message = 'not_authorized';
  end if;

  if p_lease_seconds is null or p_lease_seconds < 30 or p_lease_seconds > 1800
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
    for update skip locked
    limit 1
  )
  update public.business_backup_jobs as j
  set status = 'running',
      attempt_count = j.attempt_count + 1,
      lease_generation = j.lease_generation + 1,
      claim_token = pg_catalog.gen_random_uuid(),
      started_at = pg_catalog.now(),
      max_runtime_at = pg_catalog.now() + pg_catalog.make_interval(secs => p_max_runtime_seconds),
      lease_expires_at = pg_catalog.now() + pg_catalog.make_interval(secs => p_lease_seconds),
      updated_at = pg_catalog.now(),
      error_code = null,
      storage_object_path = null,
      manifest = null,
      checksum_sha256 = null,
      retention_until = null,
      completed_at = null
  from candidate
  where j.id = candidate.id
  returning j.*;
end;
$function$;

-- Extend only the current, still-live claim. A heartbeat cannot revive an expired
-- lease, change the claim token, or extend beyond max_runtime_at.
create or replace function public.heartbeat_backup_job(
  p_job_id uuid,
  p_claim_token uuid,
  p_lease_seconds integer default 300
)
returns timestamptz
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_new_expiry timestamptz;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception using errcode = '42501', message = 'not_authorized';
  end if;

  if p_lease_seconds is null or p_lease_seconds < 30 or p_lease_seconds > 1800 then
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

  return v_new_expiry;
end;
$function$;

-- Clear the hard deadline when a current attempt completes or fails.
create or replace function public.clear_backup_job_deadline_after_terminal_state()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if new.status in ('succeeded', 'failed', 'expired', 'cancelled') then
    new.max_runtime_at := null;
  elsif new.status = 'queued' then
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
execute function public.clear_backup_job_deadline_after_terminal_state();

revoke all on function public.claim_next_backup_job(integer, integer) from public, anon, authenticated;
revoke all on function public.heartbeat_backup_job(uuid, uuid, integer) from public, anon, authenticated;
revoke all on function public.clear_backup_job_deadline_after_terminal_state() from public, anon, authenticated;

grant execute on function public.claim_next_backup_job(integer, integer) to service_role;
grant execute on function public.heartbeat_backup_job(uuid, uuid, integer) to service_role;

commit;

-- Review trigger function ownership and grants separately. The trigger is not an
-- API entry point. Test service-role auth context, lease expiry races, max runtime,
-- and all status transitions in a disposable project before considering adoption.
