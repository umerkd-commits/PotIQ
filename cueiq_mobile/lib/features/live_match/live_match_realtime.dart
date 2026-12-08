import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'live_match_repository.dart';

/// Re-reads the RLS-authorized canonical snapshot whenever the shared match,
/// roster, or ordered event log changes. Re-reading avoids trusting partial
/// realtime payloads as a replacement for the complete persisted event order.
class LiveMatchRealtime {
  const LiveMatchRealtime({required this.client, required this.matches});

  final SupabaseClient client;
  final LiveMatchRepository matches;

  Stream<LiveMatchSnapshot> watch(String matchId) {
    // A lobby can be temporarily removed and reinserted by Flutter while its
    // parent list changes. Keep one stable stream for the widget, but allow it
    // to be listened to again after the previous listener is cancelled.
    final controller = StreamController<LiveMatchSnapshot>.broadcast();
    RealtimeChannel? channel;
    var generation = 0;
    var refreshQueue = Future<void>.value();
    var removeQueue = Future<void>.value();

    bool isCurrent(int watchGeneration) =>
        !controller.isClosed &&
        controller.hasListener &&
        generation == watchGeneration;

    Future<void> refresh(int watchGeneration) {
      refreshQueue = refreshQueue.then((_) async {
        if (!isCurrent(watchGeneration)) return;
        try {
          final snapshot = await matches.read(matchId);
          if (isCurrent(watchGeneration)) controller.add(snapshot);
        } catch (error, stack) {
          if (isCurrent(watchGeneration)) controller.addError(error, stack);
        }
      });
      return refreshQueue;
    }

    PostgresChangeFilter matchFilter() => PostgresChangeFilter(
      type: PostgresChangeFilterType.eq,
      column: 'id',
      value: matchId,
    );
    PostgresChangeFilter childFilter() => PostgresChangeFilter(
      type: PostgresChangeFilterType.eq,
      column: 'match_id',
      value: matchId,
    );

    Future<void> stop() async {
      generation++;
      final previous = channel;
      channel = null;
      if (previous == null) return;
      removeQueue = removeQueue
          .then((_) async {
            await client.removeChannel(previous);
          })
          .catchError((Object _) {
            // A later listener still gets a fresh channel and canonical read.
          });
      await removeQueue;
    }

    Future<void> start() async {
      final watchGeneration = ++generation;
      await removeQueue;
      if (!isCurrent(watchGeneration)) return;

      final currentChannel = client.channel('potiq-live-match:$matchId');
      channel = currentChannel;
      currentChannel
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'live_matches',
            filter: matchFilter(),
            callback: (_) => unawaited(refresh(watchGeneration)),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'live_match_participants',
            filter: childFilter(),
            callback: (_) => unawaited(refresh(watchGeneration)),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'live_match_events',
            filter: childFilter(),
            callback: (_) => unawaited(refresh(watchGeneration)),
          )
          .subscribe((status, error) {
            if (!isCurrent(watchGeneration)) return;
            if (status == RealtimeSubscribeStatus.subscribed) {
              unawaited(refresh(watchGeneration));
            } else if (status == RealtimeSubscribeStatus.channelError ||
                status == RealtimeSubscribeStatus.timedOut) {
              controller.addError(
                error ??
                    const LiveMatchServiceException(
                      'Live match updates are temporarily unavailable.',
                    ),
              );
            }
          });
      unawaited(refresh(watchGeneration));
    }

    controller.onListen = () {
      unawaited(start());
    };
    controller.onCancel = () {
      unawaited(stop());
    };
    return controller.stream;
  }
}
