/// Nepali mobile numbers (Build 1.1). The same rule as
/// `rental_private.normalize_phone` in the database: optional +977, 00977 or
/// 977 prefix, spaces, dashes and brackets ignored, then ten digits starting
/// with 96, 97 or 98. Stored and sent in the ten-digit form.
abstract final class NepaliPhone {
  static final RegExp _strip = RegExp(r'[\s\-()]');
  static final RegExp _mobile = RegExp(r'^9[678][0-9]{8}$');

  /// `+977 984-1234567` gives `9841234567`; anything invalid gives null.
  static String? normalize(String? input) {
    var v = (input ?? '').replaceAll(_strip, '');
    if (v.startsWith('+977')) {
      v = v.substring(4);
    } else if (v.startsWith('00977')) {
      v = v.substring(5);
    } else if (v.startsWith('977') && v.length == 13) {
      v = v.substring(3);
    }
    return _mobile.hasMatch(v) ? v : null;
  }

  static bool isValid(String? input) => normalize(input) != null;

  /// Form validator: null when valid, otherwise the message to show.
  static String? validate(String? input) {
    if ((input ?? '').trim().isEmpty) return 'Enter your mobile number.';
    if (!isValid(input)) {
      return 'Enter a Nepali mobile number, for example 98XXXXXXXX.';
    }
    return null;
  }

  /// `9841234567` shown as `+977 984-1234567`.
  static String display(String phone) {
    final n = normalize(phone);
    if (n == null) return phone;
    return '+977 ${n.substring(0, 3)}-${n.substring(3)}';
  }
}
