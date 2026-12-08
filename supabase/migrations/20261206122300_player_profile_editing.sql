-- Profile editing is authenticated, validated in one transaction, and keeps
-- the public profile row aligned with the signed-in Auth metadata.

do $body$
begin
  if exists (
    select lower(username)
    from public.profiles
    group by lower(username)
    having count(*) > 1
  ) then
    raise exception 'Resolve existing duplicate usernames before applying the profile uniqueness index.';
  end if;
end;
$body$;

create unique index profiles_username_case_insensitive_unique
  on public.profiles (lower(username));

create or replace function public.update_my_profile(
  p_display_name text,
  p_username text
)
returns table (id uuid, display_name text, username text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_display_name text := btrim(p_display_name);
  v_username text := btrim(p_username);
begin
  if v_user_id is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;
  if char_length(v_display_name) not between 2 and 40 then
    raise exception 'Display name must be 2 to 40 characters.' using errcode = '22023';
  end if;
  if v_username !~ '^[A-Za-z0-9_]{3,20}$' then
    raise exception 'Username must be 3 to 20 letters, numbers, or underscores.' using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('potiq:profile_username', 0));
  if exists (
    select 1 from public.profiles p
    where lower(p.username) = lower(v_username) and p.id <> v_user_id
  ) then
    raise exception 'Username is already taken.' using errcode = '23505';
  end if;

  update public.profiles p
  set display_name = v_display_name,
      username = v_username,
      updated_at = now()
  where p.id = v_user_id;
  if not found then
    raise exception 'Profile not found.' using errcode = 'P0002';
  end if;

  update auth.users u
  set raw_user_meta_data = coalesce(u.raw_user_meta_data, '{}'::jsonb)
        || jsonb_build_object('display_name', v_display_name, 'username', v_username),
      updated_at = now()
  where u.id = v_user_id;

  return query
    select p.id, p.display_name, p.username
    from public.profiles p where p.id = v_user_id;
end;
$$;

revoke all on function public.update_my_profile(text, text)
  from public, anon, service_role;
grant execute on function public.update_my_profile(text, text)
  to authenticated;

comment on function public.update_my_profile(text, text) is
  'Updates the caller profile and Auth public metadata atomically; username is case-insensitively unique.';
