import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_callback.dart';
import 'auth_repository.dart';

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client) {
    _client.auth.onAuthStateChange.listen(
      (_) {},
      onError: (Object error) {
        if (error is AuthException) {
          _publishNotice(confirmationLinkMessage(error));
        }
      },
    );
    if (!kIsWeb) {
      final links = AppLinks();
      links.stringLinkStream.listen(
        _completeCallback,
        onError: (_) {},
      );
      links.getInitialLinkString().then((link) {
        if (link != null) {
          _completeCallback(link);
        }
      });
    }
  }

  final SupabaseClient _client;
  final _notices = StreamController<String>.broadcast();
  String? _pendingNotice;

  @override
  PlayerAccount? get currentAccount => _accountFromUser(_client.auth.currentUser);

  @override
  Stream<PlayerAccount?> get accountChanges {
    return _client.auth.onAuthStateChange
        .map((state) => _accountFromUser(state.session?.user))
        .handleError((_) {});
  }

  @override
  Stream<String> get authNotices async* {
    final pending = _pendingNotice;
    if (pending != null) {
      yield pending;
    }
    yield* _notices.stream;
  }

  @override
  Future<AuthResult> signIn({
    required String email,
    required String password,
  }) {
    return _guard(() async {
      await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      return const AuthResult.success();
    });
  }

  @override
  Future<AuthResult> register({
    required String displayName,
    required String username,
    required String email,
    required String password,
  }) {
    return _guard(() async {
      final response = await _client.auth.signUp(
        email: email.trim(),
        password: password,
        emailRedirectTo: authCallbackUrl,
        data: {
          'display_name': displayName.trim(),
          'username': username.trim(),
        },
      );
      if (response.session == null) {
        return const AuthResult.confirmationRequired();
      }
      return const AuthResult.success();
    });
  }

  @override
  Future<void> signOut() => _client.auth.signOut();

  Future<AuthResult> _guard(Future<AuthResult> Function() action) async {
    try {
      return await action();
    } on AuthException catch (error) {
      return AuthResult.failure(error.message);
    } catch (_) {
      return const AuthResult.failure(
        'PotIQ could not reach the account service. Check the connection and try again.',
      );
    }
  }

  PlayerAccount? _accountFromUser(User? user) {
    if (user == null) {
      return null;
    }
    final metadata = user.userMetadata ?? const <String, dynamic>{};
    final displayName = _text(metadata['display_name']);
    final username = _text(metadata['username']);
    final email = user.email ?? '';
    return PlayerAccount(
      id: user.id,
      email: email,
      displayName: displayName.isEmpty ? email : displayName,
      username: username,
    );
  }

  final _seenCallbackLinks = <String>{};

  Future<void> _completeCallback(String link) async {
    if (!_seenCallbackLinks.add(link)) {
      return;
    }
    final uri = sessionUriFromAuthCallback(link);
    if (uri == null) {
      return;
    }
    try {
      await _client.auth.getSessionFromUrl(uri);
    } on AuthException catch (error) {
      _publishNotice(confirmationLinkMessage(error));
    }
  }

  void _publishNotice(String message) {
    _pendingNotice = message;
    if (!_notices.isClosed) {
      _notices.add(message);
    }
  }

  String _text(Object? value) {
    if (value is! String) {
      return '';
    }
    return value.trim();
  }
}
