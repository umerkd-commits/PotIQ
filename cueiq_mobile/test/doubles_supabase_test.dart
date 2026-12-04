import 'dart:convert';
import 'dart:io';

import 'package:cueiq_mobile/features/authentication/auth_repository.dart';
import 'package:cueiq_mobile/features/doubles/data/doubles_records.dart';
import 'package:cueiq_mobile/features/doubles/data/doubles_repository.dart';
import 'package:cueiq_mobile/features/doubles/data/doubles_store.dart';
import 'package:cueiq_mobile/features/doubles/data/supabase_doubles_repository.dart';
import 'package:cueiq_mobile/features/doubles/domain/doubles_state.dart';
import 'package:cueiq_mobile/features/snooker/data/match_records.dart';
import 'package:cueiq_mobile/features/snooker/data/supabase_match_repository.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_actions.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_ball.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Reads and writes a real doubles match with the signed-in anon key.
///
/// Set POTIQ_TEST_EMAIL and POTIQ_TEST_PASSWORD for an existing confirmed account.
/// The service-role key is never read.
void main() {
  final config = _Config.load();

  test('the Flutter test binding provides SharedPreferences', () async {
    _installTestPreferences();
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getKeys(), isEmpty);
  });

  test('Doubles V1 and V2 and Standard Snooker round-trip through Supabase', () async {
    final ready = config;
    if (ready == null) {
      markTestSkipped('Set POTIQ_TEST_EMAIL and POTIQ_TEST_PASSWORD to run the live Supabase round trip.');
      return;
    }
    _installTestPreferences();
    await Supabase.initialize(url: ready.url, publishableKey: ready.anonKey);
    final client = Supabase.instance.client;
    final created = <String>[];
    try {
      final response = await client.auth.signInWithPassword(email: ready.email, password: ready.password);
      final user = response.user;
      if (user == null) {
        fail('The test account did not sign in.');
      }
      final account = PlayerAccount(
        id: user.id,
        email: ready.email,
        displayName: 'Doubles Tester',
        username: 'doubles-tester',
      );
      final snooker = SupabaseMatchRepository(client);
      await snooker.ensureProfile(account);
      final doubles = SupabaseDoublesRepository(client);
      final directory = await Directory.systemTemp.createTemp('potiq-live-doubles-');
      final repository = LocalDoublesRepository(
        v1: DoublesStore(root: Directory('${directory.path}/v1')),
        v2: DoublesStore(root: Directory('${directory.path}/v2')),
        remote: doubles,
      );
      final players = [
        DoublesPlayer(slot: 0, displayName: 'Alex', isGuest: false, userId: user.id),
        DoublesPlayer(slot: 1, displayName: 'Bea', isGuest: true),
        DoublesPlayer(slot: 2, displayName: 'Amy', isGuest: true),
        DoublesPlayer(slot: 3, displayName: 'Bob', isGuest: true),
      ];

      for (final length in const [1, 3, 5, 7, 9, 11, 13]) {
        for (final mode in DoublesMode.values) {
          final started = await repository.startMatch(createdBy: user.id, mode: mode, bestOf: length, players: players);
          created.add(started.id);
          final stored = await doubles.getMatch(started.id);
          expect(stored, isNotNull);
          expect(stored!.bestOf, length);
          expect(stored.mode, mode);
          expect(stored.players.map((player) => player.slot), [0, 1, 2, 3]);
        }
      }

      final v1 = await repository.startMatch(createdBy: user.id, mode: DoublesMode.v1, bestOf: 5, players: players);
      created.add(v1.id);
      final scored = (await repository.commit(v1, const PotBall(SnookerBall.red))).match!;
      final missed = (await repository.commit(scored, const MissedPot())).match!;
      final yellow = (await repository.commit(missed, const PotBall(SnookerBall.yellow))).match!;
      expect(yellow.state.contributions, [1, 2, 0, 0]);
      final freshDirectory = await Directory.systemTemp.createTemp('potiq-live-reload-');
      final reloaded = await LocalDoublesRepository(
        v1: DoublesStore(root: Directory('${freshDirectory.path}/v1')),
        v2: DoublesStore(root: Directory('${freshDirectory.path}/v2')),
        remote: doubles,
      ).getMatch(v1.id);
      expect(reloaded!.state.contributions, [1, 2, 0, 0]);
      expect(reloaded.state.frame.scores, [1, 2]);
      expect(reloaded.player(2).displayName, 'Amy');
      final undone = (await repository.undo(yellow)).match!;
      final afterUndo = await doubles.getMatch(v1.id);
      expect(afterUndo!.state.frame.scores, undone.state.frame.scores);
      expect(afterUndo.events.length, undone.events.length);

      final v2 = await repository.startMatch(createdBy: user.id, mode: DoublesMode.v2, bestOf: 13, players: players);
      created.add(v2.id);
      final switched = (await repository.commit(v2, const PotBall(SnookerBall.red))).match!;
      final v2Stored = await doubles.getMatch(v2.id);
      expect(v2Stored!.state.frame.striker, 2);
      expect(v2Stored.state.contributions[0], 1);
      expect(switched.state.frame.striker, 2);

      final standard = await snooker.startMatch(
        createdBy: user.id,
        bestOf: 3,
        players: [
          MatchParticipant(slot: 0, displayName: 'Alex', isGuest: false, userId: user.id),
          MatchParticipant(slot: 1, displayName: 'Bea', isGuest: true),
        ],
      );
      created.add(standard.id);
      final potted = (await snooker.commit(standard, const PotBall(SnookerBall.red))).match!;
      final standardUndone = (await snooker.undo(potted)).match!;
      final standardLoaded = await snooker.getMatch(standard.id);
      expect(standardLoaded!.state.frame.scores, [0, 0]);
      expect(standardLoaded.events, hasLength(2));
      expect(standardUndone.state.frame.reds, 15);
      expect(await doubles.getMatch(standard.id), isNull);
      expect(await snooker.getMatch(v1.id), isNull);
    } finally {
      for (final id in created.reversed) {
        try {
          await client.from('matches').delete().eq('id', id);
        } catch (_) {}
      }
      await client.auth.signOut();
    }
  });
}

void _installTestPreferences() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
}

class _Config {
  const _Config({required this.url, required this.anonKey, required this.email, required this.password});

  final String url;
  final String anonKey;
  final String email;
  final String password;

  static _Config? load() {
    final email = Platform.environment['POTIQ_TEST_EMAIL'];
    final password = Platform.environment['POTIQ_TEST_PASSWORD'];
    final file = File('env.json');
    if (email == null || email.isEmpty || password == null || password.isEmpty || !file.existsSync()) {
      return null;
    }
    final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    final url = json['SUPABASE_URL'] as String? ?? '';
    final anonKey = json['SUPABASE_ANON_KEY'] as String? ?? '';
    if (url.isEmpty || anonKey.isEmpty || anonKey.contains('service_role')) {
      return null;
    }
    return _Config(url: url, anonKey: anonKey, email: email, password: password);
  }
}
