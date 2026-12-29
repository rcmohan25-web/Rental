import 'dart:convert';

/// Why a build must not start. [code] is shown on screen and in the release log.
enum BackendKeysProblem {
  missing(
    'BACKEND_KEYS_MISSING',
    'SUPABASE_URL or SUPABASE_ANON_KEY is not set.',
  ),
  badUrl(
    'BACKEND_URL_INVALID',
    'SUPABASE_URL must be a full https address.',
  ),
  secretKey(
    'BACKEND_KEY_IS_SECRET',
    'SUPABASE_ANON_KEY holds a secret key. Use the publishable (anon) key and '
        'replace the secret key, because it may have been seen.',
  );

  const BackendKeysProblem(this.code, this.explanation);

  final String code;
  final String explanation;
}

/// Checks the backend keys of a build. Null means the build may start.
///
/// Only a development build ([release] false) without any key may start without
/// a backend: it then runs on in-memory data, which has a known admin login. A
/// release build never may.
///
/// Used by both apps at start-up and by `tools/check_backend_keys.dart` in the
/// release workflows, so this file must not import Flutter.
BackendKeysProblem? checkBackendKeys({
  required String url,
  required String anonKey,
  required bool release,
}) {
  final cleanUrl = url.trim();
  final cleanKey = anonKey.trim();
  if (cleanUrl.isEmpty && cleanKey.isEmpty && !release) return null;
  if (cleanUrl.isEmpty || cleanKey.isEmpty) return BackendKeysProblem.missing;
  if (_isSecret(cleanKey)) return BackendKeysProblem.secretKey;

  final uri = Uri.tryParse(cleanUrl);
  final schemeOk = uri != null &&
      (uri.scheme == 'https' || (!release && uri.isScheme('http')));
  if (!schemeOk || uri.host.isEmpty) return BackendKeysProblem.badUrl;
  return null;
}

/// True for a new secret key and for an old service-role token.
bool _isSecret(String key) {
  if (key.startsWith('sb_secret_')) return true;
  final parts = key.split('.');
  if (parts.length != 3) return false;
  try {
    final payload = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );
    return payload is Map && payload['role'] == 'service_role';
  } on FormatException {
    return false;
  }
}
