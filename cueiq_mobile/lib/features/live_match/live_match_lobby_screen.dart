import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/theme/potiq_colors.dart';
import '../../core/widgets/potiq_page_background.dart';
import '../rulebook/domain/rulebook_content.dart';
import '../rulebook/presentation/rulebook_screen.dart';
import 'live_match_realtime.dart';
import 'live_match_repository.dart';
import 'shared_live_gameplay_screen.dart';

class LiveMatchLobbyScreen extends StatefulWidget {
  const LiveMatchLobbyScreen({
    super.key,
    required this.accountId,
    required this.matches,
    required this.realtime,
    this.initialMode,
  });

  final String accountId;
  final LiveMatchRepository matches;
  final LiveMatchRealtime realtime;
  final LiveGameMode? initialMode;

  @override
  State<LiveMatchLobbyScreen> createState() => _LiveMatchLobbyScreenState();
}

class _LiveMatchLobbyScreenState extends State<LiveMatchLobbyScreen> {
  final _token = TextEditingController();
  final _backupCode = TextEditingController();
  final _centuryTarget = TextEditingController();
  final _teamCenturyTarget = TextEditingController();
  final _pointsFrames = TextEditingController();
  final _pointsCurrency = TextEditingController();
  final _pointsValueMinor = TextEditingController();
  final _pointsTPerPlayer = TextEditingController();
  final _shootoutDuration = TextEditingController();
  final _customBestOf = TextEditingController();
  final _teamAName = TextEditingController(text: 'Team A');
  final _teamBName = TextEditingController(text: 'Team B');
  final Map<String, TextEditingController> _individualCenturyTargets = {};
  final Map<String, String> _teamCenturyAssignments = {};
  final Map<String, String> _approvalIdempotencyKeys = {};
  LiveGameMode _mode = LiveGameMode.standardSnooker;
  int? _bestOf;
  String _centuryTargetMode = 'common';
  bool? _centuryRedInPlay;
  bool? _teamCenturyRedInPlay;
  bool _shootoutUnlimited = false;
  LiveMatchInvite? _invite;
  LiveMatchJoin? _join;
  String? _matchId;
  String? _error;
  bool _busy = false;
  List<LiveMatchSummary> _history = const [];
  LiveMatchSnapshot? _latestSnapshot;
  Timer? _heartbeatTimer;
  String? _heartbeatMatchId;
  String? _watchedMatchId;
  Stream<LiveMatchSnapshot>? _matchStream;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode ?? LiveGameMode.standardSnooker;
    _loadMine();
  }

  @override
  void dispose() {
    _heartbeatTimer?.cancel();
    _token.dispose();
    _backupCode.dispose();
    _centuryTarget.dispose();
    _teamCenturyTarget.dispose();
    _pointsFrames.dispose();
    _pointsCurrency.dispose();
    _pointsValueMinor.dispose();
    _pointsTPerPlayer.dispose();
    _shootoutDuration.dispose();
    _customBestOf.dispose();
    _teamAName.dispose();
    _teamBName.dispose();
    for (final controller in _individualCenturyTargets.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _create() async {
    final settings = _settingsForMode();
    if (settings == null) return;
    await _run(() async {
      final invite = await widget.matches.create(
        mode: _mode,
        settings: settings,
      );
      if (mounted) {
        setState(() {
          _invite = invite;
          _join = null;
          _matchId = invite.matchId;
        });
      }
    });
  }

  Map<String, Object?>? _settingsForMode() {
    String? error;
    int? positiveInt(TextEditingController controller) {
      final value = int.tryParse(controller.text.trim());
      return value != null && value > 0 ? value : null;
    }

    int? nonNegativeInt(TextEditingController controller) {
      final value = int.tryParse(controller.text.trim());
      return value != null && value >= 0 ? value : null;
    }

    bool validBestOf() {
      if (_mode == LiveGameMode.standardSnooker &&
          _customBestOf.text.trim().isNotEmpty) {
        final custom = int.tryParse(_customBestOf.text.trim());
        return custom != null && custom > 0 && custom <= 32767 && custom.isOdd;
      }
      final allowed = _mode == LiveGameMode.standardSnooker
          ? const [1, 3, 5, 7, 9, 11, 13, 17]
          : const [1, 3, 5, 7, 9, 11, 13];
      return _bestOf != null && allowed.contains(_bestOf);
    }

    int selectedBestOf() =>
        _mode == LiveGameMode.standardSnooker &&
            _customBestOf.text.trim().isNotEmpty
        ? int.parse(_customBestOf.text.trim())
        : _bestOf!;

    Map<String, Object?>? settings;
    if (_mode == LiveGameMode.standardSnooker ||
        _mode == LiveGameMode.doublesV1 ||
        _mode == LiveGameMode.doublesV2) {
      if (!validBestOf()) {
        error = 'Choose the best-of frame count.';
      } else {
        settings = {'bestOf': selectedBestOf()};
      }
    } else if (_mode == LiveGameMode.century) {
      if (_centuryRedInPlay == null) error = 'Choose whether a red is in play.';
      final target = _centuryTargetMode == 'common'
          ? positiveInt(_centuryTarget)
          : null;
      if (_centuryTargetMode == 'common' && target == null) {
        error = 'Enter a positive Century target.';
      }
      if (_centuryRedInPlay != null &&
          (_centuryTargetMode == 'individual' || target != null)) {
        settings = {
          'targetMode': _centuryTargetMode,
          if (_centuryTargetMode == 'common') 'commonTarget': target,
          'redInPlay': _centuryRedInPlay!,
        };
      }
    } else if (_mode == LiveGameMode.teamCentury) {
      final target = positiveInt(_teamCenturyTarget);
      if (target == null) error = 'Enter a positive Team Century target.';
      if (_teamCenturyRedInPlay == null) {
        error = 'Choose whether a red is in play.';
      }
      if (_teamAName.text.trim().isEmpty || _teamBName.text.trim().isEmpty) {
        error = 'Enter both team names.';
      }
      if (target != null &&
          _teamCenturyRedInPlay != null &&
          _teamAName.text.trim().isNotEmpty &&
          _teamBName.text.trim().isNotEmpty) {
        settings = {
          'target': target,
          'redInPlay': _teamCenturyRedInPlay!,
          'teamAName': _teamAName.text.trim(),
          'teamBName': _teamBName.text.trim(),
        };
      }
    } else if (_mode == LiveGameMode.shootout) {
      final duration = _shootoutUnlimited
          ? null
          : positiveInt(_shootoutDuration);
      if (!validBestOf()) error = 'Choose the best-of frame count.';
      if (!_shootoutUnlimited && duration == null) {
        error = 'Enter a positive Shootout duration or choose unlimited.';
      }
      if (validBestOf() && (_shootoutUnlimited || duration != null)) {
        settings = {'bestOf': _bestOf!, 'durationMinutes': duration};
      }
    } else if (_mode == LiveGameMode.points) {
      final frames = positiveInt(_pointsFrames);
      final valueMinor = positiveInt(_pointsValueMinor);
      final tPerPlayer = nonNegativeInt(_pointsTPerPlayer);
      final currency = _pointsCurrency.text.trim().toUpperCase();
      if (frames == null) error = 'Enter a positive planned frame count.';
      if (!RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
        error = 'Enter a three-letter currency code.';
      }
      if (valueMinor == null) {
        error = 'Enter a positive value per point in minor units.';
      }
      if (tPerPlayer == null) {
        error = 'Enter a non-negative T deduction per player per frame.';
      }
      if (frames != null &&
          RegExp(r'^[A-Z]{3}$').hasMatch(currency) &&
          valueMinor != null &&
          tPerPlayer != null) {
        settings = {
          'plannedFrames': frames,
          'currency': currency,
          'pointValueMinor': valueMinor,
          'tPerPlayer': tPerPlayer,
        };
      }
    }

    if (settings == null) {
      setState(() => _error = error ?? 'Complete the match settings.');
    }
    return settings;
  }

  Future<void> _joinWith(String value) async {
    final scanned = Uri.tryParse(value.trim());
    final token = scanned?.queryParameters['token'] ?? value.trim();
    await _run(() async {
      final result = await widget.matches.join(
        token: token.length == 64 ? token : null,
        backupCode: token.length == 64 ? null : token,
      );
      if (!mounted) return;
      setState(() {
        _join = result;
        _matchId = result.approvalStatus == LiveApprovalStatus.approved
            ? result.matchId
            : null;
      });
    });
  }

  Future<void> _scan() async {
    final value = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(builder: (_) => const _InviteScannerScreen()),
    );
    if (value != null && mounted) await _joinWith(value);
  }

  Future<void> _refresh() => _run(() async {
    final id = _matchId ?? _invite?.matchId;
    if (id != null) await _reloadSnapshot(id);
  });

  Future<void> _loadMine() async {
    try {
      final history = await widget.matches.listMine();
      if (mounted) setState(() => _history = history);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Shared match'),
      actions: [RulebookAppBarAction(mode: _rulebookMode(_mode))],
    ),
    body: PotiqPageBackground(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
        children: [
          Column(
            key: const ValueKey('shared-lobby-content'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Create a secure lobby or join with a QR code, invite token, or backup code.',
                style: TextStyle(
                  color: PotiqColors.textSecondary,
                  height: 1.45,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                _Notice(_error!, isError: true),
              ],
              if (_history.isNotEmpty && _invite == null && _join == null) ...[
                const SizedBox(height: 14),
                Text(
                  'Your shared matches',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final item in _history)
                  Card(
                    child: ListTile(
                      title: Text(
                        '${_modeLabel(item.mode)} · ${item.status.name}',
                      ),
                      subtitle: Text('Created ${item.createdAt.toLocal()}'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => setState(() {
                        _matchId = item.id;
                        _invite = null;
                        _join = null;
                      }),
                    ),
                  ),
                TextButton.icon(
                  onPressed: _busy ? null : _loadMine,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Refresh shared matches'),
                ),
              ],
              if (_invite == null && _join == null) ...[
                const SizedBox(height: 18),
                DropdownButtonFormField<LiveGameMode>(
                  initialValue: _mode,
                  decoration: const InputDecoration(labelText: 'Game mode'),
                  items: [
                    for (final mode in LiveGameMode.values)
                      DropdownMenuItem(
                        value: mode,
                        child: Text(_modeLabel(mode)),
                      ),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(() {
                          _mode = value!;
                          _bestOf = null;
                          _customBestOf.clear();
                        }),
                ),
                ..._modeSettingsControls(),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: _busy ? null : _create,
                  icon: const Icon(Icons.add),
                  label: const Text('Create shared lobby'),
                ),
                const Divider(height: 30),
                TextField(
                  controller: _token,
                  decoration: const InputDecoration(labelText: 'Invite token'),
                ),
                TextField(
                  controller: _backupCode,
                  decoration: const InputDecoration(
                    labelText: 'Or backup code',
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _scan,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Scan match QR'),
                ),
                FilledButton(
                  onPressed: _busy
                      ? null
                      : () => _joinWith(
                          _token.text.trim().isNotEmpty
                              ? _token.text.trim()
                              : _backupCode.text.trim(),
                        ),
                  child: const Text('Request to join'),
                ),
              ],
              if (_invite case final invite?) ..._inviteContent(invite),
              if (_join case final join?) ..._joinContent(join),
              if (_matchId case final matchId?) ..._snapshotContent(matchId),
              if (_busy) const LinearProgressIndicator(),
            ],
          ),
        ],
      ),
    ),
  );

  List<Widget> _modeSettingsControls() {
    final snookerOrDoubles =
        _mode == LiveGameMode.standardSnooker ||
        _mode == LiveGameMode.doublesV1 ||
        _mode == LiveGameMode.doublesV2;
    final shootout = _mode == LiveGameMode.shootout;
    if (snookerOrDoubles || shootout) {
      final options = _mode == LiveGameMode.standardSnooker
          ? const [1, 3, 5, 7, 9, 11, 13, 17]
          : const [1, 3, 5, 7, 9, 11, 13];
      return [
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          key: const ValueKey('live-match-best-of'),
          initialValue: options.contains(_bestOf) ? _bestOf : null,
          decoration: const InputDecoration(labelText: 'Best of frames'),
          items: [
            for (final count in options)
              DropdownMenuItem(value: count, child: Text('$count')),
          ],
          onChanged: _busy ? null : (value) => setState(() => _bestOf = value),
        ),
        if (_mode == LiveGameMode.standardSnooker)
          TextField(
            key: const ValueKey('live-match-custom-best-of'),
            controller: _customBestOf,
            enabled: !_busy,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Custom positive odd frame count (optional)',
              helperText: 'Up to 32,767 frames',
            ),
          ),
        if (shootout) ...[
          TextField(
            key: const ValueKey('live-match-shootout-duration'),
            controller: _shootoutDuration,
            enabled: !_shootoutUnlimited && !_busy,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Match duration in minutes',
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Unlimited duration'),
            value: _shootoutUnlimited,
            onChanged: _busy
                ? null
                : (value) => setState(() => _shootoutUnlimited = value),
          ),
        ],
      ];
    }
    if (_mode == LiveGameMode.century) {
      return [
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: const ValueKey('live-match-century-target-mode'),
          initialValue: _centuryTargetMode,
          decoration: const InputDecoration(labelText: 'Target type'),
          items: const [
            DropdownMenuItem(value: 'common', child: Text('Common target')),
            DropdownMenuItem(
              value: 'individual',
              child: Text('Individual targets'),
            ),
          ],
          onChanged: _busy
              ? null
              : (value) => setState(() => _centuryTargetMode = value!),
        ),
        if (_centuryTargetMode == 'common')
          TextField(
            key: const ValueKey('live-match-century-target'),
            controller: _centuryTarget,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Common target'),
          ),
        if (_centuryTargetMode == 'individual')
          const Text(
            'Assign a target to each approved player after the roster is set.',
            style: TextStyle(color: PotiqColors.textSecondary),
          ),
        DropdownButtonFormField<bool>(
          key: const ValueKey('live-match-century-red-in-play'),
          initialValue: _centuryRedInPlay,
          decoration: const InputDecoration(labelText: 'Red in play'),
          items: const [
            DropdownMenuItem(value: true, child: Text('Yes')),
            DropdownMenuItem(value: false, child: Text('No')),
          ],
          onChanged: _busy
              ? null
              : (value) => setState(() => _centuryRedInPlay = value),
        ),
      ];
    }
    if (_mode == LiveGameMode.teamCentury) {
      return [
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('live-match-team-century-target'),
          controller: _teamCenturyTarget,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Team target'),
        ),
        TextField(
          key: const ValueKey('live-match-team-a-name'),
          controller: _teamAName,
          decoration: const InputDecoration(labelText: 'Team A name'),
        ),
        TextField(
          key: const ValueKey('live-match-team-b-name'),
          controller: _teamBName,
          decoration: const InputDecoration(labelText: 'Team B name'),
        ),
        DropdownButtonFormField<bool>(
          key: const ValueKey('live-match-team-century-red-in-play'),
          initialValue: _teamCenturyRedInPlay,
          decoration: const InputDecoration(labelText: 'Red in play'),
          items: const [
            DropdownMenuItem(value: true, child: Text('Yes')),
            DropdownMenuItem(value: false, child: Text('No')),
          ],
          onChanged: _busy
              ? null
              : (value) => setState(() => _teamCenturyRedInPlay = value),
        ),
        const Text(
          'Assign each approved player to a team before starting. Teams must be equal.',
          style: TextStyle(color: PotiqColors.textSecondary),
        ),
      ];
    }
    return [
      const SizedBox(height: 12),
      TextField(
        key: const ValueKey('live-match-points-frames'),
        controller: _pointsFrames,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'Planned frame count'),
      ),
      TextField(
        key: const ValueKey('live-match-points-currency'),
        controller: _pointsCurrency,
        textCapitalization: TextCapitalization.characters,
        decoration: const InputDecoration(labelText: 'Currency code'),
      ),
      TextField(
        key: const ValueKey('live-match-points-value'),
        controller: _pointsValueMinor,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(
          labelText: 'Value per point in minor units',
        ),
      ),
      TextField(
        key: const ValueKey('live-match-points-t'),
        controller: _pointsTPerPlayer,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(
          labelText: 'T deduction per player per frame',
        ),
      ),
    ];
  }

  List<Widget> _inviteContent(LiveMatchInvite invite) => [
    const SizedBox(height: 18),
    Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const Text(
              'Invite players',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text('Scan to join · ${_modeLabel(_mode)}'),
            const SizedBox(height: 12),
            QrImageView(
              key: const ValueKey('live-match-invite-qr'),
              data: 'potiq://live-match/join?token=${invite.joinToken}',
              size: 210,
              backgroundColor: Colors.white,
              padding: const EdgeInsets.all(12),
            ),
            SelectableText('Backup code  ${invite.backupCode}'),
            const SizedBox(height: 6),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                TextButton.icon(
                  key: const ValueKey('copy-live-invite-link'),
                  onPressed: () => _copyInviteLink(invite),
                  icon: const Icon(Icons.share_outlined),
                  label: const Text('Copy invite link'),
                ),
                TextButton.icon(
                  key: const ValueKey('copy-live-backup-code'),
                  onPressed: () =>
                      _copyText(invite.backupCode, 'Backup code copied'),
                  icon: const Icon(Icons.copy_outlined),
                  label: const Text('Copy backup code'),
                ),
              ],
            ),
            const Text(
              'Only share this invitation with players you want to join this match.',
              textAlign: TextAlign.center,
              style: TextStyle(color: PotiqColors.textSecondary),
            ),
          ],
        ),
      ),
    ),
    const SizedBox(height: 10),
  ];

  Future<void> _copyInviteLink(LiveMatchInvite invite) => _copyText(
    'potiq://live-match/join?token=${invite.joinToken}',
    'Invite link copied',
  );

  Future<void> _copyText(String value, String confirmation) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(confirmation)));
  }

  List<Widget> _joinContent(LiveMatchJoin join) => [
    const SizedBox(height: 18),
    _Notice(
      join.approvalStatus == LiveApprovalStatus.pending
          ? 'Join request sent. The match manager must approve you.'
          : 'Join request status: ${join.approvalStatus.name}.',
    ),
  ];

  List<Widget> _snapshotContent(String matchId) => [
    StreamBuilder<LiveMatchSnapshot>(
      stream: _watch(matchId),
      initialData: _latestSnapshot?.id == matchId ? _latestSnapshot : null,
      builder: (context, snapshot) {
        final streamedMatch = snapshot.data;
        if (streamedMatch == null) {
          return Padding(
            padding: const EdgeInsets.all(18),
            child: Center(
              child: snapshot.hasError
                  ? Text('Match could not be loaded: ${snapshot.error}')
                  : const CircularProgressIndicator(),
            ),
          );
        }
        final match = _preferNewestSnapshot(streamedMatch);
        _ensureHeartbeat(match);
        final isManager = match.managerId == widget.accountId;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${_modeLabel(match.mode)} · ${match.status.name}'),
                    Text('Participants: ${match.participants.length}'),
                    for (final participant in match.participants)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(_shortId(participant.userId)),
                        subtitle: Text(
                          '${participant.approvalStatus.name} · ${participant.role.name}',
                        ),
                        trailing:
                            isManager &&
                                participant.userId != widget.accountId &&
                                participant.approvalStatus ==
                                    LiveApprovalStatus.pending
                            ? PopupMenuButton<LiveParticipantRole>(
                                key: ValueKey(
                                  'approve-role-${participant.userId}',
                                ),
                                tooltip: 'Choose player access',
                                onSelected: (role) => _run(() async {
                                  final key =
                                      '${participant.userId}:${role.name}';
                                  await widget.matches.approveJoin(
                                    matchId,
                                    participant.userId,
                                    approve: true,
                                    role: role,
                                    idempotencyKey: _approvalIdempotencyKeys
                                        .putIfAbsent(key, _newIdempotencyKey),
                                  );
                                  _approvalIdempotencyKeys.remove(key);
                                }),
                                itemBuilder: (_) => [
                                  for (final role in _rolesForJoin(
                                    match.mode,
                                    match.status,
                                  ))
                                    PopupMenuItem(
                                      value: role,
                                      child: Text(switch (role) {
                                        LiveParticipantRole.participant =>
                                          'Approve as Player',
                                        LiveParticipantRole.scorer =>
                                          'Approve as Scorer',
                                        LiveParticipantRole.viewer =>
                                          'Approve as Viewer',
                                      }),
                                    ),
                                ],
                              )
                            : isManager &&
                                  participant.userId != widget.accountId &&
                                  participant.approvalStatus ==
                                      LiveApprovalStatus.approved
                            ? PopupMenuButton<String>(
                                key: ValueKey(
                                  'participant-controls-${participant.userId}',
                                ),
                                onSelected: (role) => _run(() async {
                                  if (role == 'handover') {
                                    await widget.matches.handover(
                                      matchId,
                                      participant.userId,
                                    );
                                  } else {
                                    await widget.matches.setRole(
                                      matchId,
                                      participant.userId,
                                      LiveParticipantRole.values.byName(role),
                                    );
                                  }
                                }),
                                itemBuilder: (_) => [
                                  for (final role
                                      in LiveParticipantRole.values)
                                    PopupMenuItem(
                                      value: role.name,
                                      child: Text('Set ${role.name}'),
                                    ),
                                  if (participant.role ==
                                          LiveParticipantRole.scorer &&
                                      (match.status ==
                                              LiveMatchStatus.joining ||
                                          match.status == LiveMatchStatus.live))
                                    const PopupMenuItem(
                                      value: 'handover',
                                      child: Text('Hand over management'),
                                    ),
                                ],
                              )
                            : null,
                      ),
                    if (match.status == LiveMatchStatus.completed)
                      const Text('Completed match event history'),
                    for (final event in match.events)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: const Icon(Icons.history),
                        title: Text(event.type.replaceAll('_', ' ')),
                        subtitle: Text(
                          'Event ${event.sequence} · ${_shortId(event.actorId)}',
                        ),
                      ),
                    if (isManager &&
                        match.status == LiveMatchStatus.joining) ...[
                      ..._startSettingsControls(match),
                      FilledButton(
                        onPressed: _busy
                            ? null
                            : () => _startMatch(matchId, match),
                        child: const Text('Start match'),
                      ),
                    ],
                    if (match.status == LiveMatchStatus.live ||
                        match.status == LiveMatchStatus.completed)
                      FilledButton.icon(
                        key: const ValueKey('open-shared-gameplay'),
                        onPressed: () => _openGameplay(match.id),
                        icon: const Icon(Icons.sports_score),
                        label: Text(
                          match.status == LiveMatchStatus.live
                              ? 'Open shared gameplay'
                              : 'Open completed match',
                        ),
                      ),
                  ],
                ),
              ),
            ),
            TextButton.icon(
              onPressed: _busy ? null : _refresh,
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh lobby'),
            ),
          ],
        );
      },
    ),
  ];

  RulebookMode _rulebookMode(LiveGameMode mode) => switch (mode) {
    LiveGameMode.standardSnooker => RulebookMode.standard,
    LiveGameMode.doublesV1 => RulebookMode.doublesV1,
    LiveGameMode.doublesV2 => RulebookMode.doublesV2,
    LiveGameMode.century => RulebookMode.century,
    LiveGameMode.teamCentury => RulebookMode.teamCentury,
    LiveGameMode.shootout => RulebookMode.shootoutTimed,
    LiveGameMode.points => RulebookMode.points,
  };

  String _modeLabel(LiveGameMode mode) => switch (mode) {
    LiveGameMode.standardSnooker => 'Standard Snooker',
    LiveGameMode.doublesV1 => 'Doubles V1',
    LiveGameMode.doublesV2 => 'Doubles V2',
    LiveGameMode.century => 'Century',
    LiveGameMode.teamCentury => 'Team Century',
    LiveGameMode.shootout => 'Shootout',
    LiveGameMode.points => 'Points',
  };

  List<LiveMatchParticipant> _activePlayers(LiveMatchSnapshot match) => match
      .participants
      .where(
        (player) =>
            player.approvalStatus == LiveApprovalStatus.approved &&
            player.role != LiveParticipantRole.viewer,
      )
      .toList(growable: false);

  List<Widget> _startSettingsControls(LiveMatchSnapshot match) {
    final players = _activePlayers(match);
    if (match.mode == LiveGameMode.century &&
        match.settings['targetMode'] == 'individual') {
      return [
        const SizedBox(height: 12),
        const Text('Individual target assignments'),
        for (final player in players)
          TextField(
            key: ValueKey('live-start-century-target-${player.userId}'),
            controller: _individualCenturyTargets.putIfAbsent(
              player.userId,
              TextEditingController.new,
            ),
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Target for ${_shortId(player.userId)}',
            ),
          ),
      ];
    }
    if (match.mode == LiveGameMode.teamCentury) {
      return [
        const SizedBox(height: 12),
        const Text('Team assignments'),
        for (final player in players)
          DropdownButtonFormField<String>(
            key: ValueKey('live-start-team-${player.userId}'),
            initialValue: _teamCenturyAssignments[player.userId],
            decoration: InputDecoration(
              labelText: 'Team for ${_shortId(player.userId)}',
            ),
            items: const [
              DropdownMenuItem(value: 'a', child: Text('Team A')),
              DropdownMenuItem(value: 'b', child: Text('Team B')),
            ],
            onChanged: _busy
                ? null
                : (team) => setState(() {
                    if (team == null) {
                      _teamCenturyAssignments.remove(player.userId);
                    } else {
                      _teamCenturyAssignments[player.userId] = team;
                    }
                  }),
          ),
      ];
    }
    return const [];
  }

  Map<String, Object?>? _startSettingsFor(LiveMatchSnapshot match) {
    final players = _activePlayers(match);
    if (match.mode == LiveGameMode.century &&
        match.settings['targetMode'] == 'individual') {
      final targets = <String, int>{};
      for (final player in players) {
        final target = int.tryParse(
          _individualCenturyTargets[player.userId]?.text.trim() ?? '',
        );
        if (target == null || target <= 0) {
          setState(
            () => _error = 'Enter a positive target for every approved player.',
          );
          return null;
        }
        targets[player.userId] = target;
      }
      if (targets.length != players.length) {
        setState(() => _error = 'The active Century roster is empty.');
        return null;
      }
      return {'targets': targets};
    }
    if (match.mode == LiveGameMode.teamCentury) {
      if (![2, 4, 6, 8].contains(players.length)) {
        setState(
          () => _error =
              'Team Century needs 2, 4, 6, or 8 approved players to start.',
        );
        return null;
      }
      if (players.any(
        (player) => !_teamCenturyAssignments.containsKey(player.userId),
      )) {
        setState(() => _error = 'Assign every approved player to a team.');
        return null;
      }
      final teams = players
          .map((player) => _teamCenturyAssignments[player.userId])
          .toList();
      if (teams.where((team) => team == 'a').length != players.length ~/ 2 ||
          teams.where((team) => team == 'b').length != players.length ~/ 2) {
        setState(() => _error = 'Team Century teams must have equal players.');
        return null;
      }
      return {
        'teamByPlayer': {
          for (final player in players)
            player.userId: _teamCenturyAssignments[player.userId],
        },
      };
    }
    return const {};
  }

  Future<void> _startMatch(String matchId, LiveMatchSnapshot match) async {
    final settings = _startSettingsFor(match);
    if (settings == null) return;
    await _run(() async {
      await widget.matches.start(matchId, startSettings: settings);
    });
    if (mounted && _error == null) await _openGameplay(matchId);
  }

  Future<void> _openGameplay(String matchId) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SharedLiveGameplayScreen(
          accountId: widget.accountId,
          matchId: matchId,
          matches: widget.matches,
          realtime: widget.realtime,
        ),
      ),
    );
    if (!mounted) return;
    try {
      await _reloadSnapshot(matchId);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  Future<void> _reloadSnapshot(String matchId) async {
    final snapshot = await widget.matches.read(matchId);
    if (!mounted) return;
    setState(() {
      _latestSnapshot = snapshot;
      // A StreamBuilder keeps its last event after a child gameplay route is
      // popped. Replacing the stream makes that canonical read visible while
      // also establishing a fresh realtime subscription for subsequent events.
      _watchedMatchId = matchId;
      _matchStream = widget.realtime.watch(matchId);
    });
  }

  LiveMatchSnapshot _preferNewestSnapshot(LiveMatchSnapshot candidate) {
    final current = _latestSnapshot;
    if (current != null && current.id == candidate.id) {
      final candidateStatusRank = _statusRank(candidate.status);
      final currentStatusRank = _statusRank(current.status);
      if (candidate.sequence < current.sequence ||
          candidateStatusRank < currentStatusRank) {
        return current;
      }
    }
    _latestSnapshot = candidate;
    return candidate;
  }

  int _statusRank(LiveMatchStatus status) => switch (status) {
    LiveMatchStatus.joining => 0,
    LiveMatchStatus.live => 1,
    LiveMatchStatus.completed || LiveMatchStatus.cancelled => 2,
  };

  void _ensureHeartbeat(LiveMatchSnapshot match) {
    if (match.status != LiveMatchStatus.joining &&
        match.status != LiveMatchStatus.live) {
      _heartbeatTimer?.cancel();
      _heartbeatTimer = null;
      _heartbeatMatchId = null;
      return;
    }
    if (_heartbeatMatchId == match.id) return;
    _heartbeatTimer?.cancel();
    _heartbeatMatchId = match.id;
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      unawaited(() async {
        try {
          await widget.matches.heartbeat(match.id);
        } catch (_) {
          // A transient heartbeat error is retried on the next interval.
        }
      }());
    });
  }

  Stream<LiveMatchSnapshot> _watch(String matchId) {
    if (_watchedMatchId != matchId || _matchStream == null) {
      _watchedMatchId = matchId;
      _matchStream = widget.realtime.watch(matchId);
    }
    return _matchStream!;
  }

  String _shortId(String id) => id.length < 12 ? id : '${id.substring(0, 8)}…';

  List<LiveParticipantRole> _rolesForJoin(
    LiveGameMode mode,
    LiveMatchStatus status,
  ) {
    if (status == LiveMatchStatus.joining) {
      return const [
        LiveParticipantRole.participant,
        LiveParticipantRole.scorer,
        LiveParticipantRole.viewer,
      ];
    }
    if (mode == LiveGameMode.points) {
      return const [
        LiveParticipantRole.participant,
        LiveParticipantRole.viewer,
      ];
    }
    return const [LiveParticipantRole.viewer];
  }

  String _newIdempotencyKey() {
    final random = math.Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final value = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${value.substring(0, 8)}-${value.substring(8, 12)}-'
        '${value.substring(12, 16)}-${value.substring(16, 20)}-'
        '${value.substring(20)}';
  }
}

class _InviteScannerScreen extends StatelessWidget {
  const _InviteScannerScreen();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Scan match QR')),
    body: MobileScanner(
      onDetect: (capture) {
        final value = capture.barcodes
            .map((barcode) => barcode.rawValue)
            .whereType<String>()
            .firstOrNull;
        if (value != null) Navigator.of(context).pop(value);
      },
    ),
  );
}

class _Notice extends StatelessWidget {
  const _Notice(this.message, {this.isError = false});
  final String message;
  final bool isError;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Text(
        message,
        style: TextStyle(
          color: isError ? Theme.of(context).colorScheme.error : null,
        ),
      ),
    ),
  );
}
