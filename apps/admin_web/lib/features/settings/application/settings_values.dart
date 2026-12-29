import 'package:rental_core/rental_core.dart';

/// How a setting is typed and shown. Rates are typed as percent but stored as fractions.
enum SettingKind {
  percent,
  wholeNpr,
  hours,
  days,
  minutes,
  multiplier,
  flag,

  /// One line, at most 200 characters. May be empty.
  text
}

class SettingSpec {
  const SettingSpec(
    this.key,
    this.label,
    this.help,
    this.kind, {
    this.minimum = 0,
    this.maximum,
  });

  final String key;
  final String label;
  final String help;
  final SettingKind kind;

  /// Smallest allowed number (expiry and legal period must be above 0).
  final num minimum;

  /// Largest allowed whole number, or null.
  final int? maximum;
}

/// Shown to everyone in the app (Help and contact), also before sign-in.
/// Copy them from the registration papers, never guess.
const List<SettingSpec> companySpecs = [
  SettingSpec(
    SettingKeys.companyName,
    'Company name',
    'The registered legal name.',
    SettingKind.text,
  ),
  SettingSpec(
    SettingKeys.companyRegistrationNumber,
    'Company registration number',
    'From the registration certificate.',
    SettingKind.text,
  ),
  SettingSpec(
    SettingKeys.companyPan,
    'PAN or VAT number',
    'From the tax office.',
    SettingKind.text,
  ),
  SettingSpec(
    SettingKeys.companyListingNumber,
    'E-commerce listing number',
    'Given by the Department of Commerce when the platform is registered.',
    SettingKind.text,
  ),
  SettingSpec(
    SettingKeys.companyAddress,
    'Registered address',
    'As on the registration certificate.',
    SettingKind.text,
  ),
  SettingSpec(
    SettingKeys.companyContactPerson,
    'Contact person for complaints',
    'Name of the person users can turn to. Ask this person first.',
    SettingKind.text,
  ),
  SettingSpec(
    SettingKeys.supportEmail,
    'Support e-mail',
    'An address someone reads every day. Empty: ${AppConstants.supportEmail}.',
    SettingKind.text,
  ),
  SettingSpec(
    SettingKeys.supportPhone,
    'Support phone',
    'For example +977 1 5550123.',
    SettingKind.text,
  ),
];

const List<SettingSpec> settingSpecs = [
  SettingSpec(
    SettingKeys.commissionRate,
    'Commission rate (%)',
    'Sapati share of the rental fee. The Renter pays no extra fee.',
    SettingKind.percent,
  ),
  SettingSpec(
    SettingKeys.depositRate,
    'Security deposit rate (%)',
    'Share of the declared value held as a refundable deposit.',
    SettingKind.percent,
  ),
  SettingSpec(
    SettingKeys.minDepositAmount,
    'Minimum security deposit (NPR)',
    'The deposit is never below this. Must not exceed the minimum declared value.',
    SettingKind.wholeNpr,
  ),
  SettingSpec(
    SettingKeys.minDeclaredValue,
    'Minimum declared value (NPR)',
    'Smallest declared value a listing may have.',
    SettingKind.wholeNpr,
  ),
  SettingSpec(
    SettingKeys.lateFeeMultiplier,
    'Late fee multiplier',
    'Late fee per late day = daily price x this, taken from the deposit (never more) '
        'and paid to the Renter. Applies to new requests.',
    SettingKind.multiplier,
  ),
  SettingSpec(
    SettingKeys.returnGraceHours,
    'Return grace (hours)',
    'Time after the end date before a return counts as late. Applies to new requests.',
    SettingKind.hours,
  ),
  SettingSpec(
    SettingKeys.legalActionPeriodDays,
    'Legal action period (days)',
    'Days before a non-return case is marked escalated.',
    SettingKind.days,
    minimum: 1,
  ),
  SettingSpec(
    SettingKeys.requestExpiryHours,
    'Request expiry (hours)',
    'An unanswered request expires after this time.',
    SettingKind.hours,
    minimum: 1,
  ),
  SettingSpec(
    SettingKeys.idPhotoRetentionDays,
    'Keep handover ID photos (days)',
    'Borrower face and ID photos of an undisputed booking are deleted this many '
        'days after it is completed (30 approved). Disputed bookings keep their evidence.',
    SettingKind.days,
    minimum: 1,
  ),
  SettingSpec(
    SettingKeys.complaintResponseDays,
    'Answer complaints within (days)',
    'Deadline of a new complaint (1 to 90). 15 is a draft value from summaries '
        'of the E-Commerce Act 2081. A lawyer must confirm it.',
    SettingKind.days,
    minimum: 1,
    maximum: 90,
  ),
  SettingSpec(
    SettingKeys.prohibitedItemsApproved,
    'Prohibited items list approved',
    'Switch on after a lawyer checked the list under Prohibited items. Any '
        'change of the list switches it off again.',
    SettingKind.flag,
  ),
  SettingSpec(
    SettingKeys.autoApproveOrders,
    'Auto approve orders',
    'When both IDs are checked, skip the manual order approval.',
    SettingKind.flag,
  ),
  SettingSpec(
    SettingKeys.phoneRequired,
    'Mobile number required',
    'Users need a saved mobile number before they request, accept or '
        'publish. Applies at once (not a money setting).',
    SettingKind.flag,
  ),
  SettingSpec(
    SettingKeys.gatewayPayments,
    'eSewa online payment (test mode)',
    'Borrowers can pay with eSewa in TEST MODE (no real money); the booking is '
        'verified without an admin. Off: only the QR channels with a proof. '
        'Instant booking needs this on.',
    SettingKind.flag,
  ),
  SettingSpec(
    SettingKeys.paymentHoldMinutes,
    'Instant booking payment time (minutes)',
    'An auto-accepted booking waits this long for its eSewa payment, then '
        'the dates are released (5 to 1440, approved 30).',
    SettingKind.minutes,
    minimum: 5,
  ),
  SettingSpec(
    SettingKeys.deliveryAddressRequired,
    'Delivery address required',
    'The Borrower must pin a delivery address before paying (the Renter '
        'delivers). Applies at once.',
    SettingKind.flag,
  ),
  SettingSpec(
    SettingKeys.adminTwoStepRequired,
    'Two-step sign-in required for admins',
    'Every admin needs a code from an authenticator app on top of the '
        'password. Set up your own first. Applies at once.',
    SettingKind.flag,
  ),
];

