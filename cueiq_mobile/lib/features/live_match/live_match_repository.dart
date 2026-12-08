import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

enum LiveGameMode {
  standardSnooker('snooker_standard'),
  doublesV1('snooker_doubles_v1'),
  doublesV2('snooker_doubles_v2'),
  century('century'),
  teamCentury('team_century'),
  shootout('shootout'),
  points('points');

  const LiveGameMode(this.wireValue);
  final String wireValue;
}

enum LiveMatchStatus { joining, live, completed, cancelled }

enum LiveParticipantRole { participant, scorer, viewer }

enum LiveApprovalStatus { pending, approved, rejected }

class LiveMatchInvite {
  const LiveMatchInvite({
    required this.matchId,
    required this.joinToken,
    required this.backupCode,
    required this.sequence,
    required this.status,
  });

  final String matchId;
  final String joinToken;
  final String backupCode;
  final int sequence;
  final LiveMatchStatus status;

  factory LiveMatchInvite.fromJson(Map<String, dynamic> json) =>
      LiveMatchInvite(
        matchId: _requiredString(json, 'match_id'),
        joinToken: _requiredString(json, 'join_token'),
        backupCode: _requiredString(json, 'backup_code'),
        sequence: _intValue(json['sequence_no']),
        status: _enumValue(LiveMatchStatus.values, json['status']),
      );
}

class LiveMatchJoin {
  const LiveMatchJoin({
    required this.matchId,
    required this.participantId,
    required this.approvalStatus,
    required this.duplicate,
  });
  final String matchId;
  final String participantId;
  final LiveApprovalStatus approvalStatus;
  final bool duplicate;

  factory LiveMatchJoin.fromJson(Map<String, dynamic> json) => LiveMatchJoin(
    matchId: _requiredString(json, 'match_id'),
    participantId: _requiredString(json, 'participant_id'),
    approvalStatus: _enumValue(
      LiveApprovalStatus.values,
      json['approval_status'],
    ),
    duplicate: json['duplicate'] == true,
  );
}

class LiveMatchParticipant {
  const LiveMatchParticipant({
    required this.id,
    required this.userId,
    required this.role,
    required this.approvalStatus,
    required this.joinedAt,
  });
  final String id;
  final String userId;
  final LiveParticipantRole role;
  final LiveApprovalStatus approvalStatus;
  final DateTime joinedAt;

  factory LiveMatchParticipant.fromJson(Map<String, dynamic> json) =>
      LiveMatchParticipant(
        id: _requiredString(json, 'id'),
        userId: _requiredString(json, 'user_id'),
        role: _enumValue(LiveParticipantRole.values, json['role']),
        approvalStatus: _enumValue(
          LiveApprovalStatus.values,
          json['approval_status'],
        ),
        joinedAt: DateTime.parse(_requiredString(json, 'joined_at')).toLocal(),
      );
}

class LiveMatchEvent {
  const LiveMatchEvent({
    required this.id,
    required this.sequence,
    required this.actorId,
    required this.idempotencyKey,
    required this.type,
    required this.payload,
    this.referenceEventId,
    this.createdAt,
  });
  final String id;
  final int sequence;
  final String actorId;
  final String idempotencyKey;
  final String type;
  final Map<String, dynamic> payload;
  final String? referenceEventId;
  final DateTime? createdAt;

  factory LiveMatchEvent.fromJson(Map<String, dynamic> json) => LiveMatchEvent(
    id: _requiredString(json, 'id'),
    sequence: _intValue(json['sequence_no']),
    actorId: _requiredString(json, 'actor_id'),
    idempotencyKey: _requiredString(json, 'idempotency_key'),
    type: _requiredString(json, 'event_type'),
    payload: _object(json['payload']),
    referenceEventId: json['reference_event_id'] as String?,
    createdAt: _optionalDateTime(json['created_at']),
  );
}

class LiveMatchSnapshot {
  const LiveMatchSnapshot({
    required this.id,
    required this.creatorId,
    required this.managerId,
    required this.mode,
    required this.status,
    required this.settings,
    required this.initialSnapshot,
    required this.sequence,
    required this.joinOpen,
    required this.participants,
    required this.events,
    required this.canonicalState,
    this.startedAt,
  });
  final String id;
  final String creatorId;
  final String managerId;
  final LiveGameMode mode;
  final LiveMatchStatus status;
  final Map<String, dynamic> settings;
  final Map<String, dynamic> initialSnapshot;
  final int sequence;
  final bool joinOpen;
  final List<LiveMatchParticipant> participants;
  final List<LiveMatchEvent> events;
  final DateTime? startedAt;

  /// Verified server-side replay projection; absent until the match starts.
  final Map<String, dynamic>? canonicalState;

