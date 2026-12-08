-- Read-only security assertions for authenticated profile editing.
create extension if not exists pgtap with schema extensions;

select extensions.plan(5);

select extensions.ok(
  has_function_privilege(
    'authenticated', 'public.update_my_profile(text,text)', 'EXECUTE'
  ) and not has_function_privilege(
    'anon', 'public.update_my_profile(text,text)', 'EXECUTE'
  ) and not has_function_privilege(
    'service_role', 'public.update_my_profile(text,text)', 'EXECUTE'
  ),
  'Only authenticated clients may update their own profile through the RPC'
);

select extensions.ok(
  (select prosecdef and proconfig @> array['search_path=""']
   from pg_proc where oid = 'public.update_my_profile(text,text)'::regprocedure),
  'Profile update RPC is security-definer with a pinned empty search path'
);

select extensions.ok(
  exists (
    select 1 from pg_index i
    join pg_class index_name on index_name.oid = i.indexrelid
    where i.indrelid = 'public.profiles'::regclass
      and index_name.relname = 'profiles_username_case_insensitive_unique'
      and pg_get_indexdef(i.indexrelid) like '%lower(username)%'
      and i.indisunique
  ),
  'Usernames have a case-insensitive unique database constraint'
);

select extensions.ok(
  position('auth.uid' in pg_get_functiondef(
    'public.update_my_profile(text,text)'::regprocedure
  )) > 0
  and position('^[A-Za-z0-9_]{3,20}$' in pg_get_functiondef(
    'public.update_my_profile(text,text)'::regprocedure
  )) > 0,
  'Profile RPC validates the caller and the existing username format'
);

select extensions.ok(
  position('auth.users' in pg_get_functiondef(
    'public.update_my_profile(text,text)'::regprocedure
  )) > 0
  and position('raw_user_meta_data' in pg_get_functiondef(
    'public.update_my_profile(text,text)'::regprocedure
  )) > 0,
  'Public profile edits update Auth metadata in the same transaction'
);

select * from extensions.finish();
rollback;
