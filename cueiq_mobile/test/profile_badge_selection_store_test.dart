import 'package:cueiq_mobile/features/achievements/data/profile_badge_selection_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('featured badge selection is isolated per account and can be cleared',
      () async {
    SharedPreferences.setMockInitialValues({});
    final store = ProfileBadgeSelectionStore();

    await store.select('account-a', 'match_first');
    await store.select('account-b', 'break_century');

    expect(await store.load('account-a'), 'match_first');
    expect(await store.load('account-b'), 'break_century');
    await store.clear('account-a');
    expect(await store.load('account-a'), isNull);
    expect(await store.load('account-b'), 'break_century');
  });

  test('invalid account or empty badge identifiers are rejected', () async {
    SharedPreferences.setMockInitialValues({});
    final store = ProfileBadgeSelectionStore();
    expect(() => store.load(' '), throwsArgumentError);
    await expectLater(
      store.select('account-a', '  '),
      throwsArgumentError,
    );
  });
}