  factory LiveMatchSnapshot.fromJson(Map<String, dynamic> json) {
    final match = _object(json['match']);
    return LiveMatchSnapshot(
      id: _requiredString(match, 'id'),
      creatorId: _requiredString(match, 'created_by'),
      managerId: _requiredString(match, 'manager_id'),
      mode: _enumValue(LiveGameMode.values, _modeFromWire(match['game_mode'])),
      status: _enumValue(LiveMatchStatus.values, match['status']),
      settings: _object(match['settings']),
      initialSnapshot: _object(match['initial_snapshot']),
      sequence: _intValue(match['sequence_no']),
      joinOpen: match['join_open'] == true,
      participants: _list(json['participants'])
          .map((row) => LiveMatchParticipant.fromJson(_object(row)))
          .toList(growable: false),
      events: _list(json['events'])
          .map((row) => LiveMatchEvent.fromJson(_object(row)))
          .toList(growable: false),
      canonicalState: json['state'] is Map ? _object(json['state']) : null,
      startedAt: _optionalDateTime(match['started_at']),
    );
  }
}

class LiveMatchSummary {
  const LiveMatchSummary({
    required this.id,
    required this.mode,
    required this.status,
    required this.managerId,
    required this.createdAt,
    required this.sequence,
  });

  final String id;
  final LiveGameMode mode;
  final LiveMatchStatus status;
  final String managerId;
  final DateTime createdAt;
  final int sequence;

  factory LiveMatchSummary.fromJson(Map<String, dynamic> json) =>
      LiveMatchSummary(
        id: _requiredString(json, 'id'),
        mode: _enumValue(LiveGameMode.values, _modeFromWire(json['game_mode'])),
        status: _enumValue(LiveMatchStatus.values, json['status']),
        managerId: _requiredString(json, 'manager_id'),
        createdAt: DateTime.parse(_requiredString(json, 'created_at'))
            .toLocal(),
        sequence: _intValue(json['sequence_no']),
      );
}

class LiveMatchMutation {
  const LiveMatchMutation({
    required this.matchId,
    required this.sequence,
    this.eventId,
    this.duplicate = false,
  });
  final String matchId;
  final int sequence;
  final String? eventId;
  final bool duplicate;

  factory LiveMatchMutation.fromJson(Map<String, dynamic> json) =>
      LiveMatchMutation(
        matchId: _requiredString(json, 'match_id'),
        sequence: _intValue(json['sequence_no']),
        eventId: json['event_id'] as String?,
        duplicate: json['duplicate'] == true,
      );
}

class LiveMatchServiceException implements Exception {
  const LiveMatchServiceException(
    this.message, {
    this.status,
    this.code,
    this.currentSequence,
  });
  final String message;
  final int? status;
  final String? code;
  final int? currentSequence;
  @override
  String toString() => message;
}

abstract interface class LiveMatchTransport {
  Future<Map<String, dynamic>> post(Map<String, Object?> body);
}

/// The Supabase SDK attaches the current authenticated user's JWT and the
/// public project key. No service-role credential is accepted by this client.
class SupabaseLiveMatchTransport implements LiveMatchTransport {
  const SupabaseLiveMatchTransport(this.client);
  final SupabaseClient client;

  @override
  Future<Map<String, dynamic>> post(Map<String, Object?> body) async {
    try {
      final response = await client.functions.invoke('live_match', body: body);
      if (response.data is! Map) {
        throw const LiveMatchServiceException(
          'Live match service returned an invalid response.',
        );
      }
      final data = _object(response.data);
      if (response.status >= 400 || data['error'] != null) {
        throw _exception(data, response.status);
      }
      return data;
    } on FunctionException catch (error) {
      final details = error.details;
      throw _exception(
        details is Map ? _object(details) : const {},
        error.status,
      );
    } on LiveMatchServiceException {
      rethrow;
    } catch (_) {
      throw const LiveMatchServiceException(
        'PotIQ could not reach the live match service. Check your connection and retry.',
      );
    }
  }
}

class LiveMatchRepository {
  const LiveMatchRepository(this.transport);
  final LiveMatchTransport transport;

  Future<LiveMatchInvite> create({
    required LiveGameMode mode,
    Map<String, Object?> settings = const {},
    Map<String, Object?> initialSnapshot = const {},
    int inviteExpiresInSeconds = 7200,
  }) async => LiveMatchInvite.fromJson(
    await transport.post({
      'action': 'create',
      'game_mode': mode.wireValue,
      'settings': settings,
      'initial_snapshot': initialSnapshot,
      'expires_in_seconds': inviteExpiresInSeconds,
    }),
  );

  Future<LiveMatchJoin> join({String? token, String? backupCode}) async =>
      LiveMatchJoin.fromJson(
        await transport.post({
          'action': 'join',
          ..._optionalField('join_token', token),
          ..._optionalField('backup_code', backupCode),
        }),
      );

  Future<LiveMatchSnapshot> read(String matchId) async =>
      LiveMatchSnapshot.fromJson(
        await transport.post({'action': 'read', 'match_id': matchId}),
      );

