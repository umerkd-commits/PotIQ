import 'dart:async';

import 'package:cueiq_mobile/features/authentication/auth_repository.dart';

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository();

  PlayerAccount? _account;
  final _changes = StreamController<PlayerAccount?>.broadcast();

  @override
  PlayerAccount? get currentAccount => _account;

  @override
  Stream<PlayerAccount?> get accountChanges => _changes.stream;

  @override
  Future<AuthResult> signIn({
    required String email,
    required String password,
  }) async {
    _account = PlayerAccount(
      id: 'player-1',
      email: email.trim(),
      displayName: 'Alex Player',
      username: 'alex',
    );
    _changes.add(_account);
    return const AuthResult.success();
  }

  @override
  Future<AuthResult> register({
    required String displayName,
    required String username,
    required String email,
    required String password,
  }) async {
    _account = PlayerAccount(
      id: 'player-2',
      email: email.trim(),
      displayName: displayName.trim(),
      username: username.trim(),
    );
    _changes.add(_account);
    return const AuthResult.success();
  }

  @override
  Future<void> signOut() async {
    _account = null;
    _changes.add(null);
  }
}
