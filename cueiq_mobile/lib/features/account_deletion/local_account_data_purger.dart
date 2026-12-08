import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import '../match_archive/personal_match_archive_repository.dart';

class LocalAccountPurgeReport {
  const LocalAccountPurgeReport({
    required this.matchFilesDeleted,
    required this.preferenceKeysDeleted,
  });

  final int matchFilesDeleted;
  final int preferenceKeysDeleted;
}

/// Removes only local snapshots that identify the requested account and
/// preference keys explicitly namespaced to that account. Global device
/// settings and records belonging only to other accounts are retained.
class LocalAccountDataPurger {
  LocalAccountDataPurger({
    required this.root,
    Future<SharedPreferences> Function()? preferencesProvider,
  }) : _preferencesProvider =
           preferencesProvider ?? SharedPreferences.getInstance;

  final Directory root;
  final Future<SharedPreferences> Function() _preferencesProvider;

  Future<LocalAccountPurgeReport> purge(String accountId) async {
    final id = accountId.trim();
    if (id.isEmpty) {
      throw ArgumentError.value(accountId, 'accountId');
    }
    var filesDeleted = 0;
    for (final relative in const [
      'matches',
      'doubles-v1/matches',
      'doubles-v2/matches',
      'points/matches',
      'century/matches',
      'team-century/matches',
      'shootout/matches',
      'shootout/events/matches',
    ]) {
      filesDeleted += await _purgeDirectory(
        Directory('${root.path}/$relative'),
        id,
      );
    }

    final preferences = await _preferencesProvider();
    final prefix = 'potiq.account.$id.';
    final keys = preferences.getKeys().where((key) => key.startsWith(prefix));
    var preferencesDeleted = 0;
    for (final key in keys.toList()) {
      if (await preferences.remove(key)) preferencesDeleted++;
    }
    return LocalAccountPurgeReport(
      matchFilesDeleted: filesDeleted,
      preferenceKeysDeleted: preferencesDeleted,
    );
  }

  Future<int> _purgeDirectory(Directory directory, String accountId) async {
    if (!await directory.exists()) return 0;
    var removed = 0;
    final targets = <String>{};
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is! File) continue;
      final path = entity.path;
      if (path.endsWith('.json')) {
        targets.add(path);
      } else if (path.endsWith('.json.prev')) {
        targets.add(path.substring(0, path.length - '.prev'.length));
      } else if (path.endsWith('.json.tmp')) {
        targets.add(path.substring(0, path.length - '.tmp'.length));
      }
    }
    for (final path in targets) {
      final primary = File(path);
      final previous = File('$path.prev');
      final temporary = File('$path.tmp');
      final currentMatches = await _matchesAccount(primary, accountId);
      final previousMatches = await _matchesAccount(previous, accountId);
      final temporaryMatches = await _matchesAccount(temporary, accountId);
      if (!currentMatches && !previousMatches && !temporaryMatches) continue;

      for (final candidate in [primary, previous, temporary]) {
        if (await candidate.exists()) await candidate.delete();
      }
      removed++;
    }
    return removed;
  }

  Future<bool> _matchesAccount(File file, String accountId) async {
    if (!await file.exists()) return false;
    try {
      final value = jsonDecode(await file.readAsString());
      if (value is! Map) return false;
      return archiveBelongsToAccount(
        value.map((key, item) => MapEntry('$key', item)),
        accountId,
      );
    } catch (_) {
      // An unreadable record is never assumed to belong to an account.
      return false;
    }
  }
}
