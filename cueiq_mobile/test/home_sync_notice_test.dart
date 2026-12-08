import 'package:cueiq_mobile/features/authentication/auth_repository.dart';
import 'package:cueiq_mobile/features/home/home_screen.dart';
import 'package:cueiq_mobile/features/snooker/data/memory_match_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'history sync warning opens actionable review and retry actions',
    (tester) async {
      var retries = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            account: const PlayerAccount(
              id: 'account-1',
              email: 'player@example.test',
              displayName: 'Player',
              username: 'player',
            ),
            matches: MemoryMatchRepository(),
            storageNotice:
                'Some match histories need review. Your saved copies are safe.',
            storageConflictCount: 1,
            storageFailureCount: 2,
            onRetryStorageSync: () async => retries++,
          ),
        ),
      );

      expect(find.textContaining('saved copies are safe'), findsOneWidget);
      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      expect(find.text('Match history sync'), findsOneWidget);
      expect(find.textContaining('1 history item'), findsOneWidget);
      expect(find.text('Open History'), findsOneWidget);
      expect(find.text('Retry sync'), findsOneWidget);

      await tester.tap(find.text('Retry sync'));
      await tester.pumpAndSettle();
      expect(retries, 1);
    },
  );
}
