class FriendProfile {
  const FriendProfile({
    required this.id,
    required this.potiqId,
    required this.username,
    required this.displayName,
    this.avatarUrl,
    this.avatarId = 'cue_01',
  });

  final String id;
  final String potiqId;
  final String username;
  final String displayName;
  final String? avatarUrl;
  final String avatarId;
}

String normalizeFriendsSearchQuery(String query) {
  final trimmed = query.trim();
  return trimmed.startsWith('@') ? trimmed.substring(1).trim() : trimmed;
}

class FriendRequest {
  const FriendRequest({
    required this.id,
    required this.profile,
    required this.isIncoming,
    required this.createdAt,
  });

  final String id;
  final FriendProfile profile;
  final bool isIncoming;
  final DateTime createdAt;
}

/// A privacy-filtered completed match event returned for the authenticated
/// player's Friends activity feed.
class FriendActivityItem {
  const FriendActivityItem({
    required this.id,
    required this.playerName,
    required this.gameMode,
    required this.completedAt,
  });

  final String id;
  final String playerName;
  final String gameMode;
  final DateTime completedAt;

  String get modeLabel => switch (gameMode) {
    'snooker_standard' => 'Standard Snooker',
    'snooker_doubles_v1' || 'snooker_doubles_v2' => 'Doubles Snooker',
    'century' => 'Century',
    'team_century' => 'Team Century',
    'shootout' => 'Shootout',
    'points' => 'Points Mode',
    _ => 'Completed match',
  };

  factory FriendActivityItem.fromJson(Map<String, dynamic> json) =>
      FriendActivityItem(
        id: json['activity_id'] as String,
        playerName: json['player_name'] as String? ?? 'A friend',
        gameMode: json['game_mode'] as String? ?? '',
        completedAt: DateTime.parse(json['completed_at'] as String).toLocal(),
      );
}

abstract interface class FriendsRepository {
  Future<List<FriendProfile>> searchPlayers(String query);
  Future<List<FriendProfile>> listFriends();
  Future<List<FriendRequest>> listRequests({required bool incoming});
  Future<void> sendRequest(String userId);
  Future<void> respondToRequest(String requestId, {required bool accept});
  Future<void> cancelRequest(String userId);
  Future<void> removeFriend(String userId);
  Future<List<FriendProfile>> listBlockedPlayers();
  Future<void> blockPlayer(String userId);
  Future<void> unblockPlayer(String userId);
  Future<PlayerVisibility> loadVisibility();
  Future<void> updateVisibility(PlayerVisibility visibility);
  Future<List<FriendActivityItem>> listActivity({int limit = 50});
}

/// Optional identity capability for repositories that can return the current
/// authenticated player's server-assigned public identity.
abstract interface class FriendsIdentityRepository {
  Future<FriendProfile?> loadCurrentProfile();
}

enum VisibilityLevel { public, friends, private }

class PlayerVisibility {
  const PlayerVisibility({
    this.matchResults = VisibilityLevel.friends,
    this.statistics = VisibilityLevel.friends,
    this.rankings = VisibilityLevel.public,
    this.profile = VisibilityLevel.public,
    this.activity = VisibilityLevel.friends,
  });

  final VisibilityLevel matchResults;
  final VisibilityLevel statistics;
  final VisibilityLevel rankings;
  final VisibilityLevel profile;
  final VisibilityLevel activity;

  PlayerVisibility copyWith({
    VisibilityLevel? matchResults,
    VisibilityLevel? statistics,
    VisibilityLevel? rankings,
    VisibilityLevel? profile,
    VisibilityLevel? activity,
  }) => PlayerVisibility(
    matchResults: matchResults ?? this.matchResults,
    statistics: statistics ?? this.statistics,
    rankings: rankings ?? this.rankings,
    profile: profile ?? this.profile,
    activity: activity ?? this.activity,
  );

  factory PlayerVisibility.fromJson(Map<String, dynamic> json) =>
      PlayerVisibility(
        matchResults: _level(json['match_results_visibility']),
        statistics: _level(json['statistics_visibility']),
        rankings: _level(json['rankings_visibility']),
        profile: _level(json['profile_visibility']),
        activity: _level(json['activity_visibility']),
      );

  Map<String, String> toRpcArgs() => {
    'results': matchResults.name,
    'statistics': statistics.name,
    'rankings': rankings.name,
    'profile': profile.name,
    'activity': activity.name,
  };

  static VisibilityLevel _level(Object? raw) {
    for (final level in VisibilityLevel.values) {
      if (level.name == raw) return level;
    }
    return VisibilityLevel.private;
  }
}

class FriendsServiceException implements Exception {
  const FriendsServiceException(this.message);
  final String message;
  @override
  String toString() => message;
}
