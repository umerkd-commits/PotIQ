import 'package:supabase_flutter/supabase_flutter.dart';

import 'friends_repository.dart';

class SupabaseFriendsRepository
    implements FriendsRepository, FriendsIdentityRepository {
  const SupabaseFriendsRepository(this._client);
  final SupabaseClient _client;

  String get _userId {
    final id = _client.auth.currentUser?.id;
    if (id == null) {
      throw const FriendsServiceException('Sign in to use Friends.');
    }
    return id;
  }

  @override
  Future<FriendProfile?> loadCurrentProfile() async {
    try {
      final row = await _client
          .from('profiles')
          .select('id, potiq_id, username, display_name, avatar_url, avatar_id')
          .eq('id', _userId)
          .maybeSingle();
      return row == null ? null : _profile(_map(row));
    } catch (error) {
      throw _serviceError(error);
    }
  }

  @override
  Future<List<FriendProfile>> searchPlayers(String query) async {
    try {
      final result = await _client.rpc(
        'search_players',
        params: {'search_term': normalizeFriendsSearchQuery(query)},
      );
      return [for (final row in result as List) _profile(_map(row))];
    } catch (error) {
      throw _serviceError(error);
    }
  }

  @override
  Future<List<FriendProfile>> listFriends() async {
    try {
      final userId = _userId;
      final rows = await _client
          .from('friend_relationships')
          .select('requester_id, receiver_id')
          .eq('status', 'accepted')
          .or('requester_id.eq.$userId,receiver_id.eq.$userId');
      final ids = <String>{};
      for (final raw in rows) {
        final row = _map(raw);
        final id = row['requester_id'] == userId
            ? row['receiver_id'] as String
            : row['requester_id'] as String;
        ids.add(id);
      }
      return await _profilesByIds(ids);
    } catch (error) {
      throw _serviceError(error);
    }
  }

  @override
  Future<List<FriendRequest>> listRequests({required bool incoming}) async {
    try {
      final userId = _userId;
      final rows = await _client
          .from('friend_relationships')
          .select('id, requester_id, receiver_id, created_at')
          .eq('status', 'pending')
          .eq(incoming ? 'receiver_id' : 'requester_id', userId)
          .order('created_at', ascending: false);
      final idField = incoming ? 'requester_id' : 'receiver_id';
      final profileIds = <String>{
        for (final raw in rows) _map(raw)[idField] as String,
      };
      final profiles = {
        for (final profile in await _profilesByIds(profileIds))
          profile.id: profile,
      };
      final requests = <FriendRequest>[];
      for (final raw in rows) {
        final row = _map(raw);
        final profile = profiles[row[idField]];
        if (profile == null) continue;
        requests.add(
          FriendRequest(
            id: row['id'] as String,
            profile: profile,
            isIncoming: incoming,
            createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
          ),
        );
      }
      return requests;
    } catch (error) {
      throw _serviceError(error);
    }
  }

  @override
  Future<void> sendRequest(String userId) async {
    try {
      await _client.rpc('send_friend_request', params: {'target_user': userId});
    } catch (error) {
      throw _serviceError(error);
    }
  }

  @override
  Future<void> respondToRequest(
    String requestId, {
    required bool accept,
  }) async {
    try {
      await _client.rpc(
        'respond_friend_request',
        params: {'request_id': requestId, 'accept': accept},
      );
    } catch (error) {
      throw _serviceError(error);
    }
  }

  @override
  Future<void> cancelRequest(String userId) async {
    try {
      await _client.rpc(
        'cancel_friend_request',
        params: {'target_user': userId},
      );
    } catch (error) {
      throw _serviceError(error);
    }
  }

  @override
  Future<void> removeFriend(String userId) async {
    try {
      await _client.rpc('remove_friend', params: {'target_user': userId});
    } catch (error) {
      throw _serviceError(error);
    }
  }

  @override
  Future<List<FriendProfile>> listBlockedPlayers() async {
    try {
      final rows = await _client.rpc('list_blocked_players');
      return [for (final row in rows as List) _profile(_map(row))];
    } catch (error) {
      throw _serviceError(error);
    }
  }

  @override
  Future<void> blockPlayer(String userId) async {
    try {
      await _client.rpc('block_player', params: {'target_user': userId});
    } catch (error) {
      throw _serviceError(error);
    }
  }

  @override
  Future<void> unblockPlayer(String userId) async {
    try {
      await _client.rpc('unblock_player', params: {'target_user': userId});
    } catch (error) {
      throw _serviceError(error);
    }
  }

  @override
  Future<PlayerVisibility> loadVisibility() async {
    try {
      final row = await _client
          .from('profiles')
          .select(
            'match_results_visibility,statistics_visibility,rankings_visibility,profile_visibility,activity_visibility',
          )
          .eq('id', _userId)
          .single();
      return PlayerVisibility.fromJson(row);
    } catch (error) {
      throw _serviceError(error);
    }
  }

  @override
  Future<void> updateVisibility(PlayerVisibility visibility) async {
    try {
      await _client.rpc('update_my_visibility', params: visibility.toRpcArgs());
    } catch (error) {
      throw _serviceError(error);
    }
  }

  @override
  Future<List<FriendActivityItem>> listActivity({int limit = 50}) async {
    try {
      final result = await _client.rpc(
        'list_friend_activity',
        params: {'p_limit': limit.clamp(1, 50)},
      );
      if (result is! List) {
        throw const FriendsServiceException(
          'PotIQ returned an invalid activity response.',
        );
      }
      return [for (final row in result) FriendActivityItem.fromJson(_map(row))];
    } catch (error) {
      throw _serviceError(error);
    }
  }

  Future<List<FriendProfile>> _profilesByIds(Set<String> ids) async {
    if (ids.isEmpty) return const [];
    final rows = await _client
        .from('profiles')
        .select('id, potiq_id, username, display_name, avatar_url, avatar_id')
        .inFilter('id', ids.toList());
    return [for (final row in rows) _profile(_map(row))];
  }

  FriendProfile _profile(Map<String, dynamic> row) => FriendProfile(
    id: row['id'] as String,
    potiqId: row['potiq_id'] as String? ?? '',
    username: row['username'] as String? ?? '',
    displayName: row['display_name'] as String? ?? '',
    avatarUrl: row['avatar_url'] as String?,
    avatarId: row['avatar_id'] as String? ?? 'cue_01',
  );

  Map<String, dynamic> _map(Object? raw) =>
      (raw as Map).map((key, value) => MapEntry('$key', value));

  FriendsServiceException _serviceError(Object error) {
    if (error is FriendsServiceException) return error;
    if (error is PostgrestException && error.message.length < 180) {
      return FriendsServiceException(error.message);
    }
    return const FriendsServiceException(
      'PotIQ could not reach the Friends service. Check the connection and try again.',
    );
  }
}
