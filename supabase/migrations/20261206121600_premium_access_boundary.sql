-- Trusted Premium entitlement ledger and server-side Free-tier boundaries.
-- Store-specific verification/notification services must write this ledger
-- with the service role. Client applications can only read their own status.

create schema if not exists private;
revoke all on schema private from public, anon, authenticated, service_role;

create table public.premium_subscription_entitlements (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  store text not null check (store in ('apple', 'google')),
  plan_key text not null check (plan_key in ('weekly', 'monthly', 'annual')),
  product_id text not null check (char_length(btrim(product_id)) between 1 and 200),
  store_transaction_id text not null check (
    char_length(btrim(store_transaction_id)) between 1 and 255
  ),
  original_transaction_id text not null check (
    char_length(btrim(original_transaction_id)) between 1 and 255
  ),
  state text not null check (state in (
    'pending', 'trialing', 'active', 'grace_period', 'billing_retry',
    'expired', 'refunded', 'revoked'
  )),
  verified_at timestamptz not null,
  expires_at timestamptz not null,
  will_renew boolean not null default false,
  trial_started_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint premium_trial_metadata_complete check (
    state <> 'trialing' or (
      trial_started_at is not null
    )
  ),
  constraint premium_trial_duration_14_days check (
    state <> 'trialing' or abs(
      extract(epoch from (expires_at - trial_started_at)) - 1209600
    ) < 60
  ),
  constraint premium_store_transaction_unique unique (store, store_transaction_id)
);

create index premium_entitlements_user_expiry_idx
  on public.premium_subscription_entitlements(user_id, expires_at desc);
create index premium_entitlements_original_transaction_idx
  on public.premium_subscription_entitlements(store, original_transaction_id);

-- A PotIQ account can claim one trial across plans/platforms. The store
-- verifier must also enforce its native introductory-offer eligibility for
-- Apple/Google accounts; no store-account fingerprint is retained here.
create table public.premium_trial_claims (
  user_id uuid not null references auth.users(id) on delete cascade,
  entitlement_id uuid not null references public.premium_subscription_entitlements(id) on delete cascade,
  store text not null check (store in ('apple', 'google')),
  claimed_at timestamptz not null default now(),
  constraint premium_trial_once_per_potiq_user unique (user_id),
  constraint premium_trial_once_per_entitlement unique (entitlement_id)
);

alter table public.premium_subscription_entitlements enable row level security;
alter table public.premium_trial_claims enable row level security;
revoke all on public.premium_subscription_entitlements
  from public, anon, authenticated;
revoke all on public.premium_trial_claims from public, anon, authenticated;
grant select, insert, update on public.premium_subscription_entitlements to service_role;
grant select, insert, update on public.premium_trial_claims to service_role;

