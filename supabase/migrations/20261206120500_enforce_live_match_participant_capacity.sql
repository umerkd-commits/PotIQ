-- Enforce lobby capacity in the database so clients cannot exceed a mode's
-- roster limit by sending concurrent or repeated join requests.

create or replace function public.live_match_capacity(target_mode text)
returns integer
language sql
immutable
set search_path = public, pg_temp
as $$
  select case target_mode
    when 'snooker_standard' then 2
    when 'snooker_doubles_v1' then 4
    when 'snooker_doubles_v2' then 4
    when 'century' then 10
    when 'team_century' then 8
    when 'shootout' then 2
    when 'points' then 12
    else null
  end;
$$;

revoke all on function public.live_match_capacity(text) from public, anon;
grant execute on function public.live_match_capacity(text) to authenticated;

create or replace function public.enforce_live_match_participant_capacity()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_mode text;
  v_capacity integer;
  v_count integer;
begin
  if tg_op = 'UPDATE'
     and new.approval_status is not distinct from old.approval_status then
    return new;
  end if;
  if new.approval_status = 'rejected' then
    return new;
  end if;

  select game_mode into v_mode
    from public.live_matches where id = new.match_id for update;
  if not found then
    raise exception 'Live match not found.' using errcode = 'P0002';
  end if;
  v_capacity := public.live_match_capacity(v_mode);
  if v_capacity is null then
    raise exception 'Unsupported live match mode.' using errcode = '22023';
  end if;

  select count(*) into v_count
    from public.live_match_participants p
    where p.match_id = new.match_id
      and p.approval_status in ('pending', 'approved')
      and (tg_op = 'INSERT' or p.id <> new.id);
  if v_count >= v_capacity then
    raise exception 'This lobby has reached its participant limit.'
      using errcode = '23514';
  end if;
  return new;
end;
$$;

revoke all on function public.enforce_live_match_participant_capacity()
  from public, anon, authenticated;

create trigger live_match_participant_capacity
before insert or update of approval_status on public.live_match_participants
for each row execute function public.enforce_live_match_participant_capacity();
