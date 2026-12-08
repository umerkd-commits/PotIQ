-- Archive rows are personal history only and cannot become ranked results.
create extension if not exists pgtap with schema extensions;

select extensions.plan(6);

select extensions.ok(
  (select relrowsecurity from pg_class
   where oid = 'public.personal_match_archives'::regclass),
  'Personal match archive rows are protected by RLS'
);
select extensions.ok(
  has_table_privilege('authenticated', 'public.personal_match_archives', 'SELECT')
  and not has_table_privilege('authenticated', 'public.personal_match_archives', 'INSERT')
  and not has_table_privilege('authenticated', 'public.personal_match_archives', 'UPDATE')
  and not has_table_privilege('anon', 'public.personal_match_archives', 'SELECT'),
  'Accounts can read their archive but only the RPC can write it'
);
select extensions.ok(
  has_function_privilege(
    'authenticated',
    'public.sync_personal_match_archive(uuid,text,jsonb,bigint)',
    'EXECUTE'
  ) and not has_function_privilege(
    'anon', 'public.sync_personal_match_archive(uuid,text,jsonb,bigint)', 'EXECUTE'
  ),
  'Archive sync requires an authenticated account'
);
select extensions.ok(
  (select prosecdef and proconfig @> array['search_path=""']
   from pg_proc
   where oid = 'public.sync_personal_match_archive(uuid,text,jsonb,bigint)'::regprocedure),
  'Archive synchronization is security-definer with a pinned empty search path'
);
select extensions.ok(
  (select pg_get_constraintdef(oid) like '%record_kind%personal%'
   from pg_constraint
   where conrelid = 'public.personal_match_archives'::regclass
     and conname = 'personal_match_archives_record_kind_check'),
  'Personal archives cannot be labeled as verified competitive results'
);
select extensions.ok(
  position('live_matches' in pg_get_functiondef(
    'public.sync_personal_match_archive(uuid,text,jsonb,bigint)'::regprocedure
  )) = 0,
  'Personal history sync cannot write canonical ranking inputs'
);

select * from extensions.finish();
rollback;
