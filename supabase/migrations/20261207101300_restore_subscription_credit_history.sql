-- Forward-only repair for the authenticated, cursor-paginated wallet history
-- RPC. The local migration ledger recorded the rewards migration as applied,
-- but the routine was absent from the local function catalog.
create or replace function public.my_subscription_credit_history(
  p_before_created_at timestamptz default null,
  p_before_id uuid default null,
  p_page_size integer default 50
) returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_has_more boolean;
  v_transactions jsonb;
  v_next_cursor jsonb;
begin
  if v_user_id is null then
    raise exception 'Authentication required.' using errcode = '28000';
  end if;
  if p_page_size is null or p_page_size not between 1 and 100
     or ((p_before_created_at is null) <> (p_before_id is null)) then
    raise exception 'A valid history page size and cursor are required.' using errcode = '22023';
  end if;

  select count(*) > p_page_size into v_has_more
  from (
    select l.id from public.subscription_credit_ledger l
    where l.user_id = v_user_id
      and (p_before_created_at is null
        or (l.created_at, l.id) < (p_before_created_at, p_before_id))
    order by l.created_at desc, l.id desc
    limit p_page_size + 1
  ) page_rows;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', page_rows.id,
    'currency', page_rows.currency_code,
    'amount_minor', page_rows.amount_minor,
    'type', page_rows.entry_type,
    'description', page_rows.description,
    'created_at', page_rows.created_at
  ) order by page_rows.created_at desc, page_rows.id desc), '[]'::jsonb)
  into v_transactions
  from (
    select l.id, l.currency_code, l.amount_minor, l.entry_type,
      l.description, l.created_at
    from public.subscription_credit_ledger l
    where l.user_id = v_user_id
      and (p_before_created_at is null
        or (l.created_at, l.id) < (p_before_created_at, p_before_id))
    order by l.created_at desc, l.id desc
    limit p_page_size
  ) page_rows;

  if v_has_more then
    select jsonb_build_object('created_at', tail.created_at, 'id', tail.id)
      into v_next_cursor
    from (
      select l.created_at, l.id
      from public.subscription_credit_ledger l
      where l.user_id = v_user_id
        and (p_before_created_at is null
          or (l.created_at, l.id) < (p_before_created_at, p_before_id))
      order by l.created_at desc, l.id desc
      offset p_page_size - 1 limit 1
    ) tail;
  end if;

  return jsonb_build_object(
    'transactions', v_transactions,
    'has_more', coalesce(v_has_more, false),
    'next_cursor', v_next_cursor
  );
end;
$$;

revoke all on function public.my_subscription_credit_history(timestamptz, uuid, integer)
  from public, anon, service_role;
grant execute on function public.my_subscription_credit_history(timestamptz, uuid, integer)
  to authenticated;
