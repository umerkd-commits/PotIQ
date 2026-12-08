"""Authenticated HTTP smoke for the isolated local live-match Edge Function.

Requires the local Supabase stack and `supabase functions serve --no-verify-jwt`.
Only short-lived test accounts and matches are created; this script removes the
rows it creates in a finally block. It reads only cueiq_mobile/local_env.json.
Credential values and API response bodies are never printed.
"""

from __future__ import annotations

import concurrent.futures
import hashlib
import json
import os
import re
import secrets
import subprocess
import time
import urllib.error
import urllib.request
import uuid
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[2]
LOCAL_ENV = ROOT / "cueiq_mobile" / "local_env.json"
DB_CONTAINER = "supabase_db_CueIQ"
SUPPORTED_MODES = (
    "snooker_standard",
    "snooker_doubles_v1",
    "snooker_doubles_v2",
    "century",
    "team_century",
    "shootout",
)
POINTS_MODE = "points"


class SmokeFailure(RuntimeError):
    pass


def request_json(
    url: str,
    *,
    key: str,
    bearer: str | None = None,
    payload: dict[str, Any] | None = None,
) -> tuple[int, dict[str, Any]]:
    headers = {"apikey": key, "content-type": "application/json"}
    if bearer:
        headers["authorization"] = f"Bearer {bearer}"
    data = None if payload is None else json.dumps(payload).encode()
    req = urllib.request.Request(url, data=data, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=30) as response:
            body = response.read()
            return response.status, json.loads(body or b"{}")
    except urllib.error.HTTPError as error:
        # Preserve only the machine-readable PostgREST/SQLSTATE category for
        # diagnosis; never expose a raw response body or echoed request values.
        try:
            body = json.loads(error.read() or b"{}")
        except (json.JSONDecodeError, UnicodeDecodeError):
            body = {}
        category = body.get("code") if isinstance(body, dict) else None
        message = body.get("error") if isinstance(body, dict) else None
        if not isinstance(message, str):
            message = body.get("message") if isinstance(body, dict) else None
        safe_category = category if isinstance(category, str) and len(category) <= 16 else "unknown"
        safe_label = "other"
        safe_detail = ""
        if isinstance(message, str):
            lowered = message.lower()
            safe_detail = re.sub(r"[\w.+-]+@[\w.-]+\.[A-Za-z]{2,}", "[email]", message)
            safe_detail = re.sub(r"\b[0-9a-f]{8}-[0-9a-f-]{27,}\b", "[id]", safe_detail, flags=re.I)
            safe_detail = re.sub(r"\b[A-Za-z0-9_-]{40,}\b", "[redacted]", safe_detail)
            safe_detail = " ".join(safe_detail.split())[:180]
            fields = re.search(r"fields:\s*([a-z0-9_.$,\[\]-]{1,240})", lowered)
            if fields:
                safe_detail = fields.group(1)
            if "match history failed validation:" in lowered:
                detail = lowered.split("match history failed validation:", 1)[1].strip()
                for needle, label in (
                    ("canonical opening state", "opening_state_mismatch"),
                    ("no canonical opening state", "opening_state_missing"),
                    ("does not match its event history", "event_count_mismatch"),
                    ("event sequence is not contiguous", "invalid_event_sequence"),
                    ("opening events", "invalid_opening_events"),
                    ("invalid event before its start", "invalid_prestart_event"),
                    ("start event is invalid", "invalid_start_event"),
                    ("management event is invalid", "invalid_management_event"),
                    ("invalid scoring event", "invalid_scoring_event"),
                    ("scoring command is invalid", "invalid_scoring_command"),
                    ("scoring audit does not replay", "noncanonical_scoring_audit"),
                    ("no server event time", "missing_server_time"),
                ):
                    if needle in detail:
                        safe_category = label
                        safe_label = label
                        break
            for needle, label in (
                ("invalid invite", "invalid_invite"),
                ("authentication required", "unauthenticated"),
                ("permission denied", "permission_denied"),
                ("does not exist", "missing_function_or_object"),
                ("schema cache", "schema_cache"),
                ("could not find", "missing_function_or_object"),
                ("manager permission", "manager_permission"),
                ("undo reference", "undo_reference_invalid"),
                ("nothing to undo", "undo_not_available"),
                ("undo or correct", "undo_permission"),
                ("already complete", "match_already_complete"),
                ("reference_event_id", "undo_reference_invalid"),
                ("invalid or repeated", "invalid_event_id"),
                ("stale match sequence", "stale_sequence"),
                ("no canonical opening state", "opening_state_missing"),
                ("sequence does not match its event history", "event_count_mismatch"),
                ("event sequence", "invalid_event_sequence"),
                ("opening events", "invalid_opening_events"),
                ("scoring audit", "noncanonical_scoring_audit"),
                ("stored scoring command", "invalid_scoring_command"),
                ("invalid scoring event", "invalid_scoring_event"),
                ("match start event", "missing_start_event"),
                ("match start", "invalid_start_event"),
                ("management event", "invalid_management_event"),
                ("canonical opening state", "opening_state_mismatch"),
                ("scoring event", "invalid_scoring_event"),
                ("event history", "invalid_event_history"),
                ("valid profile", "missing_profile"),
                ("resolve the approved", "missing_profile"),
                ("settings", "invalid_settings"),
                ("bestof", "invalid_settings"),
                ("frame target", "invalid_settings"),
                ("approved roster", "approval_roster"),
                ("player ids", "approval_roster"),
                ("registered player", "approval_roster"),
                ("manager", "manager_authorization"),
                ("rpc", "rpc_validation"),
            ):
                if needle in lowered:
                    safe_category = label
                    safe_label = label
                    break
        return error.code, {
            "code": safe_category,
            "category": safe_label,
            "detail": safe_detail,
        }


def require(condition: bool, message: str) -> None:
    if not condition:
        raise SmokeFailure(message)


def call_function(
    base: str, key: str, session: str, payload: dict[str, Any]
) -> tuple[int, dict[str, Any]]:
    return request_json(
        f"{base}/functions/v1/live_match",
        key=key,
        bearer=session,
        payload=payload,
    )


