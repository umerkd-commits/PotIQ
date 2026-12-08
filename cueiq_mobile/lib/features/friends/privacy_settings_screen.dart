import 'package:material_ui/material_ui.dart';

import '../../core/theme/potiq_colors.dart';
import '../../core/widgets/potiq_page_background.dart';
import 'friends_repository.dart';

/// Essential account privacy controls remain available on the Free tier.
class PrivacySettingsScreen extends StatefulWidget {
  const PrivacySettingsScreen({super.key, required this.repository});

  final FriendsRepository? repository;

  @override
  State<PrivacySettingsScreen> createState() => _PrivacySettingsScreenState();
}

class _PrivacySettingsScreenState extends State<PrivacySettingsScreen> {
  PlayerVisibility _visibility = const PlayerVisibility();
  var _loading = true;
  var _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repository = widget.repository;
    if (repository == null) {
      setState(() {
        _loading = false;
        _error = 'Privacy settings are unavailable while the account service is offline.';
      });
      return;
    }
    try {
      final value = await repository.loadVisibility();
      if (mounted) setState(() => _visibility = value);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Privacy settings could not be loaded.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _update(PlayerVisibility next) async {
    final repository = widget.repository;
    if (repository == null || _saving) return;
    final previous = _visibility;
    setState(() {
      _visibility = next;
      _saving = true;
      _error = null;
    });
    try {
      await repository.updateVisibility(next);
    } catch (_) {
      if (mounted) {
        setState(() {
          _visibility = previous;
          _error = 'Privacy settings could not be saved. Try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Privacy controls')),
    body: PotiqPageBackground(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          const Text(
            'Choose who can see each part of your PotIQ profile. These choices are enforced by the account service.',
            style: TextStyle(color: PotiqColors.textSecondary, height: 1.5),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: PotiqColors.danger)),
          ],
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            for (final item in [
              (
                'Profile',
                _visibility.profile,
                (value) => _visibility.copyWith(profile: value),
              ),
              (
                'Match results',
                _visibility.matchResults,
                (value) => _visibility.copyWith(matchResults: value),
              ),
              (
                'Statistics',
                _visibility.statistics,
                (value) => _visibility.copyWith(statistics: value),
              ),
              (
                'Rankings',
                _visibility.rankings,
                (value) => _visibility.copyWith(rankings: value),
              ),
              (
                'Activity',
                _visibility.activity,
                (value) => _visibility.copyWith(activity: value),
              ),
            ])
              Card(
                child: ListTile(
                  title: Text(item.$1),
                  trailing: DropdownButton<VisibilityLevel>(
                    value: item.$2,
                    onChanged: _saving || widget.repository == null
                        ? null
                        : (value) {
                            if (value != null) _update(item.$3(value));
                          },
                    items: [
                      for (final level in VisibilityLevel.values)
                        DropdownMenuItem(
                          value: level,
                          child: Text(switch (level) {
                            VisibilityLevel.private => 'Private',
                            VisibilityLevel.friends => 'Friends only',
                            VisibilityLevel.public => 'Public',
                          }),
                        ),
                    ],
                  ),
                ),
              ),
          if (_saving) const LinearProgressIndicator(),
        ],
      ),
    ),
  );
}
