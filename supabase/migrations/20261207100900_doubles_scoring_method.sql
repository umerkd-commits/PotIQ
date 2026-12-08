-- Persist the selected scoring workflow independently of scoring events.
-- This is required to restore an empty Quick match before its first action.

alter table public.matches
  add column scoring_method text not null default 'detailed';

alter table public.matches
  add constraint matches_scoring_method
  check (scoring_method in ('detailed', 'quick'));

comment on column public.matches.scoring_method is
  'Selected scoring workflow. Defaults to detailed for existing matches; Quick remains mode-adapted and is reconstructed from the match event stream.';
