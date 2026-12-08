import 'package:cueiq_mobile/features/friends/friends_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Friends search trims one username marker without changing the query',
    () {
      expect(normalizeFriendsSearchQuery('  @CuePlayer  '), 'CuePlayer');
      expect(normalizeFriendsSearchQuery('CuePlayer'), 'CuePlayer');
      expect(normalizeFriendsSearchQuery('@@CuePlayer'), '@CuePlayer');
    },
  );

  test('visibility settings round-trip the Supabase representation', () {
    const visibility = PlayerVisibility(
      matchResults: VisibilityLevel.private,
      statistics: VisibilityLevel.public,
      rankings: VisibilityLevel.friends,
      profile: VisibilityLevel.private,
      activity: VisibilityLevel.public,
    );

    expect(
      PlayerVisibility.fromJson({
        'match_results_visibility': 'private',
        'statistics_visibility': 'public',
        'rankings_visibility': 'friends',
        'profile_visibility': 'private',
        'activity_visibility': 'public',
      }).toRpcArgs(),
      visibility.toRpcArgs(),
    );
  });

  test('unknown persisted visibility fails closed to private', () {
    final visibility = PlayerVisibility.fromJson({
      'match_results_visibility': 'invalid',
      'statistics_visibility': null,
      'rankings_visibility': 'public',
      'profile_visibility': 'friends',
      'activity_visibility': 'private',
    });

    expect(visibility.matchResults, VisibilityLevel.private);
    expect(visibility.statistics, VisibilityLevel.private);
    expect(visibility.rankings, VisibilityLevel.public);
  });

  test('activity item maps only its privacy-filtered display fields', () {
    final item = FriendActivityItem.fromJson({
      'activity_id': 'event-1',
      'player_name': 'A friend',
      'game_mode': 'snooker_doubles_v2',
      'completed_at': '2026-12-05T15:30:00Z',
    });

    expect(item.id, 'event-1');
    expect(item.playerName, 'A friend');
    expect(item.modeLabel, 'Doubles Snooker');
    expect(item.completedAt.isUtc, isFalse);
  });

  test('shared activity labels cover the remotely supported game modes', () {
    const labels = {
      'snooker_standard': 'Standard Snooker',
      'snooker_doubles_v1': 'Doubles Snooker',
      'snooker_doubles_v2': 'Doubles Snooker',
      'century': 'Century',
      'team_century': 'Team Century',
      'shootout': 'Shootout',
      'points': 'Points Mode',
    };

    for (final entry in labels.entries) {
      final item = FriendActivityItem(
        id: 'activity-${entry.key}',
        playerName: 'A friend',
        gameMode: entry.key,
        completedAt: DateTime.utc(2026, 12, 5),
      );
      expect(item.modeLabel, entry.value, reason: entry.key);
    }

    final unknown = FriendActivityItem(
      id: 'activity-unknown',
      playerName: 'A friend',
      gameMode: 'unavailable_mode',
      completedAt: DateTime.utc(2026, 12, 5),
    );
    expect(unknown.modeLabel, 'Completed match');
  });
}