/// Turns what the admin typed into the value the database stores.
/// Throws a FormatException whose message is safe to show.
Object parseSettingInput(SettingSpec spec, String text) {
  if (spec.kind == SettingKind.text) {
    final line = text.trim();
    if (line.length > 200) {
      throw const FormatException('Use at most 200 characters.');
    }
    if (line.isNotEmpty &&
        spec.key == SettingKeys.supportEmail &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(line)) {
      throw const FormatException('Enter an e-mail address.');
    }
    if (line.isNotEmpty &&
        spec.key == SettingKeys.supportPhone &&
        !RegExp(r'^\+?[0-9][0-9 ()-]{5,19}$').hasMatch(line)) {
      throw const FormatException('Enter a phone number.');
    }
    return line;
  }
  final raw = text.trim().replaceAll(',', '');
  switch (spec.kind) {
    case SettingKind.percent:
      final p = double.tryParse(raw);
      if (p == null) {
        throw const FormatException('Enter a number, for example 10.');
      }
      final bps = (p * 100).round();
      if ((p * 100 - bps).abs() > 1e-9) {
        throw const FormatException('Use at most two decimals.');
      }
      if (bps < 0 || bps > 10000) {
        throw const FormatException('Enter a value from 0 to 100.');
      }
      return bps / 10000;
    case SettingKind.multiplier:
      final m = double.tryParse(raw);
      if (m == null || m < 0) {
        throw const FormatException('Enter a number, zero or more.');
      }
      return (m * 100).round() / 100;
    case SettingKind.wholeNpr:
    case SettingKind.hours:
    case SettingKind.days:
    case SettingKind.minutes:
      final n = int.tryParse(raw);
      if (n == null) throw const FormatException('Enter a whole number.');
      if (n < spec.minimum) {
        throw FormatException('Enter ${spec.minimum} or more.');
      }
      final max = spec.maximum;
      if (max != null && n > max) {
        throw FormatException('Enter $max or less.');
      }
      return n;
    case SettingKind.flag:
    case SettingKind.text:
      throw const FormatException('Use the switch.');
  }
}

/// Text for the input box from a stored value.
String formatSettingValue(SettingSpec spec, Object? value) {
  if (value is String) return value;
  if (value is! num) return '';
  switch (spec.kind) {
    case SettingKind.percent:
      final bps = (value * 10000).round();
      return bps % 100 == 0 ? '${bps ~/ 100}' : '${bps / 100}';
    case SettingKind.multiplier:
      return '$value';
    case SettingKind.wholeNpr:
    case SettingKind.hours:
    case SettingKind.days:
    case SettingKind.minutes:
      return '${value.toInt()}';
    case SettingKind.flag:
    case SettingKind.text:
      return '';
  }
}
