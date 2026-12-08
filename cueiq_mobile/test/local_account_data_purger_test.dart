import 'dart:convert';
import 'dart:io';

import 'package:cueiq_mobile/features/account_deletion/local_account_data_purger.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'purges only the selected account snapshots and scoped preferences',
    () async {
      SharedPreferences.setMockInitialValues({
        'potiq.account.account-a.theme': 'dark',
        'potiq.account.account-b.theme': 'emerald',
        'shootout_audio_music': true,
      });
      final root = await Directory.systemTemp.createTemp('potiq-local-purge-');
      addTearDown(() => root.delete(recursive: true));

      Future<void> save(String relative, Map<String, Object?> payload) async {
        final file = File('${root.path}/$relative');
        await file.parent.create(recursive: true);
        await file.writeAsString(jsonEncode(payload));
      }

      await save('matches/owned.json', {
        'match': {'id': 'a', 'createdBy': 'account-a', 'players': []},
        'events': const [],
      });
      await File('${root.path}/matches/owned.json')
          .copy('${root.path}/matches/owned.json.prev');
      await save('points/matches/other.json', {
        'match': {'id': 'b', 'createdBy': 'account-b', 'participants': []},
      });
      await save('shootout/matches/played.json', {
        'metadata': const {},
        'snapshot': {
          'match': {'id': 'c', 'createdBy': 'account-a', 'players': const []},
          'events': const [],
        },
      });

      final report = await LocalAccountDataPurger(root: root)
          .purge('account-a');

      expect(report.matchFilesDeleted, 2);
      expect(report.preferenceKeysDeleted, 1);
      expect(await File('${root.path}/matches/owned.json').exists(), isFalse);
      expect(
        await File('${root.path}/matches/owned.json.prev').exists(),
        isFalse,
      );
      expect(
        await File('${root.path}/points/matches/other.json').exists(),
        isTrue,
      );
      expect(
        await File('${root.path}/shootout/matches/played.json').exists(),
        isFalse,
      );
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.containsKey('potiq.account.account-a.theme'), isFalse);
      expect(preferences.containsKey('potiq.account.account-b.theme'), isTrue);
      expect(preferences.containsKey('shootout_audio_music'), isTrue);
    },
  );

  test(
    'does not infer ownership for corrupt snapshots or empty account IDs',
    () async {
      SharedPreferences.setMockInitialValues({});
      final root = await Directory.systemTemp.createTemp('potiq-local-purge-');
      addTearDown(() => root.delete(recursive: true));
      final corrupt = File('${root.path}/matches/corrupt.json');
      await corrupt.parent.create(recursive: true);
      await corrupt.writeAsString('{not-json');
      final purger = LocalAccountDataPurger(root: root);

      await expectLater(purger.purge(' '), throwsArgumentError);
      final report = await purger.purge('account-a');
      expect(report.matchFilesDeleted, 0);
      expect(await corrupt.exists(), isTrue);
    },
  );
}