  Future<List<LiveMatchSummary>> listMine() async {
    final result = await transport.post({'action': 'list_mine'});
    final matches = result['matches'];
    if (matches is! List) {
      throw const FormatException('Live match list is invalid.');
    }
    return matches
        .map((row) => LiveMatchSummary.fromJson(_object(row)))
        .toList(growable: false);
  }

  Future<LiveMatchMutation> approveJoin(
    String matchId,
    String userId, {
    required bool approve,
    LiveParticipantRole role = LiveParticipantRole.participant,
    String? idempotencyKey,
  }) => _mutate('approve_join', matchId, {
    'user_id': userId,
    'approve': approve,
    'role': role.name,
    'idempotency_key': idempotencyKey ?? _randomUuidV4(),
  });
  Future<LiveMatchMutation> setRole(
    String matchId,
    String userId,
    LiveParticipantRole role, {
    String? idempotencyKey,
  }) => _mutate('set_role', matchId, {
    'user_id': userId,
    'role': role.name,
    ..._optionalField('idempotency_key', idempotencyKey),
  });
  Future<LiveMatchInvite> rotateInvite(
    String matchId, {
    bool joinOpen = true,
    int expiresInSeconds = 7200,
  }) async => LiveMatchInvite.fromJson(
    await transport.post({
      'action': 'rotate_invite',
      'match_id': matchId,
      'join_open': joinOpen,
      'expires_in_seconds': expiresInSeconds,
    }),
  );
  Future<LiveMatchMutation> revokeInvite(String matchId) =>
      _mutate('revoke_invite', matchId);
  Future<LiveMatchMutation> start(
    String matchId, {
    Map<String, Object?> startSettings = const {},
  }) => _mutate('start', matchId, {'start_settings': startSettings});
  Future<LiveMatchMutation> end(String matchId) => _mutate('end', matchId);
  Future<LiveMatchMutation> heartbeat(String matchId) =>
      _mutate('heartbeat', matchId);
  Future<LiveMatchMutation> handover(String matchId, String newManagerId) =>
      _mutate('handover', matchId, {'user_id': newManagerId});

  Future<LiveMatchMutation> appendEvent({
    required String matchId,
    required int expectedSequence,
    required String idempotencyKey,
    required String eventType,
    required Map<String, Object?> payload,
    String? referenceEventId,
  }) => _mutate('append_event', matchId, {
    'expected_sequence': expectedSequence,
    'idempotency_key': idempotencyKey,
    'event_type': eventType,
    'payload': payload,
    ..._optionalField('reference_event_id', referenceEventId),
  });

  Future<LiveMatchMutation> _mutate(
    String action,
    String matchId, [
    Map<String, Object?> extra = const {},
  ]) async => LiveMatchMutation.fromJson(
    await transport.post({'action': action, 'match_id': matchId, ...extra}),
  );
}

LiveMatchServiceException _exception(Map<String, dynamic> data, int? status) =>
    LiveMatchServiceException(
      data['message'] as String? ??
          data['error'] as String? ??
          'Live match request failed.',
      status: status,
      code: data['code'] as String? ?? data['error'] as String?,
      currentSequence: _optionalInt(data['current_sequence']),
    );

String _requiredString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String || value.isEmpty) {
    throw FormatException('Live match response is missing $key.');
  }
  return value;
}

int _intValue(Object? value) =>
    _optionalInt(value) ??
    (throw const FormatException(
      'Live match response contains an invalid sequence.',
    ));
int? _optionalInt(Object? value) => value is int
    ? value
    : value is num
    ? value.toInt()
    : null;

DateTime? _optionalDateTime(Object? value) {
  if (value == null) return null;
  if (value is! String) {
    throw const FormatException(
      'Live match response contains an invalid timestamp.',
    );
  }
  return DateTime.parse(value).toLocal();
}

Map<String, String> _optionalField(String key, String? value) =>
    value == null ? const {} : {key: value};
Map<String, dynamic> _object(Object? value) =>
    value is Map ? value.map((key, v) => MapEntry('$key', v)) : const {};
List<Object?> _list(Object? value) =>
    value is List ? value.cast<Object?>() : const [];

String _modeFromWire(Object? value) =>
    LiveGameMode.values
        .where((mode) => mode.wireValue == value)
        .map((mode) => mode.name)
        .firstOrNull ??
    '';

T _enumValue<T extends Enum>(List<T> values, Object? wireValue) =>
    values.where((value) => value.name == wireValue).firstOrNull ??
    (throw FormatException('Unknown live match value: $wireValue'));

String _randomUuidV4() {
  final bytes = List<int>.generate(16, (_) => Random.secure().nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((value) => value.toRadixString(16).padLeft(2, '0'));
  final value = hex.join();
  return '${value.substring(0, 8)}-${value.substring(8, 12)}-'
      '${value.substring(12, 16)}-${value.substring(16, 20)}-'
      '${value.substring(20)}';
}
