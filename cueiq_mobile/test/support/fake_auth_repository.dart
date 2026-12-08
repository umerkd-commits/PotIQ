import 'dart:async';

import 'package:cueiq_mobile/features/authentication/auth_repository.dart';

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository();

  PlayerAccount? _account;
  final _changes = StreamController<PlayerAccount?>.broadcast();
  final _notices = StreamController<String>.broadcast();
  final _recoveryChanges = StreamController<bool>.broadcast();
  bool _isRecovery = false;
  String? requestedRecoveryEmail;
  String? updatedPassword;
  String? _pendingNotice;

  @override
  Stream<String> get authNotices async* {
    final pending = _pendingNotice;
    if (pending != null) {
      yield pending;
    }
    yield* _notices.stream;
  }

  @override
  bool get isPasswordRecovery => _isRecovery;

  @override
  Stream<bool> get passwordRecoveryChanges => _recoveryChanges.stream;

  void beginPasswordRecovery() {
    _isRecovery = true;
    _recoveryChanges.add(true);
  }

  @override
  Future<AuthResult> requestPasswordRecovery({required String email}) async {
    requestedRecoveryEmail = email.trim();
    return const AuthResult.success();
  }

  @override
  Future<AuthResult> updatePassword({required String password}) async {
    updatedPassword = password;
    _isRecovery = false;
    _recoveryChanges.add(false);
    return const AuthResult.success();
  }

  @override
  Future<AuthResult> updateProfile({
    required String displayName,
    required String username,
  }) async {
    final account = _account;
    if (account == null) return const AuthResult.failure('Not signed in.');
    _account = PlayerAccount(
      id: account.id,
      email: account.email,
      displayName: displayName.trim(),
      username: username.trim(),
      avatarId: account.avatarId,
    );
    _changes.add(_account);
    return const AuthResult.success();
  }

  @override
  Future<AuthResult> updateAvatar({required String avatarId}) async {
    final account = _account;
    if (account == null) return const AuthResult.failure('Not signed in.');
    _account = PlayerAccount(
      id: account.id,
      email: account.email,
      displayName: account.displayName,
      username: account.username,
      avatarId: avatarId,
    );
    _changes.add(_account);
    return const AuthResult.success();
  }

  void addAuthNotice(String message) {
    _pendingNotice = message;
    if (!_notices.isClosed) {
      _notices.add(message);
    }
  }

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
