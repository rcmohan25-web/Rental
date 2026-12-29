import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rental_core/rental_core.dart';

String _jwt(String role) {
  String part(Map<String, Object> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.${part({'role': role})}.signature';
}

void main() {
  const url = 'https://abcdefgh.supabase.co';
  const publishable = 'sb_publishable_abc123';

  BackendKeysProblem? check(String url, String key, {bool release = true}) =>
      checkBackendKeys(url: url, anonKey: key, release: release);

  test('a release build without keys is refused', () {
    expect(check('', ''), BackendKeysProblem.missing);
    expect(check(url, ''), BackendKeysProblem.missing);
    expect(check('', publishable), BackendKeysProblem.missing);
    expect(check('  ', publishable), BackendKeysProblem.missing);
  });

  test('a development build without any key may run on in-memory data', () {
    expect(check('', '', release: false), isNull);
  });

  test('a development build with only one key is a mistake', () {
    expect(check(url, '', release: false), BackendKeysProblem.missing);
    expect(check('', publishable, release: false), BackendKeysProblem.missing);
  });

  test('both kinds of public key are accepted', () {
    expect(check(url, publishable), isNull);
    expect(check(url, _jwt('anon')), isNull);
  });

  test('a release needs an https address', () {
    expect(
      check('http://abcdefgh.supabase.co', publishable),
      BackendKeysProblem.badUrl,
    );
    expect(
      check('abcdefgh.supabase.co', publishable),
      BackendKeysProblem.badUrl,
    );
    expect(check('https://', publishable), BackendKeysProblem.badUrl);
  });

  test('a development build may use a local stack over http', () {
    expect(
      check('http://127.0.0.1:54321', publishable, release: false),
      isNull,
    );
  });

  test('a secret key is refused in every build', () {
    for (final release in [true, false]) {
      expect(
        check(url, 'sb_secret_abc123', release: release),
        BackendKeysProblem.secretKey,
      );
      expect(
        check(url, _jwt('service_role'), release: release),
        BackendKeysProblem.secretKey,
      );
    }
  });
}
