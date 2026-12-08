import 'package:material_ui/material_ui.dart';

import '../../core/theme/potiq_colors.dart';
import 'player_avatar.dart';

class AvatarSelectionSheet extends StatefulWidget {
  const AvatarSelectionSheet({super.key, required this.currentAvatarId});

  final String currentAvatarId;

  @override
  State<AvatarSelectionSheet> createState() => _AvatarSelectionSheetState();
}

class _AvatarSelectionSheetState extends State<AvatarSelectionSheet> {
  late String _selectedId = CueAvatarCatalog.byId(widget.currentAvatarId).id;

  @override
  Widget build(BuildContext context) {
    final selected = CueAvatarCatalog.byId(_selectedId);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          18,
          18,
          18 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .78,
          child: Column(
            children: [
              const Text(
                'Choose your avatar',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 5),
              const Text(
                'Built-in cue-sports artwork. Your choice syncs to your account.',
                style: TextStyle(color: PotiqColors.textSecondary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              PlayerAvatar(avatarId: selected.id, size: 72),
              const SizedBox(height: 4),
              Text(
                selected.name,
                key: const Key('avatar-preview-name'),
                style: const TextStyle(
                  color: PotiqColors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: GridView.builder(
                  key: const Key('avatar-selection-grid'),
                  itemCount: CueAvatarCatalog.definitions.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: .9,
                  ),
                  itemBuilder: (context, index) {
                    final avatar = CueAvatarCatalog.definitions[index];
                    final isSelected = avatar.id == _selectedId;
                    return Semantics(
                      button: true,
                      selected: isSelected,
                      label: avatar.name,
                      child: InkWell(
                        key: Key('avatar-option-${avatar.id}'),
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() => _selectedId = avatar.id),
                        child: Container(
                          decoration: BoxDecoration(
                            color: PotiqColors.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isSelected
                                  ? PotiqColors.emerald
                                  : PotiqColors.borderSubtle,
                              width: isSelected ? 1.6 : 1,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              PlayerAvatar(avatarId: avatar.id, size: 48),
                              const SizedBox(height: 4),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 3,
                                ),
                                child: Text(
                                  avatar.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: PotiqColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('avatar-selection-save'),
                  onPressed: () => Navigator.of(context).pop(_selectedId),
                  child: const Text('Save avatar'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