def cleanup(user_ids: list[str]) -> None:
    uuid_pattern = re.compile(r"^[0-9a-f-]{36}$", re.I)
    if not all(uuid_pattern.fullmatch(value) for value in user_ids):
        raise SmokeFailure("Cleanup refused an invalid generated identifier.")
    user_values = ",".join(f"'{value}'" for value in user_ids)
    sql = "\n".join(
        [
            "begin;",
            f"delete from public.live_matches where created_by in ({user_values});"
            if user_ids
            else "select 1;",
            f"delete from auth.users where id in ({user_values});"
            if user_ids
            else "select 1;",
            "commit;",
        ]
    )
    result = subprocess.run(
        [
            "docker", "exec", "-i", DB_CONTAINER, "psql", "-U", "postgres",
            "-d", "postgres", "-v", "ON_ERROR_STOP=1", "-f", "-",
        ],
        input=sql,
        text=True,
        capture_output=True,
    )
    if result.returncode:
        first_error = next(
            (line.strip() for line in result.stderr.splitlines() if line.strip()),
            "database command failed",
        )
        raise SmokeFailure(
            f"Local test-row cleanup failed (psql exit {result.returncode}): {first_error}"
        )


def seed_local_entitlement_fixtures(users: list[dict[str, str]]) -> None:
    """Give only server-created local test identities simulated Premium rows."""
    values: list[str] = []
    for index, user in enumerate(users[:-1]):
        user_id = str(uuid.UUID(user["id"]))
        suffix = uuid.UUID(user_id).hex
        values.append(
            "(" + ",".join((
                f"'{user_id}'",
                "'google'",
                "'monthly'",
                "'local-smoke-monthly'",
                f"'local-smoke-txn-{suffix}'",
                f"'local-smoke-original-{suffix}'",
                "'active'",
                "now()",
                "now() + interval '1 day'",
            )) + ")"
        )
    if not values:
        raise SmokeFailure("No local test identities were available for entitlement fixtures.")
    sql = """
      insert into public.premium_subscription_entitlements (
        user_id, store, plan_key, product_id, store_transaction_id,
        original_transaction_id, state, verified_at, expires_at
      ) values
    """ + ",\n".join(values) + ";\n"
    result = subprocess.run(
        [
            "docker", "exec", "-i", DB_CONTAINER, "psql", "-U", "postgres",
            "-d", "postgres", "-v", "ON_ERROR_STOP=1", "-f", "-",
        ],
        input=sql,
        text=True,
        capture_output=True,
    )
    if result.returncode:
        raise SmokeFailure(
            f"Local-only Premium fixture seed failed (psql exit {result.returncode})."
        )


def reset_generated_join_attempts(users: list[dict[str, str]]) -> None:
    """Isolate local smoke scenarios from each other's per-account throttle."""
    user_ids = [str(uuid.UUID(user["id"])) for user in users]
    if not user_ids:
        raise SmokeFailure("Join-throttle reset requires generated test users.")
    ids_sql = ",".join(f"'{user_id}'" for user_id in user_ids)
    result = subprocess.run(
        [
            "docker", "exec", "-i", DB_CONTAINER, "psql", "-U", "postgres",
            "-d", "postgres", "-v", "ON_ERROR_STOP=1", "-f", "-",
        ],
        input=(
            "delete from public.live_match_join_attempts "
            f"where user_id in ({ids_sql});\n"
        ),
        text=True,
        capture_output=True,
    )
    if result.returncode:
        raise SmokeFailure(
            f"Local-only join-throttle fixture reset failed (psql exit {result.returncode})."
        )


def smoke_free_tier_denials(
    base: str, anon_key: str, users: list[dict[str, str]]
) -> None:
    """Verify an unentitled local test account cannot bypass Free-tier UI."""
    free = users[-1]
    status, entitlement = request_json(
        f"{base}/rest/v1/rpc/my_premium_entitlement",
        key=anon_key,
        bearer=free["token"],
        payload={},
    )
    require(
        status == 200 and entitlement.get("state") == "none"
        and entitlement.get("active") is False,
        "Backend did not report the test account as Free without a verified entitlement.",
    )

    # Basic Standard and Doubles QR multiplayer are Free-tier features. Cover
    # Free-hosted, Free-joining, and mixed Free/Premium player rosters through
    # the real authenticated Edge Function path.
    free_and_premium = [free, users[0]]
    create_lobby(
        base, anon_key, free_and_premium, "snooker_standard", [0, 1]
    )
    premium_and_free = [users[0], free]
    create_lobby(
        base, anon_key, premium_and_free, "snooker_standard", [0, 1]
    )
    mixed_doubles = [users[0], users[1], users[2], free]
    create_lobby(
        base, anon_key, mixed_doubles, "snooker_doubles_v1", [0, 1, 2, 3]
    )
    create_lobby(
        base, anon_key, mixed_doubles, "snooker_doubles_v2", [0, 1, 2, 3]
    )

    premium_only_settings = {
        "targetMode": "common",
        "commonTarget": 100,
        "redInPlay": True,
    }
    create_status, create_result = call_function(
        base,
        anon_key,
        free["token"],
        {
            "action": "create",
            "game_mode": "century",
            "settings": premium_only_settings,
        },
    )
    require(
        create_status == 403,
        "Free Premium-only create did not fail closed "
        f"(HTTP {create_status}, code={create_result.get('code', 'unknown')}).",
    )

    century_match_id, century_token = create_lobby(
        base, anon_key, users, "century", [0, 1]
    )
    join_status, join_result = call_function(
        base,
        anon_key,
        free["token"],
        {"action": "join", "join_token": century_token},
    )
    require(
        join_status == 403,
        "Free Premium-only join did not fail closed "
        f"(HTTP {join_status}, code={join_result.get('code', 'unknown')}).",
    )
    _ = century_match_id

    search_status, search_result = request_json(
        f"{base}/rest/v1/rpc/search_players",
        key=anon_key,
        bearer=free["token"],
        payload={"search_term": "local"},
    )
    require(
        search_status == 403 and search_result.get("code") == "42501",
        "Free account bypassed Premium player discovery through the backend RPC.",
    )

    friend_status, friend_result = request_json(
        f"{base}/rest/v1/rpc/send_friend_request",
        key=anon_key,
        bearer=free["token"],
        payload={"target_user": users[0]["id"]},
    )
    require(
        friend_status == 403 and friend_result.get("code") == "42501",
        "Free account bypassed the Premium friend request backend gate.",
    )

    privacy_status, _ = request_json(
        f"{base}/rest/v1/rpc/update_my_visibility",
        key=anon_key,
        bearer=free["token"],
        payload={
            "results": "private",
            "statistics": "private",
            "rankings": "private",
            "profile": "private",
            "activity": "private",
        },
    )
    require(
        privacy_status in (200, 204),
        "Free account lost access to its own essential privacy settings.",
    )

    block_status, _ = request_json(
        f"{base}/rest/v1/rpc/block_player",
        key=anon_key,
        bearer=free["token"],
        payload={"target_user": users[0]["id"]},
    )
    require(block_status in (200, 204), "Free account could not block another player.")
    list_status, blocked = request_json(
        f"{base}/rest/v1/rpc/list_blocked_players",
        key=anon_key,
        bearer=free["token"],
        payload={},
    )
    require(
        list_status == 200 and len(blocked) == 1,
        "Free account could not access its own safety block list.",
    )
    unblock_status, _ = request_json(
        f"{base}/rest/v1/rpc/unblock_player",
        key=anon_key,
        bearer=free["token"],
        payload={"target_user": users[0]["id"]},
    )
    require(unblock_status in (200, 204), "Free account could not unblock a player.")


