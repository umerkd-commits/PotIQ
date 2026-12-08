-- Read-only contract test for the additive Doubles scoring-method column.
begin;
create extension if not exists pgtap with schema extensions;
select extensions.plan(3);

select extensions.ok(
  exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'matches'
      and column_name = 'scoring_method'
      and data_type = 'text'
      and is_nullable = 'NO'
  ),
  'matches persist a required scoring method'
);

select extensions.ok(
  exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'matches'
      and column_name = 'scoring_method'
      and column_default like '%detailed%'
  ),
  'existing and legacy match rows default to Detailed'
);

select extensions.ok(
  exists (
    select 1
    from pg_constraint
    where conrelid = 'public.matches'::regclass
      and conname = 'matches_scoring_method'
      and pg_get_constraintdef(oid) like '%detailed%'
      and pg_get_constraintdef(oid) like '%quick%'
  ),
  'only supported scoring methods can be persisted'
);

select * from extensions.finish();
rollback;
