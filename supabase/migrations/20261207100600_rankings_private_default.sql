-- New PotIQ profiles must not appear in public rankings until a player opts in.
-- Existing per-profile choices are left untouched; publication also remains
-- disabled until the Elo policy has been approved and explicitly enabled.

alter table public.profiles
  alter column rankings_visibility set default 'private';

comment on column public.profiles.rankings_visibility is
  'Player-controlled ranking visibility; new profiles default to private.';