def settings_for(mode: str, player_ids: list[str]) -> tuple[dict[str, Any], dict[str, Any]]:
    if mode in {"snooker_standard", "snooker_doubles_v1", "snooker_doubles_v2"}:
        return {"bestOf": 1}, {}
    if mode == "century":
        return {
            "targetMode": "common",
            "commonTarget": 50,
            "redInPlay": True,
        }, {}
    if mode == "team_century":
        assignments = {
            player_id: ("a" if index % 2 == 0 else "b")
            for index, player_id in enumerate(player_ids)
        }
        return {
            "target": 10,
            "redInPlay": True,
            "teamAName": "Local Team A",
            "teamBName": "Local Team B",
        }, {"teamByPlayer": assignments}
    if mode == "shootout":
        return {"bestOf": 1, "durationMinutes": None}, {}
    if mode == POINTS_MODE:
        return {
            "plannedFrames": 2,
            "currency": "AED",
            "pointValueMinor": 100,
            "tPerPlayer": 1,
        }, {}
    raise SmokeFailure(f"Unknown test mode: {mode}")


def first_command(mode: str) -> dict[str, Any]:
    pot = {
        "type": "pot",
        "ball": "red",
        "alsoPottedBallOn": False,
        "isFluke": False,
    }
    if mode in {"snooker_standard", "snooker_doubles_v1", "snooker_doubles_v2"}:
        return pot
    if mode == "century":
        return {"type": "pot", "ball": "red"}
    if mode == "team_century":
        return {"type": "miss"}
    if mode == "shootout":
        return {"type": "shot", "action": pot}
    if mode == POINTS_MODE:
        return {"type": "shot", "command": {"type": "pot", "ball": "red"}}
    raise SmokeFailure(f"Unknown test mode: {mode}")


def create_lobby(
    base: str,
    anon_key: str,
    users: list[dict[str, str]],
    mode: str,
    player_indices: list[int],
    *,
    viewer_indices: list[int] | None = None,
    scorer_indices: list[int] | None = None,
) -> tuple[str, str]:
    player_ids = [users[index]["id"] for index in player_indices]
    settings, start_settings = settings_for(mode, player_ids)
    status, created = call_function(
        base,
        anon_key,
        users[0]["token"],
        {"action": "create", "game_mode": mode, "settings": settings},
    )
    require(status in (200, 201), f"{mode} lobby create failed (HTTP {status}).")
    match_id, token = created.get("match_id"), created.get("join_token")
    require(isinstance(match_id, str) and isinstance(token, str), "Invite response was incomplete.")
    require(bool(re.fullmatch(r"[a-f0-9]{64}", token)), "Invite token shape is invalid.")

    scorer_set = set(scorer_indices or [])
    roles = {
        index: "scorer" if index in scorer_set else "participant"
        for index in player_indices
        if index != 0
    }
    roles.update({index: "viewer" for index in (viewer_indices or [])})
    all_joiners = sorted(roles)
    for index in all_joiners:
        status, joined = call_function(
            base,
            anon_key,
            users[index]["token"],
            {"action": "join", "join_token": token},
        )
        if status != 200:
            # Safe local-only cross-check distinguishes an Edge adapter issue
            # from a missing/invalid database RPC without logging invite data.
            digest = hashlib.sha256(token.encode()).hexdigest()
            direct_status, direct = request_json(
                f"{base}/rest/v1/rpc/join_live_match",
                key=anon_key,
                bearer=users[index]["token"],
                payload={"p_token_digest": digest, "p_backup_digest": None},
            )
            match_uuid = match_id if re.fullmatch(r"[0-9a-f-]{36}", match_id) else ""
            query = (
                "select m.game_mode || '|' || count(p.id)::text || '|' || "
                "public.live_match_capacity(m.game_mode)::text "
                "from public.live_matches m left join public.live_match_participants p "
                "on p.match_id=m.id and p.approval_status in ('pending','approved') "
                f"where m.id='{match_uuid}' group by m.game_mode;"
            )
            counts = subprocess.run(
                ["docker", "exec", DB_CONTAINER, "psql", "-U", "postgres", "-d", "postgres", "-Atc", query],
                capture_output=True,
                text=True,
                check=False,
            )
            # Output is limited to the mode name and integer count/capacity.
            safe_counts = counts.stdout.strip() if counts.returncode == 0 else "inspection_unavailable"
            raise SmokeFailure(
                f"{mode} Edge QR join failed (HTTP {status}); authenticated local RPC "
                f"cross-check HTTP {direct_status}, SQLSTATE={direct.get('code', 'unknown')}, "
                f"approval={direct.get('approval_status', 'none')}; mode/count/capacity={safe_counts}."
            )
        require(
            status == 200 and joined.get("approval_status") == "pending",
            f"{mode} QR-token join failed (HTTP {status}, category={joined.get('code', 'none')}, approval={joined.get('approval_status')}).",
        )
        status, _ = call_function(
            base,
            anon_key,
            users[0]["token"],
            {
                "action": "approve_join",
                "match_id": match_id,
                "user_id": users[index]["id"],
                "approve": True,
                "role": roles[index],
                "idempotency_key": str(uuid.uuid4()),
            },
        )
        require(status == 200, f"{mode} {roles[index]} approval failed (HTTP {status}).")

    status, start_result = call_function(
        base,
        anon_key,
        users[0]["token"],
        {"action": "start", "match_id": match_id, "start_settings": start_settings},
    )
    require(
        status == 200,
        f"{mode} strict roster/settings failed to start (HTTP {status}, category={start_result.get('category', 'unknown')}).",
    )
    return match_id, token


