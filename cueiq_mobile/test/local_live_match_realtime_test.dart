import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:cueiq_mobile/features/live_match/live_match_realtime.dart';
import 'package:cueiq_mobile/features/live_match/live_match_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _enabled = String.fromEnvironment('POTIQ_LOCAL_REALTIME_E2E') == '1';

void main() {
  test(
    'authenticated Flutter Realtime stream receives a server-verified score',
    () async {
      final environment = Platform.environment;
      final url = environment['POTIQ_LOCAL_SUPABASE_URL']!;
      final anonKey = environment['POTIQ_LOCAL_SUPABASE_ANON_KEY']!;
      final managerEmail = environment['POTIQ_LOCAL_MANAGER_EMAIL']!;
      final managerPassword = environment['POTIQ_LOCAL_MANAGER_PASSWORD']!;
      final observerEmail = environment['POTIQ_LOCAL_OBSERVER_EMAIL']!;
      final observerPassword = environment['POTIQ_LOCAL_OBSERVER_PASSWORD']!;

      final managerClient = SupabaseClient(url, anonKey);
      final observerClient = SupabaseClient(url, anonKey);
      StreamIterator<LiveMatchSnapshot>? updates;
      try {
        final managerAuth = await managerClient.auth.signInWithPassword(
          email: managerEmail,
          password: managerPassword,
        );
        final observerAuth = await observerClient.auth.signInWithPassword(
          email: observerEmail,
          password: observerPassword,
        );
        expect(managerAuth.session, isNotNull);
        expect(observerAuth.session, isNotNull);

        final managerMatches = LiveMatchRepository(
          SupabaseLiveMatchTransport(managerClient),
        );
        final observerMatches = LiveMatchRepository(
          SupabaseLiveMatchTransport(observerClient),
        );
        final invite = await managerMatches.create(
          mode: LiveGameMode.standardSnooker,
          settings: const {'bestOf': 1},
        );
        final joined = await observerMatches.join(token: invite.joinToken);
        expect(joined.approvalStatus, LiveApprovalStatus.pending);
        await managerMatches.approveJoin(
          invite.matchId,
          observerAuth.user!.id,
          approve: true,
        );
        await managerMatches.start(invite.matchId);

        final initial = await observerMatches.read(invite.matchId);
        final stream = LiveMatchRealtime(
          client: observerClient,
          matches: observerMatches,
        ).watch(invite.matchId);
        updates = StreamIterator<LiveMatchSnapshot>(stream);
        expect(
          await updates.moveNext().timeout(const Duration(seconds: 15)),
          isTrue,
          reason: 'The authenticated observer did not receive its initial snapshot.',
        );
        final first = updates.current;
        expect(first.sequence, greaterThanOrEqualTo(initial.sequence));

        await managerMatches.appendEvent(
          matchId: invite.matchId,
          expectedSequence: first.sequence,
          idempotencyKey: _uuidV4(),
          eventType: 'scoring_action',
          payload: const {'type': 'pot', 'ball': 'red'},
        );

        LiveMatchSnapshot? received;
        while (await updates.moveNext().timeout(const Duration(seconds: 15))) {
          if (updates.current.sequence > first.sequence) {
            received = updates.current;
            break;
          }
        }
        expect(received, isNotNull);
        expect(received!.sequence, greaterThan(first.sequence));
        expect(received.events.last.type, 'scoring_action');
        expect(received.canonicalState, isNotNull);

        // Flutter can dispose and recreate the lobby StreamBuilder while the
        // route remains cached. The same watch stream must be usable again.
        await updates.cancel();
        updates = StreamIterator<LiveMatchSnapshot>(stream);
        expect(
          await updates.moveNext().timeout(const Duration(seconds: 15)),
          isTrue,
          reason: 'The realtime watch did not recover after listener remount.',
        );
        expect(
          updates.current.sequence,
          greaterThanOrEqualTo(received.sequence),
        );
      } finally {
        await updates?.cancel();
        await managerClient.removeAllChannels();
        await observerClient.removeAllChannels();
        await managerClient.auth.signOut();
        await observerClient.auth.signOut();
        await managerClient.dispose();
        await observerClient.dispose();
      }
    },
    skip:
        !_enabled ||
        ![
          'POTIQ_LOCAL_SUPABASE_URL',
          'POTIQ_LOCAL_SUPABASE_ANON_KEY',
          'POTIQ_LOCAL_MANAGER_EMAIL',
          'POTIQ_LOCAL_MANAGER_PASSWORD',
          'POTIQ_LOCAL_OBSERVER_EMAIL',
          'POTIQ_LOCAL_OBSERVER_PASSWORD',
        ].every((key) => (Platform.environment[key] ?? '').isNotEmpty),
  );
}

String _uuidV4() {
  final bytes = List<int>.generate(16, (_) => Random.secure().nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0'));
  final value = hex.join();
  return '${value.substring(0, 8)}-${value.substring(8, 12)}-'
      '${value.substring(12, 16)}-${value.substring(16, 20)}-'
      '${value.substring(20)}';
}
