import 'dart:convert';
import 'dart:io';

import 'package:rental_core/rental_core.dart' show AppException;
import 'package:rental_data/rental_data.dart' show ImageUpload;
import 'package:supabase_flutter/supabase_flutter.dart';

/// The local Supabase stack (`supabase start`) the live tests talk to. The
/// addresses are the fixed ports of supabase/config.toml; the keys come from
/// `supabase status -o env`.
abstract final class LocalStack {
  static const String url = 'http://127.0.0.1:54321';
  static const String _mailUrl = 'http://127.0.0.1:54324';

  static String _env(String name) =>
      Platform.environment[name] ??
      (throw StateError('$name is not set. See docs/development/testing.md.'));

  /// A client as the apps have it: publishable key, no saved session.
  static SupabaseClient appClient() => SupabaseClient(
        url,
        _env('ANON_KEY'),
        authOptions: const AuthClientOptions(
          authFlowType: AuthFlowType.implicit,
          autoRefreshToken: false,
        ),
      );

  /// Makes [userId] an admin, as the owner does by hand in the SQL editor.
  static Future<void> makeAdmin(String userId) => SupabaseClient(
        url,
        _env('SERVICE_ROLE_KEY'),
      ).from('profiles').update({'role': 'admin'}).eq('id', userId);

  /// Lets [userId] switch the marketplace mode, as the owner does in the SQL editor.
  static Future<void> allowModeSwitch(String userId) => SupabaseClient(
        url,
        _env('SERVICE_ROLE_KEY'),
      )
          .from('admin_permissions')
          .insert({'user_id': userId, 'permission': 'marketplace_mode'});

  static int _counter = 0;

  /// An address no earlier run used, so the tests need no database reset.
  static String newEmail(String name) =>
      '$name-${DateTime.now().microsecondsSinceEpoch}-${_counter++}'
      '@example.test';

  /// A valid Nepali mobile number no earlier run used (very likely).
  static String newPhone() {
    final n = DateTime.now().microsecondsSinceEpoch ~/ 10 + _counter++;
    return '98${(n % 100000000).toString().padLeft(8, '0')}';
  }

  /// A retry key no earlier run used.
  static String newUuid() {
    final n = DateTime.now().microsecondsSinceEpoch * 1000 + _counter++;
    return '00000000-0000-4000-8000-'
        '${(n % 0x1000000000000).toRadixString(16).padLeft(12, '0')}';
  }

  /// The bytes behind a signed photo address, as a browser would load them.
  static Future<List<int>> download(String address) async {
    final http = HttpClient();
    try {
      final response = await (await http.getUrl(Uri.parse(address))).close();
      final bytes = await response.expand((part) => part).toList();
      if (response.statusCode != 200) {
        throw StateError('${response.statusCode}: ${utf8.decode(bytes)}');
      }
      return bytes;
    } finally {
      http.close();
    }
  }

  /// The six-digit code in the newest e-mail to [email] whose subject contains
  /// [subject].
  static Future<String> codeFor(String email, {required String subject}) async {
    for (var attempt = 0; attempt < 40; attempt++) {
      final list = await _getJson(
        '$_mailUrl/api/v1/search?query=${Uri.encodeComponent('to:"$email"')}',
      );
      for (final m in list['messages'] as List) {
        final message = m as Map<String, dynamic>;
        if (!(message['Subject'] as String).contains(subject)) continue;
        final body =
            await _getJson('$_mailUrl/api/v1/message/${message['ID']}');
        final code = RegExp(r'>\s*(\d{6})\s*<').firstMatch(
          body['HTML'] as String,
        );
        if (code != null) return code.group(1)!;
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    throw StateError('No e-mail "$subject" with a code for $email');
  }

  static Future<Map<String, dynamic>> _getJson(String address) async {
    final http = HttpClient();
    try {
      final request = await http.getUrl(Uri.parse(address));
      final response = await request.close();
      final text = await response.transform(utf8.decoder).join();
      return jsonDecode(text) as Map<String, dynamic>;
    } finally {
      http.close();
    }
  }
}

/// The error code of a failing [action], or null when it succeeds.
Future<String?> errorCode(Future<Object?> Function() action) async {
  try {
    await action();
    return null;
  } on AppException catch (e) {
    return e.code;
  }
}

/// The smallest JPEG: storage checks the type, not the picture.
final testPhoto = ImageUpload(
  bytes: base64Decode(
    '/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAP//////////////////////////////////////'
    '////////////////////////////////////////////////wgALCAABAAEBAREA/8QAFBABA'
    'AAAAAAAAAAAAAAAAAAAAP/aAAgBAQABPxA=',
  ),
);
