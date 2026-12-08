begin;
select extensions.plan(1);

select extensions.ok(
  position('private' in (
    select column_default
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'profiles'
      and column_name = 'rankings_visibility'
  )) > 0,
  'New profiles default to private ranking visibility'
);

select * from extensions.finish();
rollback;
