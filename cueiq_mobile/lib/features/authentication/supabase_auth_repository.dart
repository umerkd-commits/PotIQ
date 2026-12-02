import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_repository.dart';

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  @override
  PlayerAccount? get currentAccount => _accountFromUser(_client.auth.currentUser);

  @override
  Stream<PlayerAccount?> get accountChanges {
    return _client.auth.onAuthStateChange.map(
      (state) => _accountFromUser(state.session?.user),
    );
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

  String _text(Object? value) {
    if (value is! String) {
      return '';
    }
    return value.trim();
  }
}
