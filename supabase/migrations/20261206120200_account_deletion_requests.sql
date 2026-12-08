-- Auditable, non-destructive self-service deletion request queue.
-- This migration records requests only. It does not delete Auth users or data.

create table public.account_deletion_requests (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid references auth.users(id) on delete set null,
  status text not null default 'pending'
    check (status in ('pending', 'in_progress', 'completed', 'rejected')),
  requested_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  processed_at timestamptz,
  constraint account_deletion_requests_processed_state check (
    (status in ('pending', 'in_progress') and processed_at is null)
    or (status in ('completed', 'rejected') and processed_at is not null)
  )
);

create unique index account_deletion_one_active_per_user
  on public.account_deletion_requests(requester_id)
  where requester_id is not null and status in ('pending', 'in_progress');
create index account_deletion_requests_requested_idx
  on public.account_deletion_requests(requested_at)
  where status in ('pending', 'in_progress');

alter table public.account_deletion_requests enable row level security;

create policy account_deletion_request_owner_read
  on public.account_deletion_requests
  for select to authenticated
  using (requester_id = auth.uid());

revoke all on public.account_deletion_requests from public, anon;
revoke insert, update, delete on public.account_deletion_requests from authenticated;
grant select on public.account_deletion_requests to authenticated;

create or replace function public.request_account_deletion()
returns table (request_id uuid, request_status text, submitted_at timestamptz)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_user_id uuid := auth.uid();
  v_request public.account_deletion_requests%rowtype;
begin
  if v_user_id is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;

  -- Serialize concurrent submissions for this account. Repeated requests are
  -- idempotent while one is pending or in progress.
  perform pg_advisory_xact_lock(hashtextextended(v_user_id::text || ':account_deletion', 0));
  select * into v_request
    from public.account_deletion_requests r
    where r.requester_id = v_user_id
      and r.status in ('pending', 'in_progress')
    order by r.requested_at desc
    limit 1
    for update;
  if not found then
    insert into public.account_deletion_requests(requester_id)
      values (v_user_id)
      returning * into v_request;
  end if;

  return query select v_request.id, v_request.status, v_request.requested_at;
end;
$$;

create or replace function public.my_account_deletion_requests()
returns table (request_id uuid, request_status text, submitted_at timestamptz, processed_at timestamptz)
language sql
stable
security invoker
set search_path = public, pg_temp
as $$
  select r.id, r.status, r.requested_at, r.processed_at
  from public.account_deletion_requests r
  where r.requester_id = auth.uid()
  order by r.requested_at desc
  limit 20;
$$;

revoke all on function public.request_account_deletion() from public, anon;
revoke all on function public.my_account_deletion_requests() from public, anon;
grant execute on function public.request_account_deletion() to authenticated;
grant execute on function public.my_account_deletion_requests() to authenticated;

comment on table public.account_deletion_requests is
  'Authenticated deletion requests awaiting an approved, policy-aware processing workflow; request rows are retained after account deletion.';
