import 'dart:io';

import 'package:cueiq_mobile/features/doubles/data/doubles_records.dart';
import 'package:cueiq_mobile/features/doubles/data/doubles_repository.dart';
import 'package:cueiq_mobile/features/doubles/data/doubles_store.dart';
import 'package:cueiq_mobile/features/doubles/domain/doubles_state.dart';
import 'package:cueiq_mobile/features/doubles/domain/doubles_stats.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_actions.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_ball.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('undo restores the score and a new store reopens the same history', () async {
    final directory = await Directory.systemTemp.createTemp('potiq-doubles-');
    final repository = LocalDoublesRepository(
      v1: DoublesStore(root: Directory('${directory.path}/v1')),
      v2: DoublesStore(root: Directory('${directory.path}/v2')),
    );
    final started = await repository.startMatch(
      createdBy: 'player-1',
      mode: DoublesMode.v1,
      bestOf: 11,
      players: const [
        DoublesPlayer(slot: 0, displayName: 'Alex', isGuest: false, userId: 'player-1'),
        DoublesPlayer(slot: 1, displayName: 'A2', isGuest: true),
        DoublesPlayer(slot: 2, displayName: 'B1', isGuest: true),
        DoublesPlayer(slot: 3, displayName: 'B2', isGuest: true),
      ],
    );
    final scored = (await repository.commit(started, const PotBall(SnookerBall.red))).match!;
    expect(scored.state.frame.scores, [1, 0]);
    final rejected = await repository.commit(scored, const PotBall(SnookerBall.red));
    expect(rejected.match, isNull);
    expect((await repository.getMatch(started.id))!.events, hasLength(1));

    final undone = (await repository.undo(scored)).match!;
    expect(undone.state.frame.scores, [0, 0]);
    expect(undone.state.frame.reds, 15);
    expect(undone.events, hasLength(2));
    expect(undone.events.last.undoesEventId, scored.events.single.id);

    final reopened = LocalDoublesRepository(
      v1: DoublesStore(root: Directory('${directory.path}/v1')),
      v2: DoublesStore(root: Directory('${directory.path}/v2')),
    );
    final loaded = await reopened.getMatch(started.id);
    expect(loaded!.state.frame.reds, 15);
    expect(loaded.events.last.isUndo, isTrue);

    final v2 = await repository.startMatch(
      createdBy: 'player-1',
      mode: DoublesMode.v2,
      bestOf: 1,
      players: started.players,
    );
    await repository.commit(v2, const PotBall(SnookerBall.red));
    expect(await repository.listMatches('player-1', DoublesMode.v1), hasLength(1));
    expect((await repository.listMatches('player-1', DoublesMode.v2)).single.mode, DoublesMode.v2);
    final stats = DoublesStatistics.fromMatches(await repository.listMatches('player-1', DoublesMode.v2), 'player-1');
    expect(stats.pots, 1);
    expect(stats.pointsScored, 1);
    final v1Stats = DoublesStatistics.fromMatches(await reopened.listMatches('player-1', DoublesMode.v1), 'player-1');
    expect(v1Stats.pots, 0);
  });
}
