-- Private, account-scoped copies of device-first match history.
-- These archives are never competitive results; rankings read only validated
-- canonical records from public.live_matches.

create table public.personal_match_archives (
  owner_id uuid not null references auth.users(id) on delete cascade,
  match_id uuid not null,
  game_mode text not null check (game_mode in (
    'snooker_standard', 'snooker_doubles_v1', 'snooker_doubles_v2',
    'points', 'century', 'team_century', 'shootout'
  )),
  payload jsonb not null check (jsonb_typeof(payload) = 'object'),
  revision bigint not null default 1 check (revision > 0),
  record_kind text not null default 'personal'
    check (record_kind = 'personal'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (owner_id, match_id)
);

create index personal_match_archives_owner_updated
  on public.personal_match_archives(owner_id, updated_at desc);

alter table public.personal_match_archives enable row level security;
revoke all on public.personal_match_archives from public, anon, authenticated;
grant select on public.personal_match_archives to authenticated;
create policy personal_match_archives_select_own
  on public.personal_match_archives
  for select to authenticated
  using (owner_id = (select auth.uid()));

create or replace function public.sync_personal_match_archive(
  p_match_id uuid,
  p_game_mode text,
  p_payload jsonb,
  p_expected_revision bigint default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_owner uuid := auth.uid();
  v_archive public.personal_match_archives%rowtype;
begin
  if v_owner is null then
    raise exception using errcode = '28000', message = 'Authentication required.';
  end if;
  if p_match_id is null or p_game_mode not in (
    'snooker_standard', 'snooker_doubles_v1', 'snooker_doubles_v2',
    'points', 'century', 'team_century', 'shootout'
  ) or p_payload is null or jsonb_typeof(p_payload) <> 'object'
     or pg_catalog.pg_column_size(p_payload) > 2097152 then
    raise exception using errcode = '22023', message = 'Invalid personal match archive.';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(v_owner::text || ':' || p_match_id::text, 0)
  );
  select * into v_archive
  from public.personal_match_archives
  where owner_id = v_owner and match_id = p_match_id
  for update;

  if not found then
    if p_expected_revision is not null then
      return pg_catalog.jsonb_build_object(
        'status', 'conflict', 'revision', 0, 'payload', null
      );
    end if;
    insert into public.personal_match_archives(owner_id, match_id, game_mode, payload)
    values (v_owner, p_match_id, p_game_mode, p_payload)
    returning * into v_archive;
    return pg_catalog.jsonb_build_object(
      'status', 'stored', 'revision', v_archive.revision,
      'payload', v_archive.payload
    );
  end if;

  if v_archive.game_mode <> p_game_mode then
    raise exception using errcode = '23514', message = 'Match mode cannot change.';
  end if;
  if v_archive.payload = p_payload then
    return pg_catalog.jsonb_build_object(
      'status', 'unchanged', 'revision', v_archive.revision,
      'payload', v_archive.payload
    );
  end if;
  if p_expected_revision is null or p_expected_revision <> v_archive.revision then
    return pg_catalog.jsonb_build_object(
      'status', 'conflict', 'revision', v_archive.revision,
      'payload', v_archive.payload
    );
  end if;

  update public.personal_match_archives
  set payload = p_payload,
      revision = revision + 1,
      updated_at = pg_catalog.now()
  where owner_id = v_owner and match_id = p_match_id
  returning * into v_archive;
  return pg_catalog.jsonb_build_object(
    'status', 'stored', 'revision', v_archive.revision,
    'payload', v_archive.payload
  );
end;
$$;

revoke all on function public.sync_personal_match_archive(uuid,text,jsonb,bigint)
  from public, anon;
grant execute on function public.sync_personal_match_archive(uuid,text,jsonb,bigint)
  to authenticated;

comment on table public.personal_match_archives is
  'Private per-account copies for cross-device personal history and offline recovery; never a verified competitive-result source.';
comment on function public.sync_personal_match_archive(uuid,text,jsonb,bigint) is
  'Authenticated, idempotent compare-and-swap archive sync. Divergent revisions are returned as conflicts and never overwritten.';
