import 'package:supabase_flutter/supabase_flutter.dart';

enum PotIQRankingCategory {
  standardSnooker('standard_snooker', 'Standard Snooker'),
  doublesV1('doubles_v1', 'Doubles V1'),
  doublesV2('doubles_v2', 'Doubles V2'),
  century('century', 'Century'),
  teamCentury('team_century', 'Team Century'),
  shootout('shootout', 'Shootout'),
  overall('overall', 'Overall eligibility');

  const PotIQRankingCategory(this.wireValue, this.label);
  final String wireValue;
  final String label;
}

class VerifiedRankingEntry {
  const VerifiedRankingEntry({
    required this.rank,
    required this.displayName,
    required this.rating,
    required this.matchesPlayed,
    required this.established,
  });

  final int rank;
  final String displayName;
  final double rating;
  final int matchesPlayed;
  final bool established;

  factory VerifiedRankingEntry.fromJson(Map<String, dynamic> json) =>
      VerifiedRankingEntry(
        rank: _int(json['rank']),
        displayName: json['display_name'] is String
            ? json['display_name'] as String
            : 'Private player',
        rating: _double(json['rating']),
        matchesPlayed: _int(json['matches_played']),
        established: json['established'] == true,
      );
}

class VerifiedRatingHistoryEntry {
  const VerifiedRatingHistoryEntry({
    required this.playedAt,
    required this.before,
    required this.change,
    required this.after,
    required this.matchesPlayed,
    required this.established,
  });

  final DateTime playedAt;
  final double before;
  final double change;
  final double after;
  final int matchesPlayed;
  final bool established;

  factory VerifiedRatingHistoryEntry.fromJson(Map<String, dynamic> json) =>
      VerifiedRatingHistoryEntry(
        playedAt:
            DateTime.tryParse('${json['playedAt'] ?? json['played_at']}')
                ?.toLocal() ??
            DateTime.fromMillisecondsSinceEpoch(0),
        before: _double(json['before']),
        change: _double(json['change']),
        after: _double(json['after']),
        matchesPlayed: _int(json['matchesPlayed'] ?? json['matches_played']),
        established: json['established'] == true,
      );
}

class VerifiedRankingSnapshot {
  VerifiedRankingSnapshot({
    required this.configured,
    required this.verificationPending,
    required this.category,
    required this.threshold,
    required this.eligibleMatches,
    required this.overallEligibleMatches,
    required this.categoryCounts,
    required List<VerifiedRankingEntry> leaderboard,
    required List<VerifiedRatingHistoryEntry> history,
    this.note,
  }) : leaderboard = List.unmodifiable(leaderboard),
       history = List.unmodifiable(history);

  final bool configured;
  final bool verificationPending;
  final PotIQRankingCategory category;
  final int threshold;
  final int eligibleMatches;
  final int overallEligibleMatches;
  final Map<String, int> categoryCounts;
  final List<VerifiedRankingEntry> leaderboard;
  final List<VerifiedRatingHistoryEntry> history;
  final String? note;

  factory VerifiedRankingSnapshot.fromJson(
    PotIQRankingCategory category,
    Map<String, dynamic> json,
  ) => VerifiedRankingSnapshot(
    configured: json['configured'] == true,
    verificationPending: json['verification_pending'] == true,
    category: category,
    threshold: _int(json['threshold']),
    eligibleMatches: _int(json['eligible_matches']),
    overallEligibleMatches: _int(json['overall_eligible_matches']),
    categoryCounts: {
      if (json['category_counts'] is Map)
        for (final entry in (json['category_counts'] as Map).entries)
          if (entry.key is String) entry.key as String: _int(entry.value),
    },
    leaderboard: _mapList(json['leaderboard'])
        .map(VerifiedRankingEntry.fromJson)
        .toList(),
    history: _mapList(json['history'])
        .map(VerifiedRatingHistoryEntry.fromJson)
        .toList(),
    note: json['note'] as String?,
  );
}

abstract interface class RankingsRepository {
  Future<VerifiedRankingSnapshot> loadLeaderboard(
    PotIQRankingCategory category,
  );

  Future<VerifiedRankingSnapshot> loadMyHistory(PotIQRankingCategory category);
}

class RankingsRequestException implements Exception {
  const RankingsRequestException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SupabaseRankingsRepository implements RankingsRepository {
  const SupabaseRankingsRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<VerifiedRankingSnapshot> loadLeaderboard(
    PotIQRankingCategory category,
  ) => _load('leaderboard', category);

  @override
  Future<VerifiedRankingSnapshot> loadMyHistory(
    PotIQRankingCategory category,
  ) => _load('history', category);

  Future<VerifiedRankingSnapshot> _load(
    String action,
    PotIQRankingCategory category,
  ) async {
    final FunctionResponse response;
    try {
      response = await _client.functions.invoke(
        'rankings',
        body: {'action': action, 'category': category.wireValue},
      );
    } on FunctionException catch (error) {
      throw RankingsRequestException(
        switch (error.status) {
          401 => 'Sign in to view verified rankings.',
          403 => 'Rankings require an active verified Premium entitlement.',
          0 => 'Rankings could not reach PotIQ. Check your connection and retry.',
          >= 500 => 'The verified rankings service is temporarily unavailable.',
          _ => 'PotIQ could not load verified rankings. Retry in a moment.',
        },
      );
    }
    final data = response.data;
    if (data is! Map) throw const FormatException('Invalid rankings response.');
    return VerifiedRankingSnapshot.fromJson(
      category,
      Map<String, dynamic>.from(data),
    );
  }
}

List<Map<String, dynamic>> _mapList(Object? value) => value is List
    ? value.whereType<Map>().map(Map<String, dynamic>.from).toList()
    : const [];

int _int(Object? value) => value is num ? value.toInt() : 0;

double _double(Object? value) => value is num ? value.toDouble() : 0;