def read_match(base: str, anon_key: str, session: str, match_id: str) -> dict[str, Any]:
    status, result = call_function(
        base, anon_key, session, {"action": "read", "match_id": match_id}
    )
    replay_diagnostic = ""
    if status != 200:
        match_status, match_rows = request_json(
            f"{base}/rest/v1/live_matches?id=eq.{match_id}&select=game_mode,status,sequence_no,initial_snapshot",
            key=anon_key,
            bearer=session,
        )
        event_status, event_rows = request_json(
            f"{base}/rest/v1/live_match_events?match_id=eq.{match_id}&select=sequence_no,event_type,payload&order=sequence_no.asc",
            key=anon_key,
            bearer=session,
        )
        if match_status == 200 and event_status == 200 and match_rows and isinstance(event_rows, list):
            match_row = match_rows[0]
            started = next((row for row in event_rows if row.get("event_type") == "match_started"), {})
            expected_hash = hashlib.sha256(
                json.dumps(match_row.get("initial_snapshot"), sort_keys=True, separators=(",", ":")).encode()
            ).hexdigest()
            payload = started.get("payload") or {}
            contiguous = [row.get("sequence_no") for row in event_rows] == list(range(1, len(event_rows) + 1))
            replay_diagnostic = (
                f"; mode={match_row.get('game_mode')}, status={match_row.get('status')}, "
                f"sequence={match_row.get('sequence_no')}, events={len(event_rows)}, "
                f"event_types={[row.get('event_type') for row in event_rows]}, "
                f"contiguous={contiguous}, opening_hash_matches={payload.get('snapshot_sha256') == expected_hash}"
            )
    require(
        status == 200,
        f"Match read/replay failed (HTTP {status}, category={result.get('category', 'unknown')}, "
        f"fields={result.get('detail') or 'unknown'}){replay_diagnostic}.",
    )
    require(isinstance(result.get("state"), dict), "Canonical replay returned no state.")
    events = result.get("events")
    require(isinstance(events, list), "Match read returned no event history.")
    sequences = [event.get("sequence_no") for event in events]
    require(sequences == list(range(1, len(events) + 1)), "Event history is not contiguous.")
    return result


def append(
    base: str,
    anon_key: str,
    session: str,
    match_id: str,
    sequence: int,
    command: dict[str, Any],
    *,
    key: str | None = None,
) -> tuple[int, dict[str, Any], str]:
    event_key = key or str(uuid.uuid4())
    status, result = call_function(
        base,
        anon_key,
        session,
        {
            "action": "append_event",
            "match_id": match_id,
            "expected_sequence": sequence,
            "idempotency_key": event_key,
            "command": command,
        },
    )
    return status, result, event_key


