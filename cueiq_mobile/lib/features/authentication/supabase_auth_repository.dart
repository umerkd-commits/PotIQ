import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_callback.dart';
import 'auth_repository.dart';

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client) {
    _client.auth.onAuthStateChange.listen(
      (state) {
        if (state.event == AuthChangeEvent.passwordRecovery) {
          _setPasswordRecovery(true);
        }
      },
      onError: (Object error) {
        if (error is AuthException) {
          _publishNotice(confirmationLinkMessage(error));
        }
      },
    );
    if (!kIsWeb) {
      final links = AppLinks();
      links.stringLinkStream.listen(_completeCallback, onError: (_) {});
      links.getInitialLinkString().then((link) {
        if (link != null) {
          _completeCallback(link);
        }
      });
    }
  }

  final SupabaseClient _client;
  final _notices = StreamController<String>.broadcast();
  final _passwordRecovery = StreamController<bool>.broadcast();
  String? _pendingNotice;
  bool _isPasswordRecovery = false;

  @override
  PlayerAccount? get currentAccount =>
      _accountFromUser(_client.auth.currentUser);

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
  bool get isPasswordRecovery => _isPasswordRecovery;

  @override
  Stream<bool> get passwordRecoveryChanges => _passwordRecovery.stream;

  @override
  Future<AuthResult> signIn({required String email, required String password}) {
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
        data: {'display_name': displayName.trim(), 'username': username.trim()},
      );
      if (response.session == null) {
        return const AuthResult.confirmationRequired();
      }
      return const AuthResult.success();
    });
  }

  @override
  Future<void> signOut() => _client.auth.signOut();

  @override
  Future<AuthResult> requestPasswordRecovery({required String email}) {
    return _guard(() async {
      await _client.auth.resetPasswordForEmail(
        email.trim(),
        redirectTo: authCallbackUrl,
      );
      return const AuthResult.success();
    });
  }

  @override
  Future<AuthResult> updatePassword({required String password}) {
    return _guard(() async {
      await _client.auth.updateUser(UserAttributes(password: password));
      _setPasswordRecovery(false);
      return const AuthResult.success();
    });
  }

  @override
  Future<AuthResult> updateProfile({
    required String displayName,
    required String username,
  }) async {
    try {
      await _client.rpc(
        'update_my_profile',
        params: {
          'p_display_name': displayName.trim(),
          'p_username': username.trim(),
        },
      );
      await _client.auth.refreshSession();
      return const AuthResult.success();
    } on PostgrestException catch (error) {
      return AuthResult.failure(error.message);
    } on AuthException catch (error) {
      return AuthResult.failure(error.message);
    } catch (_) {
      return const AuthResult.failure(
        'PotIQ could not update your profile. Check the connection and try again.',
      );
    }
  }

  @override
  Future<AuthResult> updateAvatar({required String avatarId}) async {
    try {
      await _client.rpc(
        'update_my_avatar',
        params: {'p_avatar_id': avatarId.trim()},
      );
      await _client.auth.refreshSession();
      return const AuthResult.success();
    } on PostgrestException catch (error) {
      return AuthResult.failure(error.message);
    } on AuthException catch (error) {
      return AuthResult.failure(error.message);
    } catch (_) {
      return const AuthResult.failure(
        'PotIQ could not save your avatar. Check the connection and try again.',
      );
    }
  }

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
      avatarId: _text(metadata['avatar_id']).isEmpty
          ? 'cue_01'
          : _text(metadata['avatar_id']),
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

  void _setPasswordRecovery(bool value) {
    _isPasswordRecovery = value;
    if (!_passwordRecovery.isClosed) _passwordRecovery.add(value);
  }

  String _text(Object? value) {
    if (value is! String) {
      return '';
    }
    return value.trim();
  }
}
