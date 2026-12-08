import 'package:supabase_flutter/supabase_flutter.dart';

import '../../authentication/auth_repository.dart';
import '../domain/snooker_actions.dart';
import 'match_records.dart';
import 'match_repository.dart';

class MatchStorageException implements Exception {
  const MatchStorageException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SupabaseMatchRepository implements SyncingMatchRepository {
  SupabaseMatchRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<void> ensureProfile(PlayerAccount account) async {
    try {
      await _client.from('profiles').upsert({
        'id': account.id,
        'display_name': account.displayName.trim().isEmpty
            ? account.username
            : account.displayName.trim(),
        'username': account.username.trim(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (error) {
      throw MatchStorageException(_message(error));
    }
  }

  @override
  Future<List<PlayerProfile>> searchPlayers(String query) async {
    final safe = query.trim().replaceAll(RegExp(r'[%_,]'), '');
    if (safe.length < 2) {
      return const [];
    }
    try {
      final rows = await _client
          .from('profiles')
          .select('id, display_name, username, avatar_url, avatar_id')
          .or('display_name.ilike.%$safe%,username.ilike.%$safe%')
          .limit(20);
      return [
        for (final row in rows)
          PlayerProfile(
            id: row['id'] as String,
            displayName: row['display_name'] as String? ?? '',
            username: row['username'] as String? ?? '',
            avatarUrl: row['avatar_url'] as String?,
            avatarId: row['avatar_id'] as String? ?? 'cue_01',
          ),
      ];
    } catch (error) {
      throw MatchStorageException(_message(error));
    }
  }

  @override
  Future<SnookerMatch> startMatch({
    required String createdBy,
    required int bestOf,
    required List<MatchParticipant> players,
  }) async {
    final matchId = newEntityId();
    final frameId = newEntityId();
    final now = DateTime.now().toUtc();
    final prepared = <MatchParticipant>[];
    final createdGuests = <String>[];
    try {
      for (final player in players) {
        if (!player.isGuest) {
          prepared.add(player);
          continue;
        }
        final guestId = player.guestId ?? newEntityId();
        await _client.from('guest_players').insert({
          'id': guestId,
          'created_by': createdBy,
          'display_name': player.displayName.trim(),
        });
        createdGuests.add(guestId);
        prepared.add(
          MatchParticipant(
            slot: player.slot,
            displayName: player.displayName.trim(),
            isGuest: true,
            guestId: guestId,
          ),
        );
      }
      final match = MatchBook.start(
        id: matchId,
        createdBy: createdBy,
        bestOf: bestOf,
        players: prepared,
        frameId: frameId,
        startedAt: now,
      );
      await _client.from('matches').insert({
        'id': match.id,
        'created_by': createdBy,
        'game_mode': 'snooker_standard',
        'best_of': bestOf,
        'status': 'live',
        'started_at': now.toIso8601String(),
      });
      await _client.from('match_participants').insert([
        for (final player in prepared)
          {
            'id': newEntityId(),
            'match_id': match.id,
            'slot': player.slot,
            'user_id': player.hasAccount ? player.userId : null,
            'guest_player_id': player.isGuest ? player.guestId : null,
            'display_name': player.displayName,
            'avatar_url': player.avatarUrl,
            'avatar_id': player.avatarId,
            'is_guest': player.isGuest,
          },
      ]);
      await _client.from('frames').insert({
        'id': frameId,
        'match_id': match.id,
        'frame_number': 1,
        'breaker_slot': 0,
        'status': 'live',
        'started_at': now.toIso8601String(),
      });
      return match;
    } catch (error) {
      try {
        await _client.from('matches').delete().eq('id', matchId);
        for (final guestId in createdGuests) {
          await _client.from('guest_players').delete().eq('id', guestId);
        }
      } catch (_) {}
      throw MatchStorageException(_message(error));
    }
  }

  @override
  Future<CommitResult> commit(
    SnookerMatch match,
    SnookerAction action, {
    int? shotDurationMs,
  }) async {
    final result = MatchBook.commit(
      match,
      action,
      shotDurationMs: shotDurationMs,
    );
    final saved = result.match;
    if (saved == null) {
      return result;
    }
    try {
      await _insertEvent(saved.events.last);
      await _syncProjection(match, saved);
      return result;
    } catch (error) {
      throw MatchStorageException(_message(error));
    }
  }

  @override
  Future<CommitResult> undo(SnookerMatch match) async {
    final result = MatchBook.undo(match);
    final saved = result.match;
    if (saved == null) {
      return result;
    }
    try {
      await _insertEvent(saved.events.last);
      await _syncProjection(match, saved);
      return result;
    } catch (error) {
      throw MatchStorageException(_message(error));
    }
  }

  @override
  Future<List<SnookerMatch>> listMatches(String userId) async {
    try {
      final rows = await _client
          .from('matches')
          .select()
          .eq('game_mode', 'snooker_standard')
          .order('started_at', ascending: false);
      final ids = [for (final row in rows) row['id'] as String];
      if (ids.isEmpty) {
        return const [];
      }
      final participants = await _client
          .from('match_participants')
          .select()
          .inFilter('match_id', ids);
      final events = await _client
          .from('scoring_events')
          .select()
          .inFilter('match_id', ids)
          .order('event_index');
      final built = [
        for (final row in rows) _matchFrom(row, participants, events),
      ];
      built.sort((a, b) => b.startedAt.compareTo(a.startedAt));
      return built
          .where(
            (match) =>
                match.createdBy == userId ||
                match.players.any((player) => player.userId == userId),
          )
          .toList();
    } catch (error) {
      throw MatchStorageException(_message(error));
    }
  }

  @override
  Future<SnookerMatch?> getMatch(String id) async {
    try {
      final rows = await _client
          .from('matches')
          .select()
          .eq('id', id)
          .eq('game_mode', 'snooker_standard');
      if (rows.isEmpty) {
        return null;
      }
      final participants = await _client
          .from('match_participants')
          .select()
          .eq('match_id', id);
      final events = await _client
          .from('scoring_events')
          .select()
          .eq('match_id', id)
          .order('event_index');
      return _matchFrom(rows.first, participants, events);
    } catch (error) {
      throw MatchStorageException(_message(error));
    }
  }

  /// Uploads one already-accepted event. A repeat of the same event id does not insert another row.
  @override
  Future<void> publishAccepted(SnookerMatch before, SnookerMatch after) async {
    await _insertEvent(after.events.last);
    await _syncProjection(before, after);
  }

  Future<void> _insertEvent(StoredEvent event) async {
    try {
      await _client.from('scoring_events').insert(scoringEventRow(event));
    } on PostgrestException catch (error) {
      if (!isExistingEventConflict(error.code)) {
        rethrow;
      }
      final rows = await _client
          .from('scoring_events')
          .select('id')
          .eq('id', event.id)
          .limit(1);
      if (rows.isEmpty) {
        throw const MatchStorageException(
          'Saved on this phone. The server already has a different shot in that position, so this shot was not changed.',
        );
      }
    }
  }

  Future<void> _syncProjection(SnookerMatch before, SnookerMatch after) async {
    final completed = after.state.completedFrames;
    if (completed.length > before.state.completedFrames.length) {
      final result = completed.last;
      final frameId = before.frameIdFor(result.frameNumber);
      final ended = after.events.last.createdAt.toIso8601String();
      await _client
          .from('frames')
          .update({
            'status': 'completed',
            'winner_slot': result.winnerSlot,
            'score_slot_0': result.scores[0],
            'score_slot_1': result.scores[1],
            'end_reason': result.endReason,
            'ended_at': ended,
          })
          .eq('id', frameId);
      await _client.from('frame_results').upsert({
        'frame_id': frameId,
        'match_id': after.id,
        'frame_number': result.frameNumber,
        'winner_slot': result.winnerSlot,
        'score_slot_0': result.scores[0],
        'score_slot_1': result.scores[1],
        'highest_break': result.highestBreak,
        'end_reason': result.endReason,
        'completed_at': ended,
      });
    }
    if (!after.state.matchOver &&
        after.state.frameNumber != before.state.frameNumber) {
      await _client.from('frames').insert({
        'id': after.frameIds[after.state.frameNumber],
        'match_id': after.id,
        'frame_number': after.state.frameNumber,
        'breaker_slot': after.state.frame.breaker,
        'status': 'live',
        'started_at': after.events.last.createdAt.toIso8601String(),
      });
    }
    if (completed.length < before.state.completedFrames.length) {
      await _client
          .from('frame_results')
          .delete()
          .eq('match_id', after.id)
          .gt('frame_number', completed.length);
      await _client
          .from('frames')
          .delete()
          .eq('match_id', after.id)
          .gt('frame_number', after.state.frameNumber);
      final liveId = after.frameIdFor(after.state.frameNumber);
      await _client
          .from('frames')
          .update({
            'status': 'live',
            'winner_slot': null,
            'score_slot_0': null,
            'score_slot_1': null,
            'end_reason': null,
            'ended_at': null,
          })
          .eq('id', liveId);
    }
    await _client
        .from('matches')
        .update({
          'status': after.state.matchOver ? 'completed' : 'live',
          'winner_slot': after.state.matchWinner,
          'ended_at': after.endedAt?.toIso8601String(),
        })
        .eq('id', after.id);
  }

  SnookerMatch _matchFrom(
    Map<String, dynamic> row,
    List<dynamic> participantRows,
    List<dynamic> eventRows,
  ) {
    final id = row['id'] as String;
    final players = [
      for (final raw in participantRows)
        if (raw['match_id'] == id)
          MatchParticipant(
            slot: _int(raw['slot']),
            displayName: raw['display_name'] as String? ?? '',
            isGuest: raw['is_guest'] == true,
            userId: raw['user_id'] as String?,
            guestId: raw['guest_player_id'] as String?,
            avatarUrl: raw['avatar_url'] as String?,
            avatarId: raw['avatar_id'] as String? ?? 'cue_01',
          ),
    ]..sort((a, b) => a.slot.compareTo(b.slot));
    final events = [
      for (final raw in eventRows)
        if (raw['match_id'] == id) _event(raw),
    ]..sort((a, b) => a.eventIndex.compareTo(b.eventIndex));
    final bestOf = _int(row['best_of']);
    final frameIds = <int, String>{};
    for (final event in events) {
      frameIds.putIfAbsent(event.frameNumber, () => event.frameId);
    }
    final state = MatchBook.replay(bestOf, events);
    frameIds.putIfAbsent(
      state.frameNumber,
      () => events.isEmpty ? newEntityId() : events.last.frameId,
    );
    return SnookerMatch(
      id: id,
      createdBy: row['created_by'] as String,
      bestOf: bestOf,
      players: players,
      startedAt: DateTime.parse(row['started_at'] as String).toUtc(),
      endedAt: row['ended_at'] == null
          ? null
          : DateTime.parse(row['ended_at'] as String).toUtc(),
      state: state,
      events: events,
      frameIds: frameIds,
    );
  }

  StoredEvent _event(Map<String, dynamic> row) {
    final metadata = _map(row['metadata']);
    final undoId = row['undoes_event_id'] as String?;
    return StoredEvent(
      id: row['id'] as String,
      matchId: row['match_id'] as String,
      frameId: row['frame_id'] as String,
      frameNumber: _int(row['frame_number']),
      eventIndex: _int(row['event_index']),
      type: row['event_type'] as String,
      action: actionFromJson(metadata),
      createdAt: DateTime.parse(row['created_at'] as String).toUtc(),
      playerSlot: row['player_slot'] == null ? null : _int(row['player_slot']),
      userId: row['user_id'] as String?,
      guestPlayerId: row['guest_player_id'] as String?,
      pointsAwarded: row['points_awarded'] == null
          ? 0
          : _int(row['points_awarded']),
      awardedToSlot: row['awarded_to_slot'] == null
          ? null
          : _int(row['awarded_to_slot']),
      shotDurationMs: row['shot_duration_ms'] == null
          ? null
          : _int(row['shot_duration_ms']),
      undoesEventId: undoId,
    );
  }

  Map<String, Object?> _map(Object? value) {
    if (value is Map<String, Object?>) {
      return value;
    }
    if (value is Map) {
      return value.map((key, item) => MapEntry('$key', item));
    }
    return {};
  }

  int _int(Object? value) => value is int ? value : (value as num).toInt();

  String _message(Object error) {
    final text = error.toString();
    if (text.contains('42P01') ||
        text.contains('does not exist') ||
        text.contains('PGRST205')) {
      return 'Apply the Supabase migration supabase/migrations/20261202180000_standard_snooker.sql in the SQL editor, then try again.';
    }
    return 'The match could not be saved. Check your connection and try again.';
  }
}