def smoke_mode(
    base: str,
    anon_key: str,
    users: list[dict[str, str]],
    mode: str,
) -> str:
    player_indices = [0, 1, 2, 3] if mode in {"snooker_doubles_v1", "snooker_doubles_v2", "team_century"} else [0, 1]
    viewer_index = 12 if mode == POINTS_MODE else 4
    match_id, _ = create_lobby(
        base,
        anon_key,
        users,
        mode,
        player_indices,
        scorer_indices=[1] if mode in {
            "snooker_doubles_v1",
            "snooker_doubles_v2",
            "team_century",
            POINTS_MODE,
        } else [],
        # Viewers are excluded from the player-seat capacity. Points uses a
        # Premium test identity outside its 12 active player slots.
        viewer_indices=[viewer_index],
    )
    manager = users[0]["token"]
    before = read_match(base, anon_key, manager, match_id)
    start_sequence = before["match"]["sequence_no"]
    participant_index = 2 if len(player_indices) >= 3 else 1

    # Participant and view-only accounts cannot append; manager can.
    participant_denied, _, _ = append(
        base, anon_key, users[participant_index]["token"], match_id, start_sequence,
        first_command(mode),
    )
    require(participant_denied == 403, f"{mode} participant unexpectedly scored.")
    viewer_denied, _, _ = append(
        base, anon_key, users[viewer_index]["token"], match_id, start_sequence,
        first_command(mode),
    )
    require(viewer_denied == 403, f"{mode} viewer unexpectedly scored.")
    outsider_denied, _, _ = append(
        base, anon_key, users[13]["token"], match_id, start_sequence,
        first_command(mode),
    )
    require(outsider_denied in (403, 404), f"{mode} outsider unexpectedly scored.")

    # User 1 received scorer permission during lobby approval. Live player
    # slots/roles are intentionally frozen after start.
    command = first_command(mode)
    status, result, event_key = append(
        base, anon_key, manager, match_id, start_sequence, command
    )
    require(
        status == 200 and result.get("duplicate") is not True,
        f"{mode} first scoring append failed (HTTP {status}, category={result.get('category', 'other')}, fields={result.get('detail') or 'unknown'}).",
    )
    first_sequence = result.get("sequence_no")
    event_id = result.get("event_id")
    require(isinstance(first_sequence, int) and isinstance(event_id, str), f"{mode} append omitted event identity/sequence.")

    retry_status, retry, _ = append(
        base, anon_key, manager, match_id, start_sequence, command, key=event_key
    )
    require(
        retry_status == 200 and retry.get("duplicate") is True and retry.get("event_id") == event_id,
        f"{mode} idempotent retry did not return the committed event "
        f"(HTTP {retry_status}, category={retry.get('category', 'other')}, "
        f"fields={retry.get('detail') or 'unknown'}, duplicate={retry.get('duplicate') is True}, "
        f"same_event={retry.get('event_id') == event_id}).",
    )
    replayed = read_match(base, anon_key, users[1]["token"], match_id)
    require(
        replayed["match"]["sequence_no"] == first_sequence
        and any(event.get("id") == event_id for event in replayed["events"]),
        f"{mode} canonical history omitted the scoring event.",
    )

    undo_status, undo_result, _ = append(
        base,
        anon_key,
        manager,
        match_id,
        first_sequence,
        {"type": "undo"},
    )
    require(
        undo_status == 200,
        f"{mode} undo append failed (HTTP {undo_status}, category={undo_result.get('category', 'other')}, fields={undo_result.get('detail') or 'unknown'}).",
    )
    undone = read_match(base, anon_key, manager, match_id)
    require(
        any(event.get("id") == event_id for event in undone["events"])
        and len(undone["events"]) == undo_result.get("sequence_no"),
        f"{mode} undo did not preserve both original and undo history.",
    )

    end_status, _ = call_function(
        base, anon_key, manager,
        {"action": "end", "match_id": match_id},
    )
    require(end_status == 200, f"{mode} manager could not complete match.")
    completed = read_match(base, anon_key, users[1]["token"], match_id)
    require(
        completed["match"]["status"] == "completed",
        f"{mode} completed history was not retained.",
    )
    return match_id


def smoke_concurrency_and_handover(
    base: str, anon_key: str, users: list[dict[str, str]]
) -> None:
    match_id, _ = create_lobby(
        base,
        anon_key,
        users,
        "snooker_doubles_v1",
        [0, 1, 2, 3],
        scorer_indices=[1, 2],
    )
    manager, scorer = users[0], users[1]
    before = read_match(base, anon_key, manager["token"], match_id)
    status, red, _ = append(
        base, anon_key, manager["token"], match_id,
        before["match"]["sequence_no"],
        {"type": "pot", "ball": "red", "alsoPottedBallOn": False, "isFluke": False},
    )
    require(status == 200, "Could not seed concurrent append test.")
    sequence = red.get("sequence_no")
    command = {"type": "pot", "ball": "black", "alsoPottedBallOn": False, "isFluke": False}

    def concurrent_append(user: dict[str, str]) -> tuple[int, dict[str, Any]]:
        status, result, _ = append(
            base, anon_key, user["token"], match_id, sequence, command
        )
        return status, result

    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        results = list(pool.map(concurrent_append, (manager, scorer)))
    require(
        sum(status == 200 for status, _ in results) == 1
        and sum(status == 409 for status, _ in results) == 1,
        f"Concurrent same-sequence scoring did not serialize to one commit and one stale rejection "
        f"(HTTP statuses={[status for status, _ in results]}, categories={[result.get('category', 'other') for _, result in results]}).",
    )
    head = read_match(base, anon_key, manager["token"], match_id)
    expected = head["match"]["sequence_no"]
    undo_status, _, _ = append(
        base, anon_key, manager["token"], match_id, expected, {"type": "undo"}
    )
    require(undo_status == 200, "Manager undo after stale-action race failed.")

    sql = (
        "update public.live_matches set manager_heartbeat_at = "
        f"now() - interval '31 seconds' where id = '{match_id}';"
    )
    stale = subprocess.run(
        ["docker", "exec", "-i", DB_CONTAINER, "psql", "-U", "postgres", "-d", "postgres", "-v", "ON_ERROR_STOP=1", "-c", sql],
        capture_output=True,
        text=True,
    )
    require(stale.returncode == 0, "Could not prepare local stale-manager handover.")

    def heartbeat(user: dict[str, str]) -> tuple[int, dict[str, Any]]:
        return call_function(
            base, anon_key, user["token"], {"action": "heartbeat", "match_id": match_id}
        )

    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        responses = list(pool.map(heartbeat, (scorer, users[2])))
    require(all(status == 200 for status, _ in responses), "Authorized scorer heartbeat/handover failed.")
    managers = {response.get("manager_id") for _, response in responses}
    require(
        len(managers) == 1 and next(iter(managers)) in {scorer["id"], users[2]["id"]},
        "Concurrent heartbeat did not elect one authorized scorer manager.",
    )
    elected = scorer if managers == {scorer["id"]} else users[2]
    completed_status, _ = call_function(
        base, anon_key, elected["token"], {"action": "end", "match_id": match_id}
    )
    require(completed_status == 200, "Elected manager could not complete match.")
    history = read_match(base, anon_key, manager["token"], match_id)
    require(history["match"]["status"] == "completed", "History failed after manager handover.")


def smoke_flutter_realtime(
    base: str, anon_key: str, users: list[dict[str, str]]
) -> None:
    """Run the actual Flutter/Supabase Realtime client between two users."""
    flutter = os.environ.get("FLUTTER_EXECUTABLE", "flutter")
    child_env = os.environ.copy()
    child_env.update({
        "POTIQ_LOCAL_REALTIME_E2E": "1",
        "POTIQ_LOCAL_SUPABASE_URL": base,
        "POTIQ_LOCAL_SUPABASE_ANON_KEY": anon_key,
        "POTIQ_LOCAL_MANAGER_EMAIL": users[0]["email"],
        "POTIQ_LOCAL_MANAGER_PASSWORD": users[0]["password"],
        "POTIQ_LOCAL_OBSERVER_EMAIL": users[1]["email"],
        "POTIQ_LOCAL_OBSERVER_PASSWORD": users[1]["password"],
    })
    result = subprocess.run(
        [flutter, "test", "test/local_live_match_realtime_test.dart"],
        cwd=ROOT / "cueiq_mobile",
        env=child_env,
        capture_output=True,
        text=True,
        timeout=150,
    )
    # Flutter test output can contain server diagnostics, so report only its
    # exit status rather than forwarding captured output or credentials.
    require(
        result.returncode == 0,
        f"Authenticated Flutter Realtime E2E failed (exit {result.returncode}).",
    )


