-- Give every authenticated account the public identity row required by
-- player-facing repositories and server-owned shared-match initialization.
-- Existing profile rows are left unchanged; missing rows are derived only
-- from the account's own Auth metadata, with safe local identifiers as fallback.

create or replace function public.create_profile_for_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_display_name text;
  v_username text;
begin
  v_display_name := nullif(btrim(new.raw_user_meta_data ->> 'display_name'), '');
  v_username := nullif(btrim(new.raw_user_meta_data ->> 'username'), '');

  if v_display_name is null then
    v_display_name := coalesce(nullif(split_part(coalesce(new.email, ''), '@', 1), ''), 'PotIQ Player');
  end if;
  if v_username is null then
    v_username := 'player_' || left(replace(new.id::text, '-', ''), 12);
  end if;

  insert into public.profiles (id, display_name, username)
  values (new.id, v_display_name, v_username)
  on conflict (id) do nothing;

  return new;
end;
$$;

revoke all on function public.create_profile_for_auth_user() from public, anon, authenticated;

create trigger potiq_profile_on_auth_user_created
  after insert on auth.users
  for each row execute function public.create_profile_for_auth_user();

-- Older accounts may predate the trigger. Fill only missing rows and preserve
-- any profile the player has already edited.
insert into public.profiles (id, display_name, username)
select
  u.id,
  coalesce(
    nullif(btrim(u.raw_user_meta_data ->> 'display_name'), ''),
    nullif(split_part(coalesce(u.email, ''), '@', 1), ''),
    'PotIQ Player'
  ),
  coalesce(
    nullif(btrim(u.raw_user_meta_data ->> 'username'), ''),
    'player_' || left(replace(u.id::text, '-', ''), 12)
  )
from auth.users u
where not exists (select 1 from public.profiles p where p.id = u.id);
