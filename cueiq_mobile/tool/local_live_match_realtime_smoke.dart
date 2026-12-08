import 'dart:async';
import 'dart:io';

import 'package:cueiq_mobile/features/live_match/live_match_realtime.dart';
import 'package:cueiq_mobile/features/live_match/live_match_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  final url = Platform.environment['POTIQ_LOCAL_SUPABASE_URL'];
  final anonKey = Platform.environment['POTIQ_LOCAL_SUPABASE_ANON_KEY'];
  final email = Platform.environment['POTIQ_LOCAL_TEST_EMAIL'];
  final password = Platform.environment['POTIQ_LOCAL_TEST_PASSWORD'];
  final matchId = Platform.environment['POTIQ_LOCAL_MATCH_ID'];
  if ([
    url,
    anonKey,
    email,
    password,
    matchId,
  ].any((value) => value == null || value.isEmpty)) {
    stderr.writeln('Local Realtime smoke configuration is incomplete.');
    exitCode = 64;
    return;
  }

  final client = SupabaseClient(url!, anonKey!);
  try {
    final auth = await client.auth.signInWithPassword(
      email: email!,
      password: password!,
    );
    if (auth.session == null) {
      stderr.writeln('Local test account could not authenticate.');
      exitCode = 65;
      return;
    }

    final matches = LiveMatchRepository(SupabaseLiveMatchTransport(client));
    final initial = await matches.read(matchId!);
    final stream = LiveMatchRealtime(
      client: client,
      matches: matches,
    ).watch(matchId);
    final updates = StreamIterator<LiveMatchSnapshot>(stream);
    if (!await updates.moveNext().timeout(const Duration(seconds: 10))) {
      stderr.writeln(
        'Local Realtime stream closed before its initial snapshot.',
      );
      exitCode = 66;
      await updates.cancel();
      return;
    }
    final first = updates.current;
    if (first.sequence < initial.sequence) {
      stderr.writeln('Local Realtime initial snapshot is behind history.');
      exitCode = 66;
      await updates.cancel();
      return;
    }
    stdout.writeln('READY ${first.sequence}');
    await stdout.flush();

    LiveMatchSnapshot? updated;
    while (await updates.moveNext().timeout(const Duration(seconds: 15))) {
      if (updates.current.sequence > first.sequence) {
        updated = updates.current;
        break;
      }
    }
    await updates.cancel();
    if (updated == null) {
      stderr.writeln('Local Realtime stream closed before a new event.');
      exitCode = 67;
      return;
    }
    stdout.writeln('RECEIVED ${updated.sequence}');
    await stdout.flush();
  } on TimeoutException {
    stderr.writeln('Local Realtime event was not received before timeout.');
    exitCode = 67;
  } catch (_) {
    // Keep auth tokens, URLs and raw backend payloads out of test output.
    stderr.writeln('Local Flutter Realtime smoke failed.');
    exitCode = 1;
  } finally {
    await client.removeAllChannels();
    await client.auth.signOut();
    await client.dispose();
  }
}
