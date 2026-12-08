import 'package:cueiq_mobile/features/authentication/auth_repository.dart';
import 'package:cueiq_mobile/features/doubles/data/doubles_repository.dart';
import 'package:cueiq_mobile/features/live_match/live_match_lobby_screen.dart';
import 'package:cueiq_mobile/features/live_match/live_match_realtime.dart';
import 'package:cueiq_mobile/features/live_match/live_match_repository.dart';
import 'package:cueiq_mobile/features/play/play_screen.dart';
import 'package:cueiq_mobile/features/snooker/data/memory_match_repository.dart';
import 'package:cueiq_mobile/features/subscriptions/domain/premium_entitlement.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  testWidgets('Free Standard QR multiplayer opens the shared lobby', (
    tester,
  ) async {
    final requestedFeatures = <PremiumFeature>[];
    final repository = LiveMatchRepository(_FakeTransport());
    await tester.pumpWidget(
      MaterialApp(
        home: PlayScreen(
          account: const PlayerAccount(
            id: 'player-a',
            email: 'a@example.test',
            displayName: 'Player A',
            username: 'player_a',
          ),
          matches: MemoryMatchRepository(),
          playedModes: const [],
          doubles: MemoryDoublesRepository(),
          liveMatches: repository,
          liveMatchRealtime: _FakeRealtime(repository),
          hasPremiumAccess: false,
          onPremiumRequired: requestedFeatures.add,
        ),
      ),
    );

    await tester.tap(find.byKey(PlayScreen.startSharedMultiplayerKey));
    await tester.pumpAndSettle();
    expect(requestedFeatures, isEmpty);
    expect(find.byType(LiveMatchLobbyScreen), findsOneWidget);
    expect(find.text('Create shared lobby'), findsOneWidget);
  });

  testWidgets('mode live action preselects that mode in the shared lobby', (
    tester,
  ) async {
    final repository = LiveMatchRepository(_FakeTransport());
    await tester.pumpWidget(
      MaterialApp(
        home: PlayScreen(
          account: const PlayerAccount(
            id: 'player-a',
            email: 'a@example.test',
            displayName: 'Player A',
            username: 'player_a',
          ),
          matches: MemoryMatchRepository(),
          playedModes: const [],
          doubles: MemoryDoublesRepository(),
          liveMatches: repository,
          liveMatchRealtime: _FakeRealtime(repository),
          hasPremiumAccess: true,
        ),
      ),
    );

    await tester.scrollUntilVisible(
      find.byKey(PlayScreen.liveCenturyKey),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(PlayScreen.liveCenturyKey));
    await tester.pumpAndSettle();

    expect(find.byType(LiveMatchLobbyScreen), findsOneWidget);
    expect(
      tester
          .widget<DropdownButtonFormField<LiveGameMode>>(
            find.byType(DropdownButtonFormField<LiveGameMode>),
          )
          .initialValue,
      LiveGameMode.century,
    );
  });

  testWidgets('Play opens shared lobby and displays one-time QR invitation', (
    tester,
  ) async {
    final transport = _FakeTransport();
    final repository = LiveMatchRepository(transport);
    await tester.pumpWidget(
      MaterialApp(
        home: PlayScreen(
          account: const PlayerAccount(
            id: 'player-a',
            email: 'a@example.test',
            displayName: 'Player A',
            username: 'player_a',
          ),
          matches: MemoryMatchRepository(),
          playedModes: const [],
          doubles: MemoryDoublesRepository(),
          liveMatches: repository,
          liveMatchRealtime: _FakeRealtime(repository),
          hasPremiumAccess: true,
        ),
      ),
    );

    await tester.scrollUntilVisible(
      find.byKey(PlayScreen.startSharedMultiplayerKey),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PlayScreen.startSharedMultiplayerKey));
    await tester.pumpAndSettle();
    expect(find.byType(LiveMatchLobbyScreen), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('live-match-best-of')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create shared lobby'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Scan to join · Standard Snooker'), findsOneWidget);
    expect(find.text('Backup code  ABCDE-FG234'), findsOneWidget);
    expect((transport.lastCreateBody?['settings'] as Map)['bestOf'], 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'QR invitations render once through realtime updates in every mode',
    (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      for (final mode in LiveGameMode.values) {
        final transport = _FakeTransport();
        final repository = LiveMatchRepository(transport);
        final realtime = _FakeRealtime(
          repository,
          snapshot: _joiningSnapshot(mode, const {}),
        );
        await tester.pumpWidget(
          MaterialApp(
            home: LiveMatchLobbyScreen(
              accountId: 'player-a',
              matches: repository,
              realtime: realtime,
              initialMode: mode,
            ),
          ),
        );
        await tester.pump();

        await _configureLobbyForTest(tester, mode);
        await tester.ensureVisible(find.text('Create shared lobby'));
        await tester.tap(find.text('Create shared lobby'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('Scan to join · ${_modeText(mode)}'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('live-match-invite-qr')),
          findsOneWidget,
        );
        expect(find.text('Participants: 2'), findsOneWidget);
        expect(find.text('Backup code  ABCDE-FG234'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('copy-live-invite-link')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('copy-live-backup-code')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('copies the shareable invite link and backup code', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    final copied = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });
    final repository = LiveMatchRepository(_FakeTransport());
    await tester.pumpWidget(
      MaterialApp(
        home: LiveMatchLobbyScreen(
          accountId: 'player-a',
          matches: repository,
          realtime: _FakeRealtime(
            repository,
            snapshot: _joiningSnapshot(LiveGameMode.standardSnooker, const {}),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('live-match-best-of')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Create shared lobby'));
    await tester.tap(find.text('Create shared lobby'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final invite = 'potiq://live-match/join?token=${'a' * 64}';
    await tester.ensureVisible(
      find.byKey(const ValueKey('copy-live-invite-link')),
    );
    await tester.tap(find.byKey(const ValueKey('copy-live-invite-link')));
    await tester.pump();
    expect(copied, [invite]);
    await tester.tap(find.byKey(const ValueKey('copy-live-backup-code')));
    await tester.pump();
    expect(copied, [invite, 'ABCDE-FG234']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Points lobby requires and sends its settlement settings', (
    tester,
  ) async {
    final transport = _FakeTransport();
    final repository = LiveMatchRepository(transport);
    await tester.pumpWidget(_lobby(repository));

    await tester.tap(find.byType(DropdownButtonFormField<LiveGameMode>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Points').last);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('live-match-points-frames')),
      '12',
    );
    await tester.enterText(
      find.byKey(const ValueKey('live-match-points-currency')),
      'pkr',
    );
    await tester.enterText(
      find.byKey(const ValueKey('live-match-points-value')),
      '2000',
    );
    await tester.enterText(
      find.byKey(const ValueKey('live-match-points-t')),
      '5',
    );
    await tester.ensureVisible(find.text('Create shared lobby'));
    await tester.tap(find.text('Create shared lobby'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(transport.lastCreateBody?['settings'], {
      'plannedFrames': 12,
      'currency': 'PKR',
      'pointValueMinor': 2000,
      'tPerPlayer': 5,
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets('Century lobby requires an explicit target and red choice', (
    tester,
  ) async {
    final transport = _FakeTransport();
    final repository = LiveMatchRepository(transport);
    await tester.pumpWidget(_lobby(repository));
    await _selectMode(tester, LiveGameMode.century);
    await tester.enterText(
      find.byKey(const ValueKey('live-match-century-target')),
      '100',
    );
    await tester.tap(
      find.byKey(const ValueKey('live-match-century-red-in-play')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Create shared lobby'));
    await tester.tap(find.text('Create shared lobby'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(transport.lastCreateBody?['settings'], {
      'targetMode': 'common',
      'commonTarget': 100,
      'redInPlay': true,
    });
  });

  testWidgets('Team Century lobby sends explicit match settings', (
    tester,
  ) async {
    final transport = _FakeTransport();
    final repository = LiveMatchRepository(transport);
    await tester.pumpWidget(_lobby(repository));
    await _selectMode(tester, LiveGameMode.teamCentury);
    await tester.enterText(
      find.byKey(const ValueKey('live-match-team-century-target')),
      '200',
    );
    await tester.tap(
      find.byKey(const ValueKey('live-match-team-century-red-in-play')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('No').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Create shared lobby'));
    await tester.tap(find.text('Create shared lobby'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(transport.lastCreateBody?['settings'], {
      'target': 200,
      'redInPlay': false,
      'teamAName': 'Team A',
      'teamBName': 'Team B',
    });
  });

  testWidgets('Shootout lobby requires Best-of and can select unlimited time', (
    tester,
  ) async {
    final transport = _FakeTransport();
    final repository = LiveMatchRepository(transport);
    await tester.pumpWidget(_lobby(repository));
    await _selectMode(tester, LiveGameMode.shootout);
    await tester.tap(find.byKey(const ValueKey('live-match-best-of')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unlimited duration'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Create shared lobby'));
    await tester.tap(find.text('Create shared lobby'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(transport.lastCreateBody?['settings'], {
      'bestOf': 3,
      'durationMinutes': null,
    });
  });

  testWidgets(
    'Century individual targets are assigned to the approved roster',
    (tester) async {
      _setTallViewport(tester);
      final transport = _FakeTransport();
      final repository = LiveMatchRepository(transport);
      final realtime = _FakeRealtime(
        repository,
        snapshot: _joiningSnapshot(LiveGameMode.century, {
          'targetMode': 'individual',
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: LiveMatchLobbyScreen(
            accountId: 'player-a',
            matches: repository,
            realtime: realtime,
          ),
        ),
      );
      await tester.pump();
      await _tapVisible(tester, find.text('Request to join'));
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      final playerATarget = find.byKey(
        const ValueKey('live-start-century-target-player-a'),
      );
      final playerBTarget = find.byKey(
        const ValueKey('live-start-century-target-player-b'),
      );
      await tester.ensureVisible(playerATarget);
      await tester.enterText(playerATarget, '100');
      await tester.ensureVisible(playerBTarget);
      await tester.enterText(playerBTarget, '125');
      await _tapVisible(tester, find.text('Start match'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(transport.lastStartBody?['start_settings'], {
        'targets': {'player-a': 100, 'player-b': 125},
      });
    },
  );

  testWidgets('Team Century sends complete equal team assignments', (
    tester,
  ) async {
    _setTallViewport(tester);
    final transport = _FakeTransport();
    final repository = LiveMatchRepository(transport);
    final realtime = _FakeRealtime(
      repository,
      snapshot: _joiningSnapshot(LiveGameMode.teamCentury, const {}),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: LiveMatchLobbyScreen(
          accountId: 'player-a',
          matches: repository,
          realtime: realtime,
        ),
      ),
    );
    await tester.pump();
    await _tapVisible(tester, find.text('Request to join'));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('live-start-team-player-a')),
    );
    await tester.tap(find.byKey(const ValueKey('live-start-team-player-a')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Team A').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('live-start-team-player-b')),
    );
    await tester.tap(find.byKey(const ValueKey('live-start-team-player-b')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Team B').last);
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.text('Start match'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(transport.lastStartBody?['start_settings'], {
      'teamByPlayer': {'player-a': 'a', 'player-b': 'b'},
    });
  });

  testWidgets(
    'Points join approval chooses Player or Viewer with an idempotency key',
    (tester) async {
      _setTallViewport(tester);
      final transport = _FakeTransport();
      final repository = LiveMatchRepository(transport);
      await tester.pumpWidget(
        MaterialApp(
          home: LiveMatchLobbyScreen(
            accountId: 'player-a',
            matches: repository,
            realtime: _FakeRealtime(
              repository,
              snapshot: _joiningSnapshot(
                LiveGameMode.points,
                const {},
                status: LiveMatchStatus.live,
                secondPending: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await _tapVisible(tester, find.text('Request to join'));
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('approve-role-player-b')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Approve as Player'), findsOneWidget);
      expect(find.text('Approve as Viewer'), findsOneWidget);
      await _tapVisible(tester, find.text('Approve as Player'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(transport.lastApprovalBody?['role'], 'participant');
      expect(transport.lastApprovalBody?['approve'], true);
      expect(
        transport.lastApprovalBody?['idempotency_key'],
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        ),
      );
    },
  );

  testWidgets('non-Points join requests can only be approved as a Viewer', (
    tester,
  ) async {
    _setTallViewport(tester);
    final repository = LiveMatchRepository(_FakeTransport());
    await tester.pumpWidget(
      MaterialApp(
        home: LiveMatchLobbyScreen(
          accountId: 'player-a',
          matches: repository,
          realtime: _FakeRealtime(
            repository,
            snapshot: _joiningSnapshot(
              LiveGameMode.standardSnooker,
              const {},
              status: LiveMatchStatus.live,
              secondPending: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await _tapVisible(tester, find.text('Request to join'));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('approve-role-player-b')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Approve as Viewer'), findsOneWidget);
    expect(find.text('Approve as Player'), findsNothing);
  });

  testWidgets('joining lobbies can assign player and scorer permissions', (
    tester,
  ) async {
    _setTallViewport(tester);
    final repository = LiveMatchRepository(_FakeTransport());
    await tester.pumpWidget(
      MaterialApp(
        home: LiveMatchLobbyScreen(
          accountId: 'player-a',
          matches: repository,
          realtime: _FakeRealtime(
            repository,
            snapshot: _joiningSnapshot(
              LiveGameMode.standardSnooker,
              const {},
              secondPending: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await _tapVisible(tester, find.text('Request to join'));
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    await _tapVisible(
      tester,
      find.byKey(const ValueKey('approve-role-player-b')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Approve as Player'), findsOneWidget);
    expect(find.text('Approve as Scorer'), findsOneWidget);
    expect(find.text('Approve as Viewer'), findsOneWidget);
  });

  testWidgets('manager can hand management to an approved scorer', (
    tester,
  ) async {
    _setTallViewport(tester);
    final transport = _FakeTransport();
    final repository = LiveMatchRepository(transport);
    await tester.pumpWidget(
      MaterialApp(
        home: LiveMatchLobbyScreen(
          accountId: 'player-a',
          matches: repository,
          realtime: _FakeRealtime(
            repository,
            snapshot: _joiningSnapshot(
              LiveGameMode.standardSnooker,
              const {},
              secondRole: LiveParticipantRole.scorer,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await _configureLobbyForTest(tester, LiveGameMode.standardSnooker);
    await _tapVisible(tester, find.text('Create shared lobby'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await _tapVisible(
      tester,
      find.byKey(const ValueKey('participant-controls-player-b')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Hand over management'), findsOneWidget);
    await tester.tap(find.text('Hand over management'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(transport.lastHandoverBody, {
      'action': 'handover',
      'match_id': 'match-id',
      'user_id': 'player-b',
    });
    expect(find.text('Take over management'), findsNothing);
  });

  testWidgets('non-manager scorer has no unusable take-over control', (
    tester,
  ) async {
    _setTallViewport(tester);
    final repository = LiveMatchRepository(_FakeTransport());
    await tester.pumpWidget(
      MaterialApp(
        home: LiveMatchLobbyScreen(
          accountId: 'player-b',
          matches: repository,
          realtime: _FakeRealtime(
            repository,
            snapshot: _joiningSnapshot(
              LiveGameMode.standardSnooker,
              const {},
              secondRole: LiveParticipantRole.scorer,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await _configureLobbyForTest(tester, LiveGameMode.standardSnooker);
    await _tapVisible(tester, find.text('Create shared lobby'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Take over management'), findsNothing);
    expect(find.text('Hand over management'), findsNothing);
  });

  testWidgets('refresh replaces a stale lobby snapshot with canonical state', (
    tester,
  ) async {
    _setTallViewport(tester);
    final transport = _FakeTransport();
    final repository = LiveMatchRepository(transport);
    final realtime = _FakeRealtime(
      repository,
      snapshot: _joiningSnapshot(LiveGameMode.standardSnooker, const {}),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: LiveMatchLobbyScreen(
          accountId: 'player-a',
          matches: repository,
          realtime: realtime,
        ),
      ),
    );
    await tester.pump();
    await _configureLobbyForTest(tester, LiveGameMode.standardSnooker);
    await _tapVisible(tester, find.text('Create shared lobby'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Start match'), findsOneWidget);

    final canonicalLiveSnapshot = _joiningSnapshot(
      LiveGameMode.standardSnooker,
      const {'bestOf': 1},
      status: LiveMatchStatus.live,
      sequence: 2,
    );
    transport.readResponse = _snapshotJson(canonicalLiveSnapshot);
    await _tapVisible(tester, find.text('Refresh lobby'));

    expect(find.text('Open shared gameplay'), findsOneWidget);
    expect(find.text('Start match'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void _setTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
}

Widget _lobby(LiveMatchRepository repository) => MaterialApp(
  home: LiveMatchLobbyScreen(
    accountId: 'player-a',
    matches: repository,
    realtime: _FakeRealtime(repository),
  ),
);

Future<void> _configureLobbyForTest(
  WidgetTester tester,
  LiveGameMode mode,
) async {
  if (mode == LiveGameMode.standardSnooker ||
      mode == LiveGameMode.doublesV1 ||
      mode == LiveGameMode.doublesV2 ||
      mode == LiveGameMode.shootout) {
    await tester.tap(find.byKey(const ValueKey('live-match-best-of')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1').last);
    await tester.pumpAndSettle();
  }
  if (mode == LiveGameMode.shootout) {
    await tester.enterText(
      find.byKey(const ValueKey('live-match-shootout-duration')),
      '15',
    );
  } else if (mode == LiveGameMode.century) {
    await tester.enterText(
      find.byKey(const ValueKey('live-match-century-target')),
      '100',
    );
    await tester.tap(
      find.byKey(const ValueKey('live-match-century-red-in-play')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes').last);
    await tester.pumpAndSettle();
  } else if (mode == LiveGameMode.teamCentury) {
    await tester.enterText(
      find.byKey(const ValueKey('live-match-team-century-target')),
      '100',
    );
    await tester.tap(
      find.byKey(const ValueKey('live-match-team-century-red-in-play')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes').last);
    await tester.pumpAndSettle();
  } else if (mode == LiveGameMode.points) {
    await tester.enterText(
      find.byKey(const ValueKey('live-match-points-frames')),
      '3',
    );
    await tester.enterText(
      find.byKey(const ValueKey('live-match-points-currency')),
      'AED',
    );
    await tester.enterText(
      find.byKey(const ValueKey('live-match-points-value')),
      '100',
    );
    await tester.enterText(
      find.byKey(const ValueKey('live-match-points-t')),
      '0',
    );
  }
}

String _modeText(LiveGameMode mode) => switch (mode) {
  LiveGameMode.standardSnooker => 'Standard Snooker',
  LiveGameMode.doublesV1 => 'Doubles V1',
  LiveGameMode.doublesV2 => 'Doubles V2',
  LiveGameMode.century => 'Century',
  LiveGameMode.teamCentury => 'Team Century',
  LiveGameMode.shootout => 'Shootout',
  LiveGameMode.points => 'Points',
};

Future<void> _selectMode(WidgetTester tester, LiveGameMode mode) async {
  await tester.tap(find.byType(DropdownButtonFormField<LiveGameMode>));
  await tester.pumpAndSettle();
  await tester.tap(
    find.text(switch (mode) {
      LiveGameMode.standardSnooker => 'Standard Snooker',
      LiveGameMode.doublesV1 => 'Doubles V1',
      LiveGameMode.doublesV2 => 'Doubles V2',
      LiveGameMode.century => 'Century',
      LiveGameMode.teamCentury => 'Team Century',
      LiveGameMode.shootout => 'Shootout',
      LiveGameMode.points => 'Points',
    }).last,
  );
  await tester.pumpAndSettle();
}

class _FakeTransport implements LiveMatchTransport {
  Map<String, dynamic>? lastCreateBody;
  Map<String, dynamic>? lastStartBody;
  Map<String, dynamic>? lastApprovalBody;
  Map<String, dynamic>? lastHandoverBody;
  Map<String, dynamic>? readResponse;
  @override
  Future<Map<String, dynamic>> post(Map<String, Object?> body) async {
    if (body['action'] == 'list_mine') return {'matches': []};
    if (body['action'] == 'read') {
      return readResponse ?? _snapshotJson(
        _joiningSnapshot(LiveGameMode.standardSnooker, const {}),
      );
    }
    if (body['action'] == 'join') {
      return {
        'match_id': 'match-id',
        'participant_id': 'player-a-participant',
        'approval_status': 'approved',
        'duplicate': false,
      };
    }
    if (body['action'] == 'approve_join') {
      lastApprovalBody = Map<String, dynamic>.from(body);
      return {'match_id': 'match-id', 'sequence_no': 2};
    }
    if (body['action'] == 'handover') {
      lastHandoverBody = Map<String, dynamic>.from(body);
      return {
        'match_id': 'match-id',
        'manager_id': body['user_id'],
        'sequence_no': 2,
      };
    }
    if (body['action'] == 'create') {
      lastCreateBody = Map<String, dynamic>.from(body);
      return {
        'match_id': 'match-id',
        'join_token': 'a' * 64,
        'backup_code': 'ABCDE-FG234',
        'sequence_no': 1,
        'status': 'joining',
      };
    }
    expect(body['action'], 'start');
    lastStartBody = Map<String, dynamic>.from(body);
    return {'match_id': 'match-id', 'sequence_no': 1};
  }
}

class _FakeRealtime implements LiveMatchRealtime {
  _FakeRealtime(this.matches, {this.snapshot});

  @override
  final LiveMatchRepository matches;
  LiveMatchSnapshot? snapshot;

  @override
  SupabaseClient get client => throw UnimplementedError();

  @override
  Stream<LiveMatchSnapshot> watch(String matchId) =>
      snapshot == null ? const Stream.empty() : Stream.value(snapshot!);
}

LiveMatchSnapshot _joiningSnapshot(
  LiveGameMode mode,
  Map<String, dynamic> settings, {
  LiveMatchStatus status = LiveMatchStatus.joining,
  int sequence = 1,
  bool secondPending = false,
  LiveParticipantRole secondRole = LiveParticipantRole.participant,
}) => LiveMatchSnapshot(
  id: 'match-id',
  creatorId: 'player-a',
  managerId: 'player-a',
  mode: mode,
  status: status,
  settings: settings,
  initialSnapshot: const {},
  sequence: sequence,
  joinOpen: true,
  participants: [
    for (final id in ['player-a', 'player-b'])
      LiveMatchParticipant(
        id: '$id-participant',
        userId: id,
        role: id == 'player-b' ? secondRole : LiveParticipantRole.scorer,
        approvalStatus: id == 'player-b' && secondPending
            ? LiveApprovalStatus.pending
            : LiveApprovalStatus.approved,
        joinedAt: DateTime.utc(2026),
      ),
  ],
  events: const [],
  canonicalState: status == LiveMatchStatus.joining ? null : const {},
);

Map<String, dynamic> _snapshotJson(LiveMatchSnapshot snapshot) => {
  'match': {
    'id': snapshot.id,
    'created_by': snapshot.creatorId,
    'manager_id': snapshot.managerId,
    'game_mode': snapshot.mode.wireValue,
    'status': snapshot.status.name,
    'settings': snapshot.settings,
    'initial_snapshot': snapshot.initialSnapshot,
    'sequence_no': snapshot.sequence,
    'join_open': snapshot.joinOpen,
  },
  'participants': [
    for (final player in snapshot.participants)
      {
        'id': player.id,
        'user_id': player.userId,
        'role': player.role.name,
        'approval_status': player.approvalStatus.name,
        'joined_at': player.joinedAt.toIso8601String(),
      },
  ],
  'events': const [],
  if (snapshot.canonicalState != null) 'state': snapshot.canonicalState,
};
