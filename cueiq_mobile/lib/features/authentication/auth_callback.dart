import 'package:supabase_flutter/supabase_flutter.dart';

/// Confirmation links return the player to the app through this URI.
const authCallbackUrl = 'potiq://login-callback';

/// True when [uri] is the PotIQ confirmation callback and carries an auth result.
bool isPotiqAuthCallback(Uri uri) {
  if (uri.scheme != 'potiq' || uri.host != 'login-callback') {
    return false;
  }
  return _hasAuthParameters({
    ...uri.queryParameters,
    ...Uri.splitQueryString(uri.fragment),
  });
}

/// Turns the raw callback string into a URI [GoTrueClient.getSessionFromUrl]
/// can read. Returns null when the link is not this app's callback.
Uri? sessionUriFromAuthCallback(String link) {
  final parsed = Uri.tryParse(link);
  if (parsed == null || !isPotiqAuthCallback(parsed)) {
    return null;
  }
  final parameters = {
    ...parsed.queryParameters,
    ...Uri.splitQueryString(parsed.fragment),
  };
  return Uri(scheme: 'https', host: 'auth.invalid', queryParameters: parameters);
}

bool _hasAuthParameters(Map<String, String> parameters) {
  return parameters.containsKey('access_token') ||
      parameters.containsKey('code') ||
      parameters.containsKey('error') ||
      parameters.containsKey('error_code') ||
      parameters.containsKey('error_description');
}

/// Player-facing copy for a confirmation link that did not create a session.
String confirmationLinkMessage(AuthException error) {
  final code = (error.code ?? '').toLowerCase();
  final message = error.message.toLowerCase();
  if (message.contains('code verifier')) {
    return 'Open the confirmation link on the phone where you created the account, then sign in.';
  }
  if (message.contains('already')) {
    return 'This confirmation link has already been used. Sign in with your email and password.';
  }
  if (code == 'otp_expired' ||
      code == 'flow_state_expired' ||
      message.contains('expired')) {
    return 'This confirmation link has expired. Sign in if you already confirmed it, or register again.';
  }
  return 'This confirmation link is invalid. Sign in with your email and password.';
}