def smoke_shootout_clock_and_reconnect(
    base: str, anon_key: str, users: list[dict[str, str]]
) -> None:
    """Wait only for the server-created shot deadline, then tick via HTTP."""
    match_id, _ = create_lobby(
        base,
        anon_key,
        users,
        "shootout",
        [0, 1],
        scorer_indices=[1],
    )
    manager_read = read_match(base, anon_key, users[0]["token"], match_id)
    started_state = manager_read["state"]
    shot_started = started_state.get("shotStartedAtMs")
    sequence = manager_read["match"].get("sequence_no")
    require(
        isinstance(shot_started, int) and isinstance(sequence, int),
        "Shootout opening state omitted its server-owned shot clock.",
    )
    require(
        started_state.get("transitionUntilMs") is None,
        "Shootout unexpectedly began in a player transition.",
    )

    deadline_ms = shot_started + 15_000
    # Local Python and the loopback Edge share the host clock. Sleep only the
    # remaining time to the known deadline, plus a small scheduling margin.
    remaining = max(0.0, (deadline_ms - time.time() * 1000 + 250) / 1000)
    require(remaining <= 17.0, "Shootout server clock differs from the local test clock.")
    if remaining:
        time.sleep(remaining)

    tick_key = str(uuid.uuid4())
    tick_status = 0
    tick_result: dict[str, Any] = {}
    # The server remains authoritative. A slightly early local wake-up may
    # receive a reducer rejection, so retry the same idempotent tick briefly.
    for attempt in range(8):
        tick_status, tick_result, _ = append(
            base,
            anon_key,
            users[0]["token"],
            match_id,
            sequence,
            {"type": "tick"},
            key=tick_key,
        )
        if tick_status == 200:
            break
        if tick_status != 400:
            break
        time.sleep(0.15)
    require(
        tick_status == 200,
        f"Server-driven Shootout timeout tick failed (HTTP {tick_status}, category={tick_result.get('category', 'other')}).",
    )
    timeout_event = tick_result.get("audit")
    require(
        isinstance(timeout_event, dict)
        and timeout_event.get("type") == "timeout"
        and timeout_event.get("details", {}).get("points") == 0,
        "Shootout tick did not persist the zero-point timeout event.",
    )
    require(
        timeout_event.get("atMs") == deadline_ms,
        "Shootout timeout event did not use the exact server-derived deadline.",
    )

    # Simulate a second authorized device reconnecting by reading the same
    # canonical stream with the other scorer's independent auth session.
    scorer_read = read_match(base, anon_key, users[1]["token"], match_id)
    synced = scorer_read["state"]
    require(
        scorer_read["match"]["sequence_no"] == tick_result.get("sequence_no")
        and synced.get("events", [])[-1].get("id") == timeout_event.get("id")
        and synced.get("events", [])[-1].get("type") == "timeout",
        "Second scorer did not observe the committed timeout after reconnect/read.",
    )
    require(
        synced.get("shotStartedAtMs") is None
        and synced.get("transitionUntilMs") == deadline_ms + 3_000,
        "Reconnected Shootout state did not synchronize the timeout transition deadline.",
    )
    require(
        synced.get("snooker", {}).get("frame", {}).get("strikerSlot")
        != started_state.get("snooker", {}).get("frame", {}).get("strikerSlot"),
        "Shootout timeout did not advance the canonical striker.",
    )
    log_audit = scorer_read["events"][-1].get("payload", {}).get("audit", {})
    require(
        log_audit.get("id") == timeout_event.get("id")
        and log_audit.get("type") == "timeout",
        "Persisted Shootout event history omitted the timeout audit.",
    )


