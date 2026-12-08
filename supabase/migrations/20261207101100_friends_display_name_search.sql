-- Extend authenticated Friends discovery to match server-controlled display
-- names. Existing Premium, privacy, blocking, search throttling and grants
-- remain enforced by the same trusted RPC.
create or replace function public.search_players(search_term text)
returns table (
  id uuid,
  potiq_id text,
  username text,
  display_name text,
  avatar_url text
)
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  term text := btrim(search_term);
  recent_searches integer;
begin
  perform public.require_premium_for_social();
  if term is null or char_length(term) < 3 or char_length(term) > 64
     or term ~ '[[:cntrl:]]' then
    raise exception 'Enter between 3 and 64 characters to search.'
      using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(
    hashtextextended(auth.uid()::text || ':player_search', 0)
  );
  delete from public.player_search_events
  where searched_at < now() - interval '2 days';
  select count(*) into recent_searches
  from public.player_search_events
  where searched_by = auth.uid()
    and searched_at > now() - interval '1 minute';
  if recent_searches >= 30 then
    raise exception 'Search limit reached. Try again shortly.'
      using errcode = '54000';
  end if;
  insert into public.player_search_events(searched_by) values (auth.uid());

  return query
  select p.id, p.potiq_id, p.username, p.display_name, p.avatar_url
  from public.profiles p
  where p.id <> auth.uid()
    and public.can_view_profile_category(p.id, 'profile')
    and (
      left(lower(p.username), char_length(term)) = lower(term)
      or left(upper(p.potiq_id), char_length(term)) = upper(term)
      or left(lower(coalesce(p.display_name, '')), char_length(term)) = lower(term)
    )
  order by
    case
      when lower(p.username) = lower(term) then 0
      when upper(p.potiq_id) = upper(term) then 1
      when lower(coalesce(p.display_name, '')) = lower(term) then 2
      else 3
    end,
    lower(coalesce(p.display_name, '')),
    lower(p.username)
  limit 20;
end;
$$;

revoke all on function public.search_players(text) from public, anon;
grant execute on function public.search_players(text) to authenticated;
