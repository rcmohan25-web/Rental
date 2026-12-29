import 'package:rental_core/rental_core.dart' show AppException;

import '../push_repository.dart';

/// In-memory stand-in with the same rules as the database. Fake data only.
class FakePushRepository implements PushRepository {
  FakePushRepository({this.latency = Duration.zero});

  final Duration latency;

  /// Token -> platform, for tests.
  final Map<String, String> tokens = {};

  static const List<String> knownEvents = [
    'welcome',
    'booking_requested',
    'booking_declined',
    'booking_expired',
    'booking_cancelled',
    'booking_renter_accepted',
    'booking_awaiting_payment',
    'booking_payment_submitted',
    'booking_payment_verified',
    'booking_handed_over',
    'booking_returned',
    'booking_completed',
    'booking_disputed',
    'payout_paid',
    'refund_paid',
    'reminder_return_tomorrow',
    'reminder_return_today',
    'reminder_pickup_today',
    'reminder_pay_now',
    'reminder_request_expiring',
    'review_received',
    'report_reviewed',
    'complaint_received',
    'complaint_in_review',
    'complaint_answered',
  ];
  static const List<String> knownEmailEvents = [
    'booking_renter_accepted',
    'booking_payment_verified',
    'booking_completed',
    'complaint_received',
    'complaint_answered',
  ];

  NotificationPreferences _prefs = const NotificationPreferences(
    pushEnabled: true,
    emailEnabled: true,
    mutedEvents: {},
    events: knownEvents,
    emailEvents: knownEmailEvents,
  );

  @override
  Future<void> registerDeviceToken(
    String token, {
    String platform = 'android',
    String? appVersion,
  }) async {
    await Future<void>.delayed(latency);
    final clean = token.trim();
    if (clean.length < 20 || !{'android', 'ios', 'web'}.contains(platform)) {
      throw const AppException(
        'That device could not be registered.',
        code: 'INVALID_VALUE',
      );
    }
    tokens[clean] = platform;
  }

  @override
  Future<void> removeDeviceToken(String token) async {
    await Future<void>.delayed(latency);
    tokens.remove(token.trim());
  }

  @override
  Future<NotificationPreferences> getPreferences() async {
    await Future<void>.delayed(latency);
    return _prefs;
  }

  @override
  Future<NotificationPreferences> setPreferences({
    bool? pushEnabled,
    bool? emailEnabled,
    Set<String>? mutedEvents,
  }) async {
    await Future<void>.delayed(latency);
    if (mutedEvents != null && !mutedEvents.every(knownEvents.contains)) {
      throw const AppException(
        'Unknown notification type.',
        code: 'INVALID_VALUE',
      );
    }
    _prefs = _prefs.copyWith(
      pushEnabled: pushEnabled,
      emailEnabled: emailEnabled,
      mutedEvents: mutedEvents,
    );
    return _prefs;
  }

  @override
  Future<AdminDeliveryStatus> adminDeliveryStatus() async {
    await Future<void>.delayed(latency);
    // Offline there is no sender: say so honestly.
    return AdminDeliveryStatus(
      pgNet: false,
      vaultConfigured: false,
      devices: tokens.length,
      last24h: const {},
      lastErrors: const [],
    );
  }
}
