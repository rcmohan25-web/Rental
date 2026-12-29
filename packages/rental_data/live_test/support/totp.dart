import 'package:crypto/crypto.dart';

/// The six digits an authenticator app shows for [secret] now (RFC 6238, the
/// 30-second SHA-1 codes Supabase uses).
String totpCode(String secret) {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  final key = <int>[];
  var bits = 0;
  var value = 0;
  for (final letter in secret.replaceAll('=', '').split('')) {
    value = (value << 5) | alphabet.indexOf(letter);
    bits += 5;
    if (bits >= 8) {
      bits -= 8;
      key.add((value >> bits) & 0xff);
      value &= (1 << bits) - 1;
    }
  }
  var step = DateTime.now().millisecondsSinceEpoch ~/ 30000;
  final counter = List<int>.filled(8, 0);
  for (var i = 7; i >= 0; i--) {
    counter[i] = step & 0xff;
    step >>= 8;
  }
  final hash = Hmac(sha1, key).convert(counter).bytes;
  final offset = hash.last & 0xf;
  final number = ((hash[offset] & 0x7f) << 24) |
      (hash[offset + 1] << 16) |
      (hash[offset + 2] << 8) |
      hash[offset + 3];
  return (number % 1000000).toString().padLeft(6, '0');
}