def smoke_points_full_frame(
    base: str, anon_key: str, users: list[dict[str, str]]
) -> tuple[str | None, str]:
    """Exercise Points only if the HTTP append route has been security-enabled."""
    match_id, join_token = create_lobby(
        base, anon_key, users, POINTS_MODE, list(range(12)), viewer_indices=[12]
    )
    before = read_match(base, anon_key, users[0]["token"], match_id)
    participant_rows = before.get("participants", [])
    require(
        len([row for row in participant_rows if row.get("role") != "viewer"]) == 12
        and any(row.get("role") == "viewer" for row in participant_rows),
        "Points match did not start with 12 players and a separate view-only participant.",
    )
    viewer_status, _, _ = append(
        base, anon_key, users[12]["token"], match_id,
        before["match"]["sequence_no"], first_command(POINTS_MODE),
    )
    require(viewer_status == 403, "Points view-only participant unexpectedly scored.")
    initial_turn_order = before["state"].get("turnOrder")
    require(
        isinstance(initial_turn_order, list) and len(initial_turn_order) == 12
        and all(isinstance(player_id, str) for player_id in initial_turn_order),
        "Points match did not persist one shared randomized opening order.",
    )
    opening_player_id = initial_turn_order[0]
    first_status, first, first_key = append(
        base, anon_key, users[0]["token"], match_id,
        before["match"]["sequence_no"], first_command(POINTS_MODE),
    )
    if first_status == 503:
        return match_id, "skipped: Points authenticated append remains disabled by the Edge Function"
    require(first_status == 200, f"Points initial scoring append failed (HTTP {first_status}).")
    first_retry_status, first_retry, _ = append(
        base, anon_key, users[0]["token"], match_id,
        before["match"]["sequence_no"], first_command(POINTS_MODE), key=first_key,
    )
    require(
        first_retry_status == 200 and first_retry.get("duplicate") is True,
        "Points idempotent retry failed.",
    )

    # Pending requests do not consume active player slots. The manager can
    # leave this request pending until a complete frame releases a seat.
    status, joined = call_function(
        base, anon_key, users[13]["token"],
        {"action": "join", "join_token": join_token},
    )
    require(
        status == 200 and joined.get("approval_status") == "pending",
        f"Late Points player request could not queue while the roster was full (HTTP {status}).",
    )

    sequence = int(first.get("sequence_no", 0))

    def points_action(command: dict[str, Any]) -> dict[str, Any]:
        nonlocal sequence
        status, result, _ = append(
            base, anon_key, users[0]["token"], match_id, sequence, command
        )
        require(
            status == 200,
            f"Points scoring/ledger action failed (HTTP {status}, category={result.get('category', 'other')}, "
            f"detail={result.get('detail') or 'unknown'}, sequence={sequence}, "
            f"action={command.get('type', 'unknown')}/{(command.get('command') or {}).get('type', 'none')}).",
        )
        returned_sequence = result.get("sequence_no")
        require(isinstance(returned_sequence, int), "Points append omitted sequence number.")
        sequence = returned_sequence
        return result

    # Have one player clear exactly 147: fifteen red/black pairs, then the
    # yellow-to-black clearance. Each click remains a separate canonical shot.
    def clear_full_break(*, opening_red_already_potted: bool = False) -> None:
        if opening_red_already_potted:
            points_action({"type": "shot", "command": {"type": "pot", "ball": "black"}})
            reds_to_pot = 14
        else:
            reds_to_pot = 15
        for _ in range(reds_to_pot):
            points_action({"type": "shot", "command": {"type": "pot", "ball": "red"}})
            points_action({"type": "shot", "command": {"type": "pot", "ball": "black"}})
        for ball in ("yellow", "green", "brown", "blue", "pink", "black"):
            points_action({"type": "shot", "command": {"type": "pot", "ball": ball}})

    clear_full_break(opening_red_already_potted=True)
    frame_one = read_match(base, anon_key, users[0]["token"], match_id)
    ledger = frame_one["state"].get("ledger", {})
    require(ledger.get("frameBoundary") is True, "147-point break did not settle frame 1.")
    history = ledger.get("history", [])
    require(
        len(history) == 1 and history[0].get("pointValueMinor") == 100
        and history[0].get("tPerPlayer") == 1
        and history[0].get("scores", {}).get(opening_player_id) == 147,
        "Frame 1 score or historical rates were not preserved.",
    )
    require(
        ledger.get("tBalance") == 12,
        "Frame 1 T contribution did not equal 12 players times the historical rate.",
    )

    # Lock in next-frame rates, settle a departing player at the full stored
    # balance, and approve the pending replacement through the atomic path.
    points_action({"type": "change_rates", "pointValueMinor": 200, "tPerPlayer": 2})
    depart_key = str(uuid.uuid4())
    status, departure_result = call_function(
        base, anon_key, users[0]["token"],
        {
            "action": "set_role", "match_id": match_id,
            "user_id": users[11]["id"], "role": "viewer",
            "idempotency_key": depart_key,
        },
    )
    require(status == 200, "Atomic Points departure failed at the frame boundary.")
    # Approve the queued player atomically after departure frees one active slot.
    join_key = str(uuid.uuid4())
    status, join_result = call_function(
        base, anon_key, users[0]["token"],
        {
            "action": "approve_join", "match_id": match_id,
            "user_id": users[13]["id"], "approve": True,
            "role": "participant", "idempotency_key": join_key,
        },
    )
    require(
        status == 200,
        f"Atomic Points boundary join failed (HTTP {status}, category={join_result.get('category', 'other')}, "
        f"detail={join_result.get('detail') or 'unknown'}).",
    )
    after_roster = read_match(base, anon_key, users[0]["token"], match_id)
    sequence = after_roster["match"]["sequence_no"]
    ledger = after_roster["state"]["ledger"]
    departed = next(player for player in ledger["players"] if player["id"] == users[11]["id"])
    late = next(player for player in ledger["players"] if player["id"] == users[13]["id"])
    require(
        len([player for player in ledger["players"] if player["active"]]) == 12
        and departed["active"] is False and departed["balance"] == 0
        and late["active"] is True and late["balance"] == 0,
        "Points boundary roster settlement did not preserve active count/balances.",
    )
    require(
        ledger["departures"][-1]["playerId"] == users[11]["id"]
        and ledger["departures"][-1]["pointsSettled"] != 0,
        "Departing Points player settlement was not recorded in full.",
    )
    require(
        after_roster["participants"][-1]["user_id"] == users[13]["id"],
        "Late Points participant is missing from the approved roster.",
    )

    points_action({"type": "start_next_frame"})
    clear_full_break()
    points_action({"type": "end_match", "clubBillMinorUnits": 10000})
    final = read_match(base, anon_key, users[0]["token"], match_id)
    final_state = final["state"]
    ledger = final_state["ledger"]
    require(
        final["match"]["status"] == "completed"
        and ledger["matchEnded"] is True and len(ledger["history"]) == 2,
        "Completed Points match did not retain two settled frame histories.",
    )
    require(
        [frame["pointValueMinor"] for frame in ledger["history"]] == [100, 200]
        and [frame["tPerPlayer"] for frame in ledger["history"]] == [1, 2]
        and [frame["currency"] for frame in ledger["history"]] == ["AED", "AED"],
        "Points historical frame rates/currency were not retained.",
    )
    require(
        all(147 in frame.get("scores", {}).values() for frame in ledger["history"]),
        "A 147-point frame score was not preserved in each frame history.",
    )
    require(
        ledger["tBalance"] == 36,
        "T did not preserve 12×1 and 12×2 contributions across both frames.",
    )
    allocation = final_state.get("clubBillAllocation")
    require(
        final_state.get("clubBillMinorUnits") == 10000
        and final_state.get("clubBillCurrency") == "AED"
        and isinstance(allocation, dict)
        and allocation.get("billMinorUnits") == 10000
        and allocation.get("currencyCode") == "AED",
        "Final actual bill or its currency was not saved in canonical match state.",
    )
    require(
        isinstance(allocation, dict),
        "Final bill omitted its canonical allocation.",
    )
    active_player_ids = {
        player["id"] for player in ledger["players"] if player["active"]
    }
    historical_money_by_player: dict[str, int] = {
        player_id: 0 for player_id in active_player_ids
    }
    for frame in ledger["history"]:
        for player_id, amount in frame.get("moneyDifferencesMinor", {}).items():
            if player_id in active_player_ids:
                historical_money_by_player[player_id] += amount
    negative_pool = sum(
        -amount for amount in historical_money_by_player.values() if amount < 0
    )
    expected_discount = max(0, negative_pool - 10000)
    expected_shortfall = max(0, 10000 - negative_pool)
    amount_due = allocation.get("amountDueByPlayer", {})
    require(
        allocation.get("creditsApplied") == 0
        and allocation.get("totalDeficits") == negative_pool
        and allocation.get("totalDiscount") == expected_discount
        and allocation.get("totalShortfall") == expected_shortfall
        and sum(amount_due.values()) + expected_shortfall == 10000
        and all(amount >= 0 for amount in amount_due.values()),
        "Final bill did not value historical frame differences, exclude T and departed players, "
        "and reconcile the eligible negative pool without charging positive balances.",
    )
    final_audit = final["events"][-1].get("payload", {}).get("audit", {})
    require(
        final_audit.get("type") == "match_ended"
        and final_audit.get("details", {}).get("clubBillAllocation") == allocation,
        "Final club-bill allocation was omitted from the auditable match-end event.",
    )
    player_sum = sum(player["balance"] for player in ledger["players"] if player["active"])
    require(
        player_sum + ledger["tBalance"] + ledger["externalSettlementsPoints"] == 0,
        "Points final active balances/T/departure settlement violate zero sum.",
    )
    require(
        sum(event["event_type"] == "scoring_action" for event in final["events"]) >= 72,
        "Points match history is missing one of the 72 recorded frame pots.",
    )
    return match_id, "passed: 12-player roster, two 147 breaks, historical rates, T, boundary join/departure, replay and zero-sum settlement"


