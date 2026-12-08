-- Until the Edge Function rebuilds canonical state and applies a trusted
-- game-mode reducer, no authenticated client may append arbitrary events.
-- Match lifecycle and roster RPCs continue to write their own audit events.
revoke all on function public.append_live_match_event(
  uuid, bigint, uuid, text, jsonb, uuid
) from public, anon, authenticated;