create or replace function private.premium_user_is_active(target_user uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select target_user is not null and exists (
    select 1
    from public.premium_subscription_entitlements e
    where e.user_id = target_user
      and e.state in ('trialing', 'active')
      and e.verified_at <= now()
      and e.expires_at > now()
  );
$$;
revoke all on function private.premium_user_is_active(uuid)
  from public, anon, authenticated, service_role;

create or replace function public.has_active_premium_access()
returns boolean
language sql
stable
security definer
set search_path = public, private, pg_temp
as $$
  select auth.uid() is not null and private.premium_user_is_active(auth.uid());
$$;
revoke all on function public.has_active_premium_access() from public, anon;
grant execute on function public.has_active_premium_access() to authenticated;

create or replace function public.my_premium_entitlement()
returns jsonb
language sql
stable
security definer
set search_path = public, private, pg_temp
as $$
  select case
    when auth.uid() is null then jsonb_build_object('state', 'unauthenticated', 'active', false)
    else coalesce(
      (
        select jsonb_build_object(
          'state', e.state,
          'plan', e.plan_key,
          'store', e.store,
          'expires_at', e.expires_at,
          'will_renew', e.will_renew,
          'active', e.state in ('trialing', 'active')
            and e.verified_at <= now() and e.expires_at > now()
        )
        from public.premium_subscription_entitlements e
        where e.user_id = auth.uid()
        order by
          (e.state in ('trialing', 'active') and e.verified_at <= now()
            and e.expires_at > now()) desc,
          e.expires_at desc,
          e.updated_at desc
        limit 1
      ),
      jsonb_build_object('state', 'none', 'active', false)
    )
  end;
$$;
revoke all on function public.my_premium_entitlement() from public, anon;
grant execute on function public.my_premium_entitlement() to authenticated;

create or replace function private.enforce_premium_trial_claim()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  prior_claim public.premium_trial_claims%rowtype;
begin
  if new.state <> 'trialing' then return new; end if;
  select * into prior_claim
    from public.premium_trial_claims c
    where c.user_id = new.user_id for update;
  if found then
    if prior_claim.entitlement_id <> new.id or prior_claim.store <> new.store then
      raise exception 'A Premium trial has already been claimed for this account.'
        using errcode = '23505';
    end if;
    return new;
  end if;
  insert into public.premium_trial_claims(
    user_id, entitlement_id, store
  ) values (
    new.user_id, new.id, new.store
  );
  return new;
end;
$$;
revoke all on function private.enforce_premium_trial_claim()
  from public, anon, authenticated, service_role;
create trigger premium_trial_claim_guard
  before insert or update of state, store, user_id
  on public.premium_subscription_entitlements
  for each row execute function private.enforce_premium_trial_claim();

create or replace function private.require_active_premium_for_live_write()
returns trigger
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  target_user uuid;
begin
  if tg_table_name = 'live_matches' then
    target_user := new.created_by;
  elsif tg_table_name = 'live_match_participants' then
    if tg_op = 'UPDATE' and new.approval_status = old.approval_status
       and new.role = old.role then
      return new;
    end if;
    target_user := new.user_id;
  elsif tg_table_name = 'live_match_join_attempts' then
    target_user := new.user_id;
  else
    target_user := new.actor_id;
  end if;
  if not private.premium_user_is_active(target_user) then
    raise exception 'Active, verified PotIQ Premium is required for shared multiplayer.'
      using errcode = '42501';
  end if;
  return new;
end;
$$;
revoke all on function private.require_active_premium_for_live_write()
  from public, anon, authenticated, service_role;

create trigger live_match_premium_create_guard
  before insert on public.live_matches
  for each row execute function private.require_active_premium_for_live_write();
create trigger live_match_premium_participant_guard
  before insert or update of approval_status, role
  on public.live_match_participants
  for each row execute function private.require_active_premium_for_live_write();
create trigger live_match_premium_event_guard
  before insert on public.live_match_events
  for each row execute function private.require_active_premium_for_live_write();

-- Rejected or expired accounts cannot use an existing invite, including the
-- duplicate-join path, which may not insert a new participant row.
create trigger live_match_premium_join_attempt_guard
  before insert or update on public.live_match_join_attempts
  for each row execute function private.require_active_premium_for_live_write();

-- Keep historical rows, but suspend their authenticated visibility during an
-- expired/revoked entitlement. A later verified entitlement restores access.
drop policy if exists live_matches_read on public.live_matches;
create policy live_matches_read on public.live_matches
  for select to authenticated using (
    public.has_active_premium_access()
    and (public.is_live_match_approved_member(id) or manager_id = auth.uid())
  );
drop policy if exists live_participants_read on public.live_match_participants;
create policy live_participants_read on public.live_match_participants
  for select to authenticated using (
    public.has_active_premium_access()
    and public.can_read_live_match_roster(match_id)
  );
drop policy if exists live_events_read on public.live_match_events;
create policy live_events_read on public.live_match_events
  for select to authenticated using (
    public.has_active_premium_access()
    and public.is_live_match_approved_member(match_id)
  );

-- Friend discovery and relationships require Premium. Blocking and blocked-list
-- access remain available as essential privacy/safety controls to every user.
create or replace function public.require_premium_for_social()
returns void
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;
  if not private.premium_user_is_active(auth.uid()) then
    raise exception 'Active, verified PotIQ Premium is required for Friends and player discovery.'
      using errcode = '42501';
  end if;
end;
$$;
revoke all on function public.require_premium_for_social() from public, anon, authenticated;

create or replace function private.enforce_premium_friend_relationship()
returns trigger
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
begin
  if auth.uid() is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;
  if not private.premium_user_is_active(auth.uid()) then
    raise exception 'Active, verified PotIQ Premium is required for Friends.'
      using errcode = '42501';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;
revoke all on function private.enforce_premium_friend_relationship()
  from public, anon, authenticated, service_role;
create trigger premium_friend_relationship_guard
  before insert or update on public.friend_relationships
  for each row execute function private.enforce_premium_friend_relationship();

create or replace function public.is_friend_with(target_user uuid)
returns boolean
language sql
stable
security definer
set search_path = public, private, pg_temp
as $$
  select auth.uid() is not null
    and private.premium_user_is_active(auth.uid())
    and exists (
      select 1 from public.friend_relationships r
      where r.status = 'accepted'
        and ((r.requester_id = auth.uid() and r.receiver_id = target_user)
          or (r.receiver_id = auth.uid() and r.requester_id = target_user))
    );
$$;
revoke all on function public.is_friend_with(uuid) from public, anon;
grant execute on function public.is_friend_with(uuid) to authenticated;

drop policy if exists friend_relationships_participant_read
  on public.friend_relationships;
create policy friend_relationships_participant_read
  on public.friend_relationships for select to authenticated
  using (
    public.has_active_premium_access()
    and (requester_id = auth.uid() or receiver_id = auth.uid())
  );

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
set search_path = public, private
as $$
declare
  term text := btrim(search_term);
  recent_searches integer;
begin
  perform public.require_premium_for_social();
  if term is null or char_length(term) < 3 or term !~ '^[A-Za-z0-9_.@-]+$' then
    raise exception 'Enter at least three letters, numbers, or allowed username characters.' using errcode = '22023';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(auth.uid()::text || ':player_search', 0));
  delete from public.player_search_events
    where searched_at < now() - interval '2 days';
  select count(*) into recent_searches
    from public.player_search_events
    where searched_by = auth.uid()
      and searched_at > now() - interval '1 minute';
  if recent_searches >= 30 then
    raise exception 'Search limit reached. Try again shortly.' using errcode = '54000';
  end if;
  insert into public.player_search_events(searched_by) values (auth.uid());
  return query
  select p.id, p.potiq_id, p.username, p.display_name, p.avatar_url
  from public.profiles p
  where p.id <> auth.uid()
    and public.can_view_profile_category(p.id, 'profile')
    and (left(lower(p.username), char_length(term)) = lower(term)
      or left(upper(p.potiq_id), char_length(term)) = upper(term))
  order by lower(p.username)
  limit 20;
