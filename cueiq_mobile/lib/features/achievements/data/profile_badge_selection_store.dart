import 'package:shared_preferences/shared_preferences.dart';

/// Stores a player's featured badge choice on this device, scoped by PotIQ
/// account. The badge itself is always revalidated against current match
/// evidence before it is shown, so corrections can hide an unearned badge.
class ProfileBadgeSelectionStore {
  ProfileBadgeSelectionStore({
    Future<SharedPreferences> Function()? preferencesProvider,
  }) : _preferencesProvider =
           preferencesProvider ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _preferencesProvider;

  static String keyFor(String accountId) =>
      'potiq.account.${_validatedAccountId(accountId)}.profile_badge_id';

  Future<String?> load(String accountId) async {
    final preferences = await _preferencesProvider();
    return preferences.getString(keyFor(accountId));
  }

  Future<void> select(String accountId, String badgeId) async {
    final id = badgeId.trim();
    if (id.isEmpty) throw ArgumentError.value(badgeId, 'badgeId');
    final preferences = await _preferencesProvider();
    await preferences.setString(keyFor(accountId), id);
  }

  Future<void> clear(String accountId) async {
    final preferences = await _preferencesProvider();
    await preferences.remove(keyFor(accountId));
  }
}

String _validatedAccountId(String accountId) {
  final id = accountId.trim();
  if (id.isEmpty || id.contains(RegExp(r'[/\\\s]'))) {
    throw ArgumentError.value(accountId, 'accountId');
  }
  return id;
}
