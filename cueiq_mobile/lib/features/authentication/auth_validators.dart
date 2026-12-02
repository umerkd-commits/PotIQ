abstract final class AuthValidators {
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final _username = RegExp(r'^[A-Za-z0-9_]{3,20}$');

  static String? displayName(String? value) {
    final name = value?.trim() ?? '';
    if (name.length < 2 || name.length > 40) {
      return 'Enter a name between 2 and 40 characters.';
    }
    return null;
  }

  static String? username(String? value) {
    final name = value?.trim() ?? '';
    if (!_username.hasMatch(name)) {
      return 'Use 3 to 20 letters, numbers, or underscores.';
    }
    return null;
  }

  static String? email(String? value) {
    final email = value?.trim() ?? '';
    if (!_email.hasMatch(email)) {
      return 'Enter a valid email address.';
    }
    return null;
  }

  static String? password(String? value) {
    final password = value ?? '';
    if (password.length < 8) {
      return 'Use at least 8 characters.';
    }
    return null;
  }
}
