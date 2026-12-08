/// The signed-in player shown in the app.
class PlayerAccount {
  const PlayerAccount({
    required this.id,
    required this.email,
    required this.displayName,
    required this.username,
    this.avatarId = 'cue_01',
  });

  final String id;
  final String email;
  final String displayName;
  final String username;
  final String avatarId;

  String get initials {
    final source = displayName.trim().isEmpty ? username : displayName.trim();
    if (source.isEmpty) {
      return 'P';
    }
    final parts = source.split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }
}

/// Result of a sign-in or registration attempt.
class AuthResult {
  const AuthResult._({this.message, this.confirmationRequired = false});

  const AuthResult.success() : this._();

  const AuthResult.confirmationRequired() : this._(confirmationRequired: true);

  const AuthResult.failure(String message) : this._(message: message);

  final String? message;
  final bool confirmationRequired;

  bool get isSuccess => message == null && !confirmationRequired;
}

/// Account operations used by the player app.
abstract class AuthRepository {
  PlayerAccount? get currentAccount;

  Stream<PlayerAccount?> get accountChanges;

  Future<AuthResult> signIn({required String email, required String password});

  Future<AuthResult> register({
    required String displayName,
    required String username,
    required String email,
    required String password,
  });

  Future<void> signOut();

  /// Messages from an email confirmation link, including expired or invalid links.
  Stream<String> get authNotices;

  /// True while a verified password-recovery callback is waiting for a new password.
  bool get isPasswordRecovery;

  Stream<bool> get passwordRecoveryChanges;

  Future<AuthResult> requestPasswordRecovery({required String email});

  Future<AuthResult> updatePassword({required String password});

  Future<AuthResult> updateProfile({
    required String displayName,
    required String username,
  });

  Future<AuthResult> updateAvatar({required String avatarId});
}
