import 'dart:async';

import 'package:cueiq_mobile/features/live_match/live_match_lobby_screen.dart';
import 'package:cueiq_mobile/features/live_match/live_match_realtime.dart';
import 'package:cueiq_mobile/features/live_match/live_match_repository.dart';
import 'package:cueiq_mobile/features/live_match/shared_live_gameplay_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  testWidgets(
    'shared gameplay renders server-owned controls for every launch mode',
    (tester) async {
      final modes = [
        LiveGameMode.standardSnooker,
        LiveGameMode.doublesV1,
        LiveGameMode.doublesV2,
        LiveGameMode.century,
        LiveGameMode.teamCentury,
        LiveGameMode.shootout,
        LiveGameMode.points,
      ];

      for (final mode in modes) {
        final state = switch (mode) {
          LiveGameMode.standardSnooker ||
          LiveGameMode.doublesV1 ||
          LiveGameMode.doublesV2 => {
            'status': 'live',
            'playerIds': ['player-a', 'player-b'],
            'frameNumber': 1,
            'frameWins': [0, 0],
            'frame': {
              'scores': [0, 0],
              'strikerSlot': 0,
              'pending': 'none',
              'redsRemaining': 15,
            },
          },
          LiveGameMode.century => {
            'status': 'live',
            'players': [
              {'id': 'player-a', 'name': 'Player A', 'score': 0, 'target': 100},
              {'id': 'player-b', 'name': 'Player B', 'score': 0, 'target': 100},
            ],
            'currentPlayerId': 'player-a',
            'pendingYellowDecision': false,
          },
          LiveGameMode.teamCentury => {
            'status': 'live',
            'players': [
              {'id': 'player-a', 'name': 'Player A', 'score': 0, 'team': 'A'},
              {'id': 'player-b', 'name': 'Player B', 'score': 0, 'team': 'B'},
            ],
            'teamScores': {'A': 0, 'B': 0},
            'currentPlayerId': 'player-a',
            'pendingYellowDecision': false,
          },
          LiveGameMode.shootout => _shootoutSnapshot(
            DateTime.now().millisecondsSinceEpoch + 60000,
          ).canonicalState!,
          LiveGameMode.points => _pointsSnapshot(
            frameBoundary: false,
          ).canonicalState!,
        };
        final realtime = _StreamingRealtime();
        addTearDown(realtime.controller.close);
        realtime.controller.add(_snapshot(mode: mode, canonicalState: state));
        await tester.pumpWidget(
          MaterialApp(
            home: SharedLiveGameplayScreen(
              accountId: 'player-a',
              matchId: 'match-id',
              matches: LiveMatchRepository(_Transport()),
              realtime: realtime,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('shared-readonly-scoreboard')),
          findsOneWidget,
          reason: '${mode.wireValue} must expose its independent scoreboard',
        );
        expect(
          find.text('Scoring controls'),
          findsOneWidget,
          reason: '${mode.wireValue} must expose scorer controls',
        );
        expect(tester.takeException(), isNull, reason: mode.wireValue);
        if (mode == LiveGameMode.points) {
          await tester.tap(
            find.byKey(const ValueKey('shared-readonly-scoreboard')),
          );
          await tester.pumpAndSettle();
          expect(find.text('Seat 1 · Player B'), findsOneWidget);
          expect(find.text('Seat 2 · Player A'), findsOneWidget);
          final activeSeatCard = find.ancestor(
            of: find.text('At the table'),
            matching: find.byType(Card),
          );
          expect(activeSeatCard, findsOneWidget);
          expect(
            find.descendant(
              of: activeSeatCard,
              matching: find.text('Seat 2 · Player A'),
            ),
            findsOneWidget,
          );
          final activeSeatHighlight = tester.widget<AnimatedContainer>(
            find.byKey(const ValueKey('shared-points-seat-player-a')),
          );
          expect(
            activeSeatHighlight.duration,
            const Duration(milliseconds: 240),
          );
          await tester.pageBack();
          await tester.pumpAndSettle();
          realtime.controller.add(
            _pointsSnapshot(frameBoundary: false, turnIndex: 1),
          );
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(const ValueKey('shared-readonly-scoreboard')),
          );
          await tester.pumpAndSettle();
          final nextActiveSeatCard = find.ancestor(
            of: find.text('At the table'),
            matching: find.byType(Card),
          );
          expect(nextActiveSeatCard, findsOneWidget);
          expect(
            find.descendant(
              of: nextActiveSeatCard,
              matching: find.text('Seat 1 · Player B'),
            ),
            findsOneWidget,
          );
        }
      }
    },
  );

  testWidgets(
    'Points fixed seat order survives shared snapshot restoration after scores change',
    (tester) async {
      final openingState = _pointsSnapshot(frameBoundary: false)
          .canonicalState!;

      Future<void> openScoreboard(
        Map<String, dynamic> state, {
        required int sequence,
      }) async {
        await tester.pumpWidget(
          MaterialApp(
            home: SharedLiveGameplayScreen(
              accountId: 'player-a',
              matchId: 'match-id',
              matches: LiveMatchRepository(_Transport()),
              realtime: _Realtime(
                _snapshot(
                  mode: LiveGameMode.points,
                  sequence: sequence,
                  canonicalState: state,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('shared-readonly-scoreboard')),
        );
        await tester.pumpAndSettle();
      }

      await openScoreboard(openingState, sequence: 5);
      expect(find.text('Seat 1 · Player B'), findsOneWidget);
      expect(find.text('Seat 2 · Player A'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Model a reconnect/restore: the server snapshot has new frame scores,
      // monetary balances, ranking order and active player, while the original
      // opening seat assignment remains immutable.
      final restoredState = Map<String, dynamic>.from(openingState);
      final restoredLedger = Map<String, dynamic>.from(
        openingState['ledger']! as Map,
      );
      restoredLedger['frameOrder'] = ['player-a', 'player-b'];
      restoredLedger['currentFrameScores'] = {'player-a': 56, 'player-b': 12};
      restoredLedger['players'] = [
        {'id': 'player-a', 'name': 'Player A', 'active': true, 'balance': 500},
        {'id': 'player-b', 'name': 'Player B', 'active': true, 'balance': -500},
      ];
      restoredState['ledger'] = restoredLedger;
      restoredState['turnOrder'] = ['player-a', 'player-b'];
      restoredState['turnIndex'] = 0;

      await openScoreboard(restoredState, sequence: 6);
      final seatOne = find.text('Seat 1 · Player B');
      final seatTwo = find.text('Seat 2 · Player A');
      expect(seatOne, findsOneWidget);
      expect(seatTwo, findsOneWidget);
      expect(
        tester.getTopLeft(seatOne).dy,
        lessThan(tester.getTopLeft(seatTwo).dy),
      );
      expect(find.text('+500'), findsOneWidget);
      expect(find.text('−500'), findsOneWidget);

      final activeCard = find.ancestor(
        of: find.text('At the table'),
        matching: find.byType(Card),
      );
      expect(activeCard, findsOneWidget);
      expect(
        find.descendant(of: activeCard, matching: seatTwo),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('starting a shared lobby routes into shared gameplay', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    final transport = _Transport();
    final repository = LiveMatchRepository(transport);
    final realtime = _Realtime(_snapshot(status: LiveMatchStatus.joining));
    await tester.pumpWidget(
      MaterialApp(
        home: LiveMatchLobbyScreen(
          accountId: 'player-a',
          matches: repository,
          realtime: realtime,
        ),
      ),
    );

    await tester.ensureVisible(find.text('Request to join'));
    await tester.tap(find.text('Request to join'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Start match'));
    await tester.tap(find.text('Start match'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(SharedLiveGameplayScreen), findsOneWidget);
    expect(transport.started, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('live canonical updates render and one pot submits one command', (
    tester,
  ) async {
    final transport = _Transport();
    final repository = LiveMatchRepository(transport);
    final realtime = _StreamingRealtime();
    await tester.pumpWidget(
      MaterialApp(
        home: SharedLiveGameplayScreen(
          accountId: 'player-a',
          matchId: 'match-id',
          matches: repository,
          realtime: realtime,
        ),
      ),
    );
    realtime.controller.add(_snapshot(sequence: 4));
    await tester.pump();
    expect(find.text('0 · 0 frames'), findsNWidgets(2));

    realtime.controller.add(_snapshot(sequence: 5, firstScore: 15));
    await tester.pump();
    expect(find.text('15 · 0 frames'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('shared-pot-red')));
    await tester.tap(find.byKey(const ValueKey('shared-pot-red')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 25));
    expect(transport.appendCalls, hasLength(1));
    final append = transport.appendCalls.single;
    expect(append['expected_sequence'], 5);
    expect(
      append['idempotency_key'],
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ),
      ),
    );
    expect(append['payload'], {'type': 'pot', 'ball': 'red'});
    await realtime.controller.close();
    expect(tester.takeException(), isNull);
  });

  testWidgets('shared Quick Scoring appends numerical totals and shows lead', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final transport = _Transport();
    final realtime = _StreamingRealtime();
    final state = {
      'status': 'live',
      'quickScoring': true,
      'playerIds': ['player-a', 'player-b'],
      'frameNumber': 1,
      'frameWins': [0, 0],
      'frame': {
        'scores': [0, 0],
        'strikerSlot': 0,
        'pending': 'none',
        'redsRemaining': 15,
      },
    };
    await tester.pumpWidget(
      MaterialApp(
        home: SharedLiveGameplayScreen(
          accountId: 'player-a',
          matchId: 'match-id',
          matches: LiveMatchRepository(transport),
          realtime: realtime,
        ),
      ),
    );
    realtime.controller.add(_snapshot(canonicalState: state));
    await tester.pumpAndSettle();

    expect(find.text('Scores Level'), findsOneWidget);
    expect(find.byKey(const ValueKey('shared-pot-red')), findsNothing);
    expect(find.text('Safety'), findsNothing);
    expect(find.text('Miss'), findsNothing);
    await tester.ensureVisible(
      find.byKey(const ValueKey('quick-select-side-1')),
    );
    await tester.tap(find.byKey(const ValueKey('quick-select-side-1')));
    await tester.pump();
    for (final digit in ['1', '2']) {
      await tester.ensureVisible(find.byKey(ValueKey('quick-key-$digit')));
      await tester.tap(find.byKey(ValueKey('quick-key-$digit')));
      await tester.pump();
    }
    expect(find.text('12'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('quick-add-points')));
    await tester.tap(find.byKey(const ValueKey('quick-add-points')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 25));

    expect(transport.appendCalls, hasLength(1));
    expect(transport.appendCalls.single['payload'], {
      'type': 'quick_add_points',
      'side': 1,
      'points': 12,
    });
    expect(transport.appendCalls.single['expected_sequence'], 1);

    final leadingState = Map<String, dynamic>.from(state);
    leadingState['frame'] = {
      ...Map<String, dynamic>.from(state['frame']! as Map),
      'scores': [0, 12],
    };
    realtime.controller.add(
      _snapshot(sequence: 2, canonicalState: leadingState),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('quick-score-1'))).data,
      '12',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('quick-score-lead'))).data,
      'Player 2 leading by 12 points',
    );
    expect(tester.takeException(), isNull);

    await realtime.controller.close();
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
  });

  testWidgets(
    'shared Standard Snookered and escape controls submit audited actions',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final transport = _Transport();
      final realtime = _Realtime(
        _snapshot(
          canonicalState: {
            'status': 'live',
            'playerIds': ['player-a', 'player-b'],
            'frameNumber': 1,
            'frameWins': [0, 0],
            'frame': {
              'scores': [0, 0],
              'strikerSlot': 0,
              'pending': 'none',
              'snookerInPlay': true,
            },
          },
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: SharedLiveGameplayScreen(
            accountId: 'player-a',
            matchId: 'match-id',
            matches: LiveMatchRepository(transport),
            realtime: realtime,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Snookered'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('shared-snooker-failed-escape')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm foul'));
      await tester.pumpAndSettle();
      expect(transport.appendCalls, hasLength(1));
      final payload = Map<String, dynamic>.from(
        transport.appendCalls.single['payload'] as Map,
      );
      expect(payload['type'], 'foul');
      expect(payload['escapeAttempt'], isTrue);
      expect(payload['andMiss'], isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('shared Standard screen records a snooker laid by scorer', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final transport = _Transport();
    await tester.pumpWidget(
      MaterialApp(
        home: SharedLiveGameplayScreen(
          accountId: 'player-a',
          matchId: 'match-id',
          matches: LiveMatchRepository(transport),
          realtime: _Realtime(_snapshot()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('shared-snooker-mark-snookered')),
    );
    await tester.pumpAndSettle();
    expect(transport.appendCalls, hasLength(1));
    expect(transport.appendCalls.single['payload'], {'type': 'snooker_laid'});
  });

  testWidgets('viewer receives no scoring controls', (tester) async {
    final repository = LiveMatchRepository(_Transport());
    await tester.pumpWidget(
      MaterialApp(
        home: SharedLiveGameplayScreen(
          accountId: 'viewer',
          matchId: 'match-id',
          matches: repository,
          realtime: _Realtime(
            _snapshot(
              participantId: 'viewer',
              participantRole: LiveParticipantRole.viewer,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('shared-live-access-status')),
      findsOneWidget,
    );
    expect(find.text('Scoring controls'), findsNothing);
    expect(find.byKey(const ValueKey('shared-pot-red')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Points rates and frame decisions are manager-only and boundary-only',
    (tester) async {
      final transport = _Transport();
      final repository = LiveMatchRepository(transport);
      final realtime = _StreamingRealtime();
      await tester.pumpWidget(
        MaterialApp(
          home: SharedLiveGameplayScreen(
            accountId: 'player-a',
            matchId: 'match-id',
            matches: repository,
            realtime: realtime,
          ),
        ),
      );
      realtime.controller.add(_pointsSnapshot(frameBoundary: true));
      await tester.pump();
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('points-change-rates')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('points-start-next-frame')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('points-end-match')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('points-change-rates')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), '3000');
      await tester.enterText(find.byType(TextField).at(1), '8');
      await tester.tap(find.text('Apply next frame'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(transport.appendCalls, hasLength(1));
      final command = transport.appendCalls.single['payload'] as Map;
      expect(command, {
        'type': 'change_rates',
        'pointValueMinor': 3000,
        'tPerPlayer': 8,
      });
      expect(command.containsKey('currency'), isFalse);
      await realtime.controller.close();
    },
  );

  testWidgets(
    'shared Points locks T after its single prospective rate change',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final realtime = _StreamingRealtime();
      await tester.pumpWidget(
        MaterialApp(
          home: SharedLiveGameplayScreen(
            accountId: 'player-a',
            matchId: 'match-id',
            matches: LiveMatchRepository(_Transport()),
            realtime: realtime,
          ),
        ),
      );
      realtime.controller.add(
        _pointsSnapshot(frameBoundary: true, tRateChangeUsed: true),
      );
      await tester.pump();
      await tester.ensureVisible(
        find.byKey(const ValueKey('points-change-rates')),
      );
      await tester.tap(find.byKey(const ValueKey('points-change-rates')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).first).enabled,
        isNot(false),
      );
      expect(
        tester.widget<TextField>(find.byType(TextField).last).enabled,
        isFalse,
      );
      expect(
        find.text('One prospective T-rate change is allowed per match.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('Points queued joins and departures use the atomic role APIs', (
    tester,
  ) async {
    final transport = _Transport();
    final repository = LiveMatchRepository(transport);
    final realtime = _StreamingRealtime();
    await tester.pumpWidget(
      MaterialApp(
        home: SharedLiveGameplayScreen(
          accountId: 'player-a',
          matchId: 'match-id',
          matches: repository,
          realtime: realtime,
        ),
      ),
    );
    realtime.controller.add(
      _pointsSnapshot(frameBoundary: true, includePendingPlayer: true),
    );
    await tester.pump();

    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('points-boundary-approve-player-c')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Approve as Player'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(transport.approvalCalls, hasLength(1));
    expect(transport.approvalCalls.single['role'], 'participant');
    expect(transport.approvalCalls.single['idempotency_key'], isA<String>());

    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('points-depart-player-b')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(transport.roleCalls, hasLength(1));
    expect(transport.roleCalls.single['user_id'], 'player-b');
    expect(transport.roleCalls.single['role'], 'viewer');
    expect(transport.roleCalls.single['idempotency_key'], isA<String>());
    await realtime.controller.close();
  });

  testWidgets('Points final bill submits exact minor units in match currency', (
    tester,
  ) async {
    final transport = _Transport()..readResponse = _completedPointsResponse();
    final realtime = _StreamingRealtime();
    await tester.pumpWidget(
      MaterialApp(
        home: SharedLiveGameplayScreen(
          accountId: 'player-a',
          matchId: 'match-id',
          matches: LiveMatchRepository(transport),
          realtime: realtime,
        ),
      ),
    );
    realtime.controller.add(_pointsSnapshot(frameBoundary: true));
    await tester.pump();
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('points-end-match')));
    await tester.pumpAndSettle();
    expect(find.text('Amount (PKR)'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('points-final-bill-field')),
      '12.34',
    );
    await tester.tap(find.byKey(const ValueKey('points-final-bill-submit')));
    await tester.pumpAndSettle();

    expect(transport.appendCalls, hasLength(1));
    final append = transport.appendCalls.single;
    expect(append['expected_sequence'], 5);
    expect(append['payload'], {
      'type': 'end_match',
      'clubBillMinorUnits': 1234,
    });
    expect((append['payload'] as Map).containsKey('currency'), isFalse);
    expect(find.text('Final settlement'), findsOneWidget);
    expect(find.text('Actual bill'), findsOneWidget);
    expect(find.text('PKR 12.34'), findsWidgets);
    expect(find.text('Seat 1 · Player B'), findsOneWidget);
    expect(find.text('Seat 2 · Player A'), findsNothing);
    expect(find.text('−12'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('shared-points-final-settlement')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('shared-points-final-settlement')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Final settlement'), findsOneWidget);
    await realtime.controller.close();
  });

  testWidgets('cancelling Points final bill does not append a command', (
    tester,
  ) async {
    final transport = _Transport();
    final realtime = _StreamingRealtime();
    await tester.pumpWidget(
      MaterialApp(
        home: SharedLiveGameplayScreen(
          accountId: 'player-a',
          matchId: 'match-id',
          matches: LiveMatchRepository(transport),
          realtime: realtime,
        ),
      ),
    );
    realtime.controller.add(_pointsSnapshot(frameBoundary: true));
    await tester.pump();
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('points-end-match')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('points-final-bill-cancel')));
    await tester.pumpAndSettle();
    expect(transport.appendCalls, isEmpty);
    await realtime.controller.close();
  });

  testWidgets('malformed and negative Points club bill values are rejected', (
    tester,
  ) async {
    final transport = _Transport();
    final realtime = _StreamingRealtime();
    await tester.pumpWidget(
      MaterialApp(
        home: SharedLiveGameplayScreen(
          accountId: 'player-a',
          matchId: 'match-id',
          matches: LiveMatchRepository(transport),
          realtime: realtime,
        ),
      ),
    );
    realtime.controller.add(_pointsSnapshot(frameBoundary: true));
    await tester.pump();
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('points-end-match')));
    await tester.pumpAndSettle();

    final billField = find.byKey(const ValueKey('points-final-bill-field'));
    for (final invalid in ['not-money', '-1.00']) {
      await tester.enterText(billField, invalid);
      await tester.tap(find.byKey(const ValueKey('points-final-bill-submit')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Enter a non-negative PKR amount with no more than 2 decimal places.',
        ),
        findsOneWidget,
      );
      expect(transport.appendCalls, isEmpty);
    }
    await tester.tap(find.byKey(const ValueKey('points-final-bill-cancel')));
    await tester.pumpAndSettle();
    await realtime.controller.close();
  });

  testWidgets(
    'Points boundary controls are hidden mid-frame and from non-managers',
    (tester) async {
      final realtime = _StreamingRealtime();
      await tester.pumpWidget(
        MaterialApp(
          home: SharedLiveGameplayScreen(
            accountId: 'player-a',
            matchId: 'match-id',
            matches: LiveMatchRepository(_Transport()),
            realtime: realtime,
          ),
        ),
      );
      realtime.controller.add(_pointsSnapshot(frameBoundary: false));
      await tester.pump();
      expect(find.byKey(const ValueKey('points-change-rates')), findsNothing);

      realtime.controller.add(
        _pointsSnapshot(frameBoundary: true, managerId: 'other-manager'),
      );
      await tester.pump();
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('points-change-rates')), findsNothing);
      expect(
        find.byKey(const ValueKey('shared-live-access-status')),
        findsOneWidget,
      );
      await realtime.controller.close();
    },
  );

  testWidgets('foul and miss controls send the explicit referee incident', (
    tester,
  ) async {
    final transport = _Transport();
    await tester.pumpWidget(
      MaterialApp(
        home: SharedLiveGameplayScreen(
          accountId: 'player-a',
          matchId: 'match-id',
          matches: LiveMatchRepository(transport),
          realtime: _Realtime(_snapshot()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shared-foul-and-miss')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm foul'));
    await tester.pumpAndSettle();

    expect(transport.appendCalls, hasLength(1));
    expect(transport.appendCalls.single['payload'], {
      'type': 'foul',
      'kind': 'failedToHitBallOn',
      'ballInvolved': null,
      'cueBallOff': false,
      'objectBallsOff': <String>[],
      'ballsPotted': <String>[],
      'andMiss': true,
      'freeBallTaken': null,
      'escapeAttempt': false,
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets('pending foul decisions expose replace and free ball choices', (
    tester,
  ) async {
    final transport = _Transport();
    await tester.pumpWidget(
      MaterialApp(
        home: SharedLiveGameplayScreen(
          accountId: 'player-a',
          matchId: 'match-id',
          matches: LiveMatchRepository(transport),
          realtime: _Realtime(
            _snapshot(
              canonicalState: {
                'status': 'live',
                'playerIds': ['player-a', 'player-b'],
                'frame': {
                  'scores': [4, 0],
                  'strikerSlot': 0,
                  'pending': 'miss_resolution',
                  'replaceFrom': <String, Object?>{},
                },
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(find.text('Opponent plays current lie'), findsOneWidget);
    expect(find.text('Replace and striker plays again'), findsOneWidget);
    await tester.tap(find.text('Replace and striker plays again'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    expect(transport.appendCalls.single['payload'], {
      'type': 'miss_resolution',
      'choice': 'replaceAndStrikerPlaysAgain',
    });
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    expect(tester.takeException(), isNull);
  });

  test(
    'Shootout scheduler deadline uses canonical timeout and match deadline',
    () {
      expect(
        shootoutTickDeadlineMilliseconds({
          'status': 'live',
          'startedAtMs': 1000,
          'durationMinutes': 1,
          'shotStartedAtMs': 2000,
          'transitionUntilMs': null,
          'snooker': {
            'frame': {'pending': 'none'},
          },
        }),
        17000,
      );
      expect(
        shootoutTickDeadlineMilliseconds({
          'status': 'live',
          'startedAtMs': 1000,
          'durationMinutes': 1,
          'shotStartedAtMs': null,
          'transitionUntilMs': 3000,
          'snooker': {
            'frame': {'pending': 'none'},
          },
        }),
        18000,
      );
    },
  );

  testWidgets('Shootout sends its first tick at the canonical deadline', (
    tester,
  ) async {
    final transport = _Transport();
    final repository = LiveMatchRepository(transport);
    final realtime = _StreamingRealtime();
    final now = DateTime.now().millisecondsSinceEpoch;
    await tester.pumpWidget(
      MaterialApp(
        home: SharedLiveGameplayScreen(
          accountId: 'player-a',
          matchId: 'match-id',
          matches: repository,
          realtime: realtime,
        ),
      ),
    );
    realtime.controller.add(_shootoutSnapshot(now));
    await tester.pump();
    await tester.pump(const Duration(seconds: 14));
    expect(transport.appendCalls, isEmpty);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(transport.appendCalls, hasLength(1));
    expect(transport.appendCalls.single['payload'], {'type': 'tick'});
    await realtime.controller.close();
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    expect(tester.takeException(), isNull);
  });
}

class _Transport implements LiveMatchTransport {
  bool started = false;
  Map<String, dynamic>? readResponse;
  final appendCalls = <Map<String, Object?>>[];
  final approvalCalls = <Map<String, Object?>>[];
  final roleCalls = <Map<String, Object?>>[];

  @override
  Future<Map<String, dynamic>> post(Map<String, Object?> body) async {
    switch (body['action']) {
      case 'read':
        if (readResponse == null) {
          throw StateError('No read fixture was configured.');
        }
        return readResponse!;
      case 'list_mine':
        return {'matches': []};
      case 'join':
        return {
          'match_id': 'match-id',
          'participant_id': 'player-a-participant',
          'approval_status': 'approved',
          'duplicate': false,
        };
      case 'start':
        started = true;
        return {'match_id': 'match-id', 'sequence_no': 2};
      case 'append_event':
        appendCalls.add(Map<String, Object?>.from(body));
        return {
          'match_id': 'match-id',
          'sequence_no': 6,
          'event_id': 'event-6',
        };
      case 'approve_join':
        approvalCalls.add(Map<String, Object?>.from(body));
        return {
          'match_id': 'match-id',
          'sequence_no': 6,
          'event_id': 'event-6',
        };
      case 'set_role':
        roleCalls.add(Map<String, Object?>.from(body));
        return {
          'match_id': 'match-id',
          'sequence_no': 6,
          'event_id': 'event-6',
        };
      default:
        throw StateError('Unexpected request ${body['action']}');
    }
  }
}

class _Realtime implements LiveMatchRealtime {
  _Realtime(this.snapshot);
  final LiveMatchSnapshot snapshot;
  @override
  SupabaseClient get client => throw UnimplementedError();
  @override
  LiveMatchRepository get matches => throw UnimplementedError();
  @override
  Stream<LiveMatchSnapshot> watch(String matchId) => Stream.value(snapshot);
}

class _StreamingRealtime implements LiveMatchRealtime {
  final controller = StreamController<LiveMatchSnapshot>();
  @override
  SupabaseClient get client => throw UnimplementedError();
  @override
  LiveMatchRepository get matches => throw UnimplementedError();
  @override
  Stream<LiveMatchSnapshot> watch(String matchId) => controller.stream;
}

LiveMatchSnapshot _snapshot({
  LiveGameMode mode = LiveGameMode.standardSnooker,
  int sequence = 1,
  int firstScore = 0,
  LiveMatchStatus status = LiveMatchStatus.live,
  String participantId = 'player-a',
  LiveParticipantRole participantRole = LiveParticipantRole.scorer,
  Map<String, dynamic>? canonicalState,
}) => LiveMatchSnapshot(
  id: 'match-id',
  creatorId: 'player-a',
  managerId: 'player-a',
  mode: mode,
  status: status,
  settings: const {},
  initialSnapshot: const {},
  sequence: sequence,
  joinOpen: true,
  participants: [
    LiveMatchParticipant(
      id: '$participantId-participant',
      userId: participantId,
      role: participantRole,
      approvalStatus: LiveApprovalStatus.approved,
      joinedAt: DateTime.utc(2026),
    ),
  ],
  events: const [],
  canonicalState:
      canonicalState ??
      (status == LiveMatchStatus.joining
          ? null
          : {
              'status': status.name,
              'playerIds': ['player-a', 'player-b'],
              'frameNumber': 1,
              'frameWins': [0, 0],
              'frame': {
                'scores': [firstScore, 0],
                'strikerSlot': 0,
                'pending': 'none',
              },
            }),
);

LiveMatchSnapshot _shootoutSnapshot(int now) => LiveMatchSnapshot(
  id: 'match-id',
  creatorId: 'player-a',
  managerId: 'player-a',
  mode: LiveGameMode.shootout,
  status: LiveMatchStatus.live,
  settings: const {},
  initialSnapshot: const {},
  sequence: 5,
  joinOpen: true,
  participants: [
    LiveMatchParticipant(
      id: 'player-a-participant',
      userId: 'player-a',
      role: LiveParticipantRole.scorer,
      approvalStatus: LiveApprovalStatus.approved,
      joinedAt: DateTime.utc(2026),
    ),
  ],
  events: const [],
  canonicalState: {
    'status': 'live',
    'startedAtMs': now,
    'durationMinutes': null,
    'shotStartedAtMs': now,
    'transitionUntilMs': null,
    'snooker': {
      'frame': {
        'pending': 'none',
        'scores': [0, 0],
      },
      'playerIds': ['player-a', 'player-b'],
      'frameWins': [0, 0],
    },
  },
);

LiveMatchSnapshot _pointsSnapshot({
  required bool frameBoundary,
  int turnIndex = 0,
  bool includePendingPlayer = false,
  String managerId = 'player-a',
  bool tRateChangeUsed = false,
}) => LiveMatchSnapshot(
  id: 'match-id',
  creatorId: 'player-a',
  managerId: managerId,
  mode: LiveGameMode.points,
  status: LiveMatchStatus.live,
  settings: const {},
  initialSnapshot: const {},
  sequence: 5,
  joinOpen: true,
  participants: [
    for (final id in [
      'player-a',
      'player-b',
      if (includePendingPlayer) 'player-c',
    ])
      LiveMatchParticipant(
        id: '$id-participant',
        userId: id,
        role: LiveParticipantRole.participant,
        approvalStatus: id == 'player-c'
            ? LiveApprovalStatus.pending
            : LiveApprovalStatus.approved,
        joinedAt: DateTime.utc(2026),
      ),
  ],
  events: const [],
  canonicalState: {
    'status': 'live',
    'events': const [],
    'turnOrder': ['player-a', 'player-b'],
    'turnIndex': turnIndex,
    'ledger': {
      'frameBoundary': frameBoundary,
      'frame': 1,
      'currency': 'PKR',
      'pointValueMinor': 2000,
      'tPerPlayer': 5,
      'tDeductionChanged': tRateChangeUsed,
      'tBalance': 0,
      'seatOrder': ['player-b', 'player-a'],
      'seatNumbers': {'player-b': 1, 'player-a': 2},
      'matchEnded': false,
      'players': [
        {'id': 'player-a', 'name': 'Player A', 'active': true, 'balance': 0},
        {'id': 'player-b', 'name': 'Player B', 'active': true, 'balance': 0},
      ],
      'currentFrameScores': {'player-a': 0, 'player-b': 0},
    },
    'table': {
      'status': 'live',
      'playerIds': ['points-table-striker', 'points-table-opponent'],
      'frame': {
        'scores': [0, 0],
        'strikerSlot': 0,
        'pending': 'none',
        'redsRemaining': 15,
      },
    },
  },
);

Map<String, dynamic> _completedPointsResponse() {
  final state = Map<String, dynamic>.from(
    _pointsSnapshot(frameBoundary: true).canonicalState!,
  );
  final ledger = Map<String, dynamic>.from(state['ledger'] as Map);
  ledger['matchEnded'] = true;
  state['status'] = 'completed';
  state['ledger'] = ledger;
  state['clubBillMinorUnits'] = 1234;
  state['clubBillCurrency'] = 'PKR';
  state['clubBillAllocation'] = {
    'currencyCode': 'PKR',
    'billMinorUnits': 1234,
    'amountDueByPlayer': {'player-b': 1234, 'player-a': 0},
    'playerDetails': {
      'player-b': {
        'originalDeficit': 3000,
        'creditOffset': 0,
        'discount': 1766,
        'shortfall': 0,
        'amountDue': 1234,
      },
    },
    'totalDeficits': 3000,
    'creditsApplied': 0,
    'totalDiscount': 1766,
    'totalShortfall': 0,
  };
  return {
    'match': {
      'id': 'match-id',
      'created_by': 'player-a',
      'manager_id': 'player-a',
      'game_mode': 'points',
      'status': 'completed',
      'settings': {},
      'initial_snapshot': {},
      'sequence_no': 6,
      'join_open': false,
    },
    'participants': [
      for (final id in ['player-a', 'player-b'])
        {
          'id': '$id-participant',
          'user_id': id,
          'role': 'participant',
          'approval_status': 'approved',
          'joined_at': DateTime.utc(2026).toIso8601String(),
        },
    ],
    'events': [],
    'state': state,
  };
}