def main() -> None:
    if not LOCAL_ENV.is_file():
        raise SmokeFailure("Create the ignored local_env.json first.")
    config = json.loads(LOCAL_ENV.read_text())
    base = config.get("SUPABASE_URL", "").rstrip("/")
    anon_key = config.get("SUPABASE_ANON_KEY", "")
    require(base.startswith("http://127.0.0.1:"), "Refusing a non-loopback backend.")
    require(bool(anon_key), "Local anon key is missing.")

    created_users: list[str] = []
    users: list[dict[str, str]] = []
    try:
        suffix = uuid.uuid4().hex
        password = secrets.token_urlsafe(24)
        # indexes 0–12 cover a 12-player Points roster plus outsider; index 13
        # is the Points replacement player, index 14 verifies Free-tier gates.
        for index in range(15):
            email = f"potiq-local-e2e-{suffix}-{index}@potiq.invalid"
            status, result = request_json(
                f"{base}/auth/v1/signup",
                key=anon_key,
                payload={
                    "email": email,
                    "password": password,
                    "data": {
                        "display_name": f"Local E2E {index}",
                        "username": f"local_e2e_{suffix[:10]}_{index}",
                    },
                },
            )
            require(status in (200, 201), f"Local signup failed (HTTP {status}).")
            user = result.get("user") or {}
            session = result.get("access_token")
            require(isinstance(user.get("id"), str), "Signup returned no user ID.")
            require(isinstance(session, str), "Signup returned no authenticated session.")
            created_users.append(user["id"])
            # The local Auth profile trigger provisions public.profiles from
            # this signup metadata; live start exercises the canonical profile read.
            users.append({
                "id": user["id"],
                "token": session,
                "email": email,
                "password": password,
            })

        # The fixture rows are inserted directly through the local PostgreSQL
        # owner only. They simulate trusted server state for authorization
        # tests; they are not real or store-verified purchases.
        seed_local_entitlement_fixtures(users)
        for mode in SUPPORTED_MODES:
            reset_generated_join_attempts(users)
            smoke_mode(base, anon_key, users, mode)
        # Keep synthetic accounts below the per-account invite-attempt limit
        # while exercising the additional Free/mixed-tier scenarios.
        reset_generated_join_attempts(users)
        smoke_free_tier_denials(base, anon_key, users)
        reset_generated_join_attempts(users)
        smoke_flutter_realtime(base, anon_key, users)
        reset_generated_join_attempts(users)
        smoke_shootout_clock_and_reconnect(base, anon_key, users)
        reset_generated_join_attempts(users)
        smoke_concurrency_and_handover(base, anon_key, users)
        reset_generated_join_attempts(users)
        points_id, points_status = smoke_points_full_frame(base, anon_key, users)

        print(
            "Authenticated local HTTP smoke passed for six supported scoring modes: "
            "strict start settings, participant/viewer/outsider denial, authorized append, "
            "idempotent retry, canonical read/replay, undo, and completed history."
        )
        print(
            "Concurrency/manager checks passed: stale same-sequence scoring serialized, "
            "undo survived the race, and one authorized scorer received manager handover."
        )
        print(
            "Shootout clock/reconnect check passed: server tick persisted the zero-point "
            "timeout at its deadline, and a second scorer read the synchronized transition state."
        )
        print(
            "Flutter Realtime check passed: an approved non-manager participant received "
            "the manager's higher canonical event sequence through LiveMatchRealtime."
        )
        print(f"Points status: {points_status}.")
        # points_id is intentionally kept only for the finally cleanup query.
        _ = points_id
    finally:
        cleanup(created_users)


if __name__ == "__main__":
    try:
        main()
    except SmokeFailure as error:
        raise SystemExit(str(error)) from None
