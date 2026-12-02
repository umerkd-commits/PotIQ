import 'package:cueiq_mobile/features/authentication/auth_callback.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('callback URI is the PotIQ login callback', () {
    final uri = Uri.parse(authCallbackUrl);
    expect(authCallbackUrl, 'potiq://login-callback');
    expect(uri.scheme, 'potiq');
    expect(uri.host, 'login-callback');
  });

  test('raw confirmation links become a session URI', () {
    final uri = sessionUriFromAuthCallback(
      'potiq://login-callback?code=abc',
    );
    expect(uri?.queryParameters['code'], 'abc');

    final expired = sessionUriFromAuthCallback(
      'potiq://login-callback?error=access_denied&error_code=otp_expired',
    );
    expect(expired?.queryParameters['error_code'], 'otp_expired');

    expect(
      sessionUriFromAuthCallback('https://example.com/login-callback?code=abc'),
      isNull,
    );
    expect(
      sessionUriFromAuthCallback('potiq://login-callback'),
      isNull,
    );
  });

  test('expired, used, and invalid links have distinct messages', () {
    expect(
      confirmationLinkMessage(
        const AuthException(
          'Email link is invalid or has expired',
          code: 'otp_expired',
        ),
      ),
      contains('expired'),
    );
    expect(
      confirmationLinkMessage(
        const AuthException('Email link has already been used'),
      ),
      contains('already been used'),
    );
    expect(
      confirmationLinkMessage(const AuthException('No access_token detected.')),
      contains('invalid'),
    );
    expect(
      confirmationLinkMessage(
        const AuthException(
          'Code verifier could not be found in local storage.',
        ),
      ),
      contains('phone where you created the account'),
    );
  });
}
