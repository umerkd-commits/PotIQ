import 'package:cueiq_mobile/features/player_profile/avatar_selection_sheet.dart';
import 'package:cueiq_mobile/features/player_profile/player_avatar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test(
    'built-in avatar catalog has 32 unique stable IDs and a safe default',
    () {
      final ids = CueAvatarCatalog.definitions.map((item) => item.id).toList();
      expect(ids, hasLength(32));
      expect(ids.toSet(), hasLength(32));
      expect(CueAvatarCatalog.byId('unknown-avatar').id, 'cue_01');
    },
  );

  testWidgets('avatar picker previews and returns the selected built-in ID', (
    tester,
  ) async {
    String? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              onPressed: () => showModalBottomSheet<String>(
                context: context,
                isScrollControlled: true,
                builder: (_) =>
                    const AvatarSelectionSheet(currentAvatarId: 'cue_01'),
              ).then((value) => saved = value),
              child: const Text('Open picker'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open picker'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('avatar-option-ball_03')));
    await tester.pump();
    expect(
      tester.widget<Text>(find.byKey(const Key('avatar-preview-name'))).data,
      'Emerald Green',
    );
    await tester.tap(find.byKey(const Key('avatar-selection-save')));
    await tester.pumpAndSettle();

    expect(saved, 'ball_03');
  });
}
