-- A client must not be able to seed a shared lobby with fabricated scores or
-- balances. Mode-specific server reducers will create an initial projection
-- after an approved roster is ready; until then, only an empty snapshot is
-- accepted.
alter table public.live_matches
  add constraint live_matches_initial_snapshot_empty
  check (initial_snapshot = '{}'::jsonb);
