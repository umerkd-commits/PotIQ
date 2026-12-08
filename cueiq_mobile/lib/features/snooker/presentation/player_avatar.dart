import 'package:material_ui/material_ui.dart';

import '../../../core/theme/potiq_colors.dart';
import '../../player_profile/player_avatar.dart' as built_in;
import '../data/match_records.dart';

class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar({
    super.key,
    required this.name,
    this.imageUrl,
    this.avatarId,
    this.guest = false,
    this.radius = 22,
  });

  final String name;
  final String? imageUrl;
  final String? avatarId;
  final bool guest;
  final double radius;

  @override
  Widget build(BuildContext context) {
    if (avatarId != null) {
      return built_in.PlayerAvatar(avatarId: avatarId, size: radius * 2);
    }
    final initials = _initials(name);
    final url = imageUrl;
    return CircleAvatar(
      radius: radius,
      backgroundColor: guest
          ? PotiqColors.surfaceRaised
          : PotiqColors.emeraldSoft,
      foregroundColor: PotiqColors.textPrimary,
      backgroundImage: url == null || url.isEmpty ? null : NetworkImage(url),
      child: url == null || url.isEmpty
          ? Text(
              initials,
              style: TextStyle(
                fontSize: radius * 0.7,
                fontWeight: FontWeight.w700,
              ),
            )
          : null,
    );
  }

  static String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return 'G';
    }
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }
}

class PlayerChip extends StatelessWidget {
  const PlayerChip({super.key, required this.player, this.trailing});

  final MatchParticipant player;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: PlayerAvatar(
        name: player.displayName,
        imageUrl: player.avatarUrl,
        avatarId: player.avatarId,
        guest: player.isGuest,
      ),
      title: Text(player.displayName),
      subtitle: Text(player.isGuest ? 'Guest' : 'Registered player'),
      trailing: trailing,
    );
  }
}
