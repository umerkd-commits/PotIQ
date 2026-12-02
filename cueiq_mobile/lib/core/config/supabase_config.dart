import 'dart:convert';

/// Public Supabase client configuration.
///
/// Values come from `--dart-define-from-file=env.json`. The anon key is the
/// public client key. The service-role key is rejected and never stored here.
class SupabaseConfig {
  const SupabaseConfig._({
    required this.url,
    required this.anonKey,
    required this.isConfigured,
    required this.configurationError,
  });

  factory SupabaseConfig.fromEnvironment() {
    return SupabaseConfig.fromValues(
      url: const String.fromEnvironment('SUPABASE_URL'),
      anonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
    );
  }

  factory SupabaseConfig.fromValues({
    required String url,
    required String anonKey,
  }) {
    final trimmedUrl = url.trim();
    final trimmedKey = anonKey.trim();

    if (trimmedUrl.isEmpty || trimmedKey.isEmpty) {
      return const SupabaseConfig._(
        url: '',
        anonKey: '',
        isConfigured: false,
        configurationError:
            'Add SUPABASE_URL and SUPABASE_ANON_KEY to env.json, then run '
            'flutter run --dart-define-from-file=env.json.',
      );
    }

    if (_isPlaceholder(trimmedUrl) || _isPlaceholder(trimmedKey)) {
      return const SupabaseConfig._(
        url: '',
        anonKey: '',
        isConfigured: false,
        configurationError:
            'Replace the example Supabase URL and anon key in env.json.',
      );
    }

    final uri = Uri.tryParse(trimmedUrl);
    final host = uri?.host ?? '';
    final localHost = host == 'localhost' || host == '127.0.0.1';
    final allowedScheme =
        uri != null &&
        uri.hasAuthority &&
        (uri.scheme == 'https' || (uri.scheme == 'http' && localHost));
    if (!allowedScheme) {
      return const SupabaseConfig._(
        url: '',
        anonKey: '',
        isConfigured: false,
        configurationError:
            'SUPABASE_URL must be an https URL, or http://localhost for a local Supabase project.',
      );
    }

    if (_isServiceRoleKey(trimmedKey)) {
      return const SupabaseConfig._(
        url: '',
        anonKey: '',
        isConfigured: false,
        configurationError:
            'This key is a service-role key. PotIQ will not start with it. Use the anon key.',
      );
    }

    return SupabaseConfig._(
      url: trimmedUrl,
      anonKey: trimmedKey,
      isConfigured: true,
      configurationError: null,
    );
  }

  final String url;
  final String anonKey;
  final bool isConfigured;
  final String? configurationError;

  static bool _isPlaceholder(String value) {
    final normalized = value.toUpperCase();
    return normalized.contains('YOUR_PROJECT') ||
        normalized.contains('YOUR_SUPABASE');
  }

  static bool _isServiceRoleKey(String key) {
    final parts = key.split('.');
    if (parts.length < 2) {
      return false;
    }
    try {
      final payload = utf8.decode(
        base64Url.decode(base64Url.normalize(parts[1])),
      );
      return payload.contains('"role":"service_role"') ||
          payload.contains('"role": "service_role"');
    } on FormatException {
      return false;
    }
  }
}
