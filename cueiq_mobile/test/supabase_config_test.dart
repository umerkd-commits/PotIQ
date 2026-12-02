import 'dart:convert';

import 'package:cueiq_mobile/core/config/supabase_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('missing values are not configured', () {
    final config = SupabaseConfig.fromValues(url: '', anonKey: '');
    expect(config.isConfigured, isFalse);
    expect(config.anonKey, isEmpty);
  });

  test('example placeholders are not configured', () {
    final config = SupabaseConfig.fromValues(
      url: 'https://YOUR_PROJECT.supabase.co',
      anonKey: 'YOUR_SUPABASE_ANON_KEY',
    );
    expect(config.isConfigured, isFalse);
  });

  test('anon key and https url are configured', () {
    final config = SupabaseConfig.fromValues(
      url: 'https://example.supabase.co',
      anonKey: _token({'role': 'anon'}),
    );
    expect(config.isConfigured, isTrue);
    expect(config.url, 'https://example.supabase.co');
  });

  test('local http supabase is configured', () {
    final config = SupabaseConfig.fromValues(
      url: 'http://127.0.0.1:54321',
      anonKey: _token({'role': 'anon'}),
    );
    expect(config.isConfigured, isTrue);
  });

  test('non-local http url is rejected', () {
    final config = SupabaseConfig.fromValues(
      url: 'http://example.supabase.co',
      anonKey: _token({'role': 'anon'}),
    );
    expect(config.isConfigured, isFalse);
    expect(config.anonKey, isEmpty);
  });

  test('service-role key is rejected and not retained', () {
    final config = SupabaseConfig.fromValues(
      url: 'https://example.supabase.co',
      anonKey: _token({'role': 'service_role'}),
    );
    expect(config.isConfigured, isFalse);
    expect(config.anonKey, isEmpty);
    expect(config.configurationError, contains('service-role'));
  });
}

String _token(Map<String, Object> payload) {
  String encode(Object value) {
    return base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  }

  return '${encode({'alg': 'none'})}.${encode(payload)}.signature';
}