end;
$$;

create or replace function public.send_friend_request(target_user uuid)
returns public.friend_relationships
language plpgsql
security definer
set search_path = public, private
as $$
declare
  actor uuid := auth.uid();
  current_row public.friend_relationships;
begin
  perform public.require_premium_for_social();
  if target_user = actor then raise exception 'You cannot add yourself.' using errcode = '22023'; end if;
  perform pg_advisory_xact_lock(hashtextextended(least(actor::text, target_user::text) || ':' || greatest(actor::text, target_user::text), 0));
  if not exists (select 1 from public.profiles p where p.id = target_user)
    or not public.can_view_profile_category(target_user, 'profile') then
    raise exception 'Player is unavailable.' using errcode = 'P0002';
  end if;
  if exists (select 1 from public.player_blocks b where
      (b.blocker_id = actor and b.blocked_id = target_user)
      or (b.blocker_id = target_user and b.blocked_id = actor)) then
    raise exception 'This friendship is unavailable.' using errcode = '42501';
  end if;
  select * into current_row from public.friend_relationships r
    where r.requester_id = target_user and r.receiver_id = actor and r.status = 'pending'
    for update;
  if found then
    update public.friend_relationships set status = 'accepted', updated_at = now()
      where id = current_row.id returning * into current_row;
    return current_row;
  end if;
  if exists (select 1 from public.friend_relationships r
      where r.requester_id = actor and r.receiver_id = target_user) then
    raise exception 'A friend request or friendship already exists.' using errcode = '23505';
  end if;
  insert into public.friend_relationships(requester_id, receiver_id)
    values (actor, target_user) returning * into current_row;
  return current_row;
end;
$$;

create or replace function public.respond_friend_request(request_id uuid, accept boolean)
returns public.friend_relationships
language plpgsql
security definer
set search_path = public, private
as $$
declare current_row public.friend_relationships;
begin
  perform public.require_premium_for_social();
  select * into current_row from public.friend_relationships r
    where r.id = request_id and r.receiver_id = auth.uid() and r.status = 'pending'
    for update;
  if not found then raise exception 'Friend request not found.' using errcode = 'P0002'; end if;
  if accept then
    if exists (select 1 from public.player_blocks b where
      (b.blocker_id = auth.uid() and b.blocked_id = current_row.requester_id)
      or (b.blocker_id = current_row.requester_id and b.blocked_id = auth.uid())) then
      raise exception 'This friendship is unavailable.' using errcode = '42501';
    end if;
    update public.friend_relationships set status = 'accepted', updated_at = now()
      where id = request_id returning * into current_row;
    return current_row;
  end if;
  delete from public.friend_relationships where id = request_id;
  return current_row;
end;
$$;

create or replace function public.cancel_friend_request(target_user uuid)
returns void
language plpgsql
security definer
set search_path = public, private
as $$
begin
  perform public.require_premium_for_social();
  delete from public.friend_relationships
  where requester_id = auth.uid() and receiver_id = target_user and status = 'pending';
end;
$$;

create or replace function public.remove_friend(target_user uuid)
returns void
language plpgsql
security definer
set search_path = public, private
as $$
begin
  perform public.require_premium_for_social();
  delete from public.friend_relationships r
  where r.status = 'accepted'
    and ((r.requester_id = auth.uid() and r.receiver_id = target_user)
      or (r.receiver_id = auth.uid() and r.requester_id = target_user));
end;
$$;

revoke all on function public.search_players(text) from public, anon;
revoke all on function public.send_friend_request(uuid) from public, anon;
revoke all on function public.respond_friend_request(uuid, boolean) from public, anon;
revoke all on function public.cancel_friend_request(uuid) from public, anon;
revoke all on function public.remove_friend(uuid) from public, anon;
grant execute on function public.search_players(text) to authenticated;
grant execute on function public.send_friend_request(uuid) to authenticated;
grant execute on function public.respond_friend_request(uuid, boolean) to authenticated;
grant execute on function public.cancel_friend_request(uuid) to authenticated;
grant execute on function public.remove_friend(uuid) to authenticated;

comment on table public.premium_subscription_entitlements is
  'Server-verified store entitlement events. Client roles cannot write this table; prices and trial offers come from the native stores.';
comment on table public.premium_trial_claims is
  'One-time trial claims per PotIQ account; native store offer eligibility must also be checked by the trusted verifier.';
