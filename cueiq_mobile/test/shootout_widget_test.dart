import 'package:cueiq_mobile/features/shootout/data/shootout_store.dart';
import 'package:cueiq_mobile/features/shootout/data/shootout_audio_service.dart';
import 'package:cueiq_mobile/features/shootout/domain/shootout_game.dart';
import 'package:cueiq_mobile/features/shootout/presentation/shootout_screens.dart';
import 'package:cueiq_mobile/features/snooker/data/match_records.dart';
import 'package:cueiq_mobile/features/snooker/data/memory_match_repository.dart';
import 'package:cueiq_mobile/features/authentication/auth_repository.dart';
import 'package:cueiq_mobile/features/snooker/presentation/ball_style.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingAudio implements ShootoutAudioService {
  var beeps = 0;
  var transitions = 0;
  var musicStarts = 0;
  var musicStops = 0;
  var warnings = 0;
  var timeouts = 0;
  var starts = 0;
  var ends = 0;
  var pots = 0;
  var fouls = 0;
  double volume = 0;
  @override
  Future<void> countdownBeep() async => beeps++;
  @override
  Future<void> finalCountdownWarning() async => warnings++;
  @override
  Future<void> playTransition() async => transitions++;
  @override
  Future<void> playTimeout() async => timeouts++;
  @override
  Future<void> playMatchStart() async => starts++;
  @override
  Future<void> playMatchEnd() async => ends++;
  @override
  Future<void> playPot() async => pots++;
  @override
  Future<void> playFoul() async => fouls++;
  @override
  Future<void> setMasterVolume(double value) async => volume = value;
  @override
  Future<void> startMusic() async => musicStarts++;
  @override
  Future<void> stopEffects() async {}
  @override
  Future<void> stopMusic() async => musicStops++;
  @override
  Future<void> dispose() async {}
}

class _MemoryShootoutRepository implements ShootoutRepository {
  final games = <String, ShootoutGame>{};
  @override
  Future<void> save(ShootoutGame game) async {
    games[game.match.id] = game;
  }

  @override
  Future<ShootoutGame?> load(String id) async => games[id];
  @override
  Future<List<ShootoutGame>> loadAll() async => games.values.toList();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'setup saves an unlimited match and rejects an invalid custom duration',
    (tester) async {
      final store = _MemoryShootoutRepository();
      final account = const PlayerAccount(
        id: 'owner',
        email: 'owner@example.test',
        displayName: 'Owner',
        username: 'owner',
      );
      final profiles = MemoryMatchRepository();
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ShootoutSetupScreen(
                        account: account,
                        profiles: profiles,
                        store: store,
                      ),
                    ),
                  ),
                  child: const Text('Open setup'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open setup'));
      await tester.pumpAndSettle();
      await tester.enterText(_field('Player 2 or guest name'), 'Guest B');
      await tester.tap(find.text('Unlimited'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Start Shootout'));
      await tester.tap(find.text('Start Shootout'));
      await tester.pumpAndSettle();
      expect((await store.loadAll()).single.durationMinutes, isNull);
    },
  );

  testWidgets('setup rejects an invalid custom duration', (tester) async {
    final store = _MemoryShootoutRepository();
    const account = PlayerAccount(
      id: 'owner',
      email: 'owner@example.test',
      displayName: 'Owner',
      username: 'owner',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ShootoutSetupScreen(
                      account: account,
                      profiles: MemoryMatchRepository(),
                      store: store,
                    ),
                  ),
                ),
                child: const Text('Open setup'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open setup'));
    await tester.pumpAndSettle();
    await tester.enterText(_field('Player 2 or guest name'), 'Guest');
    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();
    await tester.enterText(_field('Custom duration (minutes)'), '0');
    expect(tester.takeException(), isNull);
    expect(find.byType(ShootoutSetupScreen), findsOneWidget);
    await tester.drag(find.byType(ListView).last, const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(find.text('Start Shootout'), findsOneWidget);
    await tester.tap(find.text('Start Shootout'));
    await tester.pumpAndSettle();
    expect(
      find.text('Enter a valid positive duration in minutes.'),
      findsOneWidget,
    );
    expect(await store.loadAll(), isEmpty);
  });

  testWidgets(
    'countdown beeps once per second and timeout transition is not duplicated',
    (tester) async {
      final store = _MemoryShootoutRepository();
      final start = DateTime.utc(2026, 12, 1);
      var now = start;
      final game = ShootoutEngine.start(
        id: 'widget-match',
        createdBy: 'owner',
        bestOf: 3,
        durationMinutes: null,
        now: start,
        players: const [
          MatchParticipant(slot: 0, displayName: 'A', isGuest: true),
          MatchParticipant(slot: 1, displayName: 'B', isGuest: true),
        ],
      );
      final audio = _RecordingAudio();
      await tester.pumpWidget(
        MaterialApp(
          home: ShootoutLiveScreen(
            game: game,
            store: store,
            audio: audio,
            clock: () => now,
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('shootout-mark-snookered')), findsOneWidget);
      expect(audio.musicStarts, 1);

      now = start.add(const Duration(seconds: 10));
      await tester.pump(const Duration(milliseconds: 100));
      expect(audio.warnings, 1);
      expect(audio.beeps, 0);
      await tester.pump(const Duration(milliseconds: 500));
      expect(audio.warnings, 1);
      now = start.add(const Duration(seconds: 11));
      await tester.pump(const Duration(milliseconds: 100));
      expect(audio.beeps, 1);

      now = start.add(const Duration(seconds: 15));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(audio.transitions, 1);
      expect(find.textContaining('NEXT PLAYER'), findsOneWidget);
      expect((await store.load('widget-match'))!.match.state.frame.striker, 1);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(audio.transitions, 1);

      now = start.add(const Duration(seconds: 18));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      final active = (await store.load('widget-match'))!;
      expect(active.transitionUntil, isNull);
      expect(active.shotStartedAt, start.add(const Duration(seconds: 18)));
    },
  );

  testWidgets('a legal pot restarts the final five-second audio countdown', (
    tester,
  ) async {
    final store = _MemoryShootoutRepository();
    final start = DateTime.utc(2026, 12, 2);
    var now = start;
    final game = ShootoutEngine.start(
      id: 'countdown-reset-match',
      createdBy: 'owner',
      bestOf: 3,
      durationMinutes: null,
      now: start,
      players: const [
        MatchParticipant(slot: 0, displayName: 'A', isGuest: true),
        MatchParticipant(slot: 1, displayName: 'B', isGuest: true),
      ],
    );
    final audio = _RecordingAudio();
    await tester.pumpWidget(
      MaterialApp(
        home: ShootoutLiveScreen(
          game: game,
          store: store,
          audio: audio,
          clock: () => now,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    now = start.add(const Duration(seconds: 10));
    await tester.pump(const Duration(milliseconds: 100));
    expect(audio.warnings, 1);

    await tester.tap(find.byType(BallButton).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      (await store.load('countdown-reset-match'))!.shotStartedAt,
      start.add(const Duration(seconds: 10)),
    );
    expect(find.text('15'), findsOneWidget);

    now = start.add(const Duration(seconds: 20));
    await tester.pump(const Duration(milliseconds: 100));
    expect(audio.warnings, 2);
    now = start.add(const Duration(seconds: 21));
    await tester.pump(const Duration(milliseconds: 100));
    expect(audio.beeps, 1);
  });
}

Finder _field(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);
