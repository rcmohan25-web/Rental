import 'package:equatable/equatable.dart';

/// What the user receives outside the app. The bell in the app
/// always lists everything; these settings only control push and e-mail.
class NotificationPreferences extends Equatable {
  const NotificationPreferences({
    required this.pushEnabled,
    required this.emailEnabled,
    required this.mutedEvents,
    this.events = const [],
    this.emailEvents = const [],
  });

  factory NotificationPreferences.fromJson(Map<String, dynamic> json) =>
      NotificationPreferences(
        pushEnabled: json['push_enabled'] as bool? ?? true,
        emailEnabled: json['email_enabled'] as bool? ?? true,
        mutedEvents: {
          for (final e in (json['muted_events'] as List? ?? const []))
            e as String,
        },
        events: [
          for (final e in (json['events'] as List? ?? const [])) e as String,
        ],
        emailEvents: [
          for (final e in (json['email_events'] as List? ?? const []))
            e as String,
        ],
      );

  final bool pushEnabled;
  final bool emailEnabled;

  /// Event codes that send neither push nor e-mail.
  final Set<String> mutedEvents;

  /// Every event code the server knows (for validation in the UI).
  final List<String> events;

  /// The events that also send an e-mail.
  final List<String> emailEvents;

  bool isMuted(String event) => mutedEvents.contains(event);

  NotificationPreferences copyWith({
    bool? pushEnabled,
    bool? emailEnabled,
    Set<String>? mutedEvents,
  }) =>
      NotificationPreferences(
        pushEnabled: pushEnabled ?? this.pushEnabled,
        emailEnabled: emailEnabled ?? this.emailEnabled,
        mutedEvents: mutedEvents ?? this.mutedEvents,
        events: events,
        emailEvents: emailEvents,
      );

  @override
  List<Object?> get props =>
      [pushEnabled, emailEnabled, mutedEvents, events, emailEvents];
}

/// Admin view of push and e-mail sending (`admin_delivery_status`).
class AdminDeliveryStatus extends Equatable {
  const AdminDeliveryStatus({
    required this.pgNet,
    required this.vaultConfigured,
    required this.devices,
    required this.last24h,
    required this.lastErrors,
    this.stuck = 0,
  });

  factory AdminDeliveryStatus.fromJson(Map<String, dynamic> json) =>
      AdminDeliveryStatus(
        pgNet: json['pg_net'] as bool? ?? false,
        vaultConfigured: json['vault_configured'] as bool? ?? false,
        stuck: (json['stuck'] as num?)?.toInt() ?? 0,
        devices: (json['devices'] as num?)?.toInt() ?? 0,
        last24h: {
          for (final e in ((json['last_24h'] as Map?) ?? const {}).entries)
            e.key as String: (e.value as num).toInt(),
        },
        lastErrors: [
          for (final e in (json['last_errors'] as List? ?? const []))
            ((e as Map)['error'] as String?) ?? '',
        ],
      );

  /// The database can call the Edge Function (pg_net installed).
  final bool pgNet;

  /// The function URL and cron secret are in Vault.
  final bool vaultConfigured;

  /// Messages that could not be sent for more than an hour.
  final int stuck;

  /// Registered phones.
  final int devices;

  /// Counts keyed `<channel>_<status>`, for example `push_sent`.
  final Map<String, int> last24h;

  /// The newest failure messages.
  final List<String> lastErrors;

  bool get ready => pgNet && vaultConfigured;

  int count(String channel, String status) =>
      last24h['${channel}_$status'] ?? 0;

  @override
  List<Object?> get props =>
      [pgNet, vaultConfigured, stuck, devices, last24h, lastErrors];
}

/// Device tokens and notification preferences: RPCs
/// `register_device_token`, `remove_device_token`,
/// `get_my_notification_preferences`, `set_my_notification_preferences`.
abstract class PushRepository {
  /// Saves this phone's Firebase token for the signed-in user. A token that
  /// belonged to another account on the same phone moves to this user.
  Future<void> registerDeviceToken(
    String token, {
    String platform = 'android',
    String? appVersion,
  });

  /// Removes this phone's token (sign-out). Unknown tokens are ignored.
  Future<void> removeDeviceToken(String token);

  Future<NotificationPreferences> getPreferences();

  /// Null keeps the saved value. INVALID_VALUE for an unknown event code.
  Future<NotificationPreferences> setPreferences({
    bool? pushEnabled,
    bool? emailEnabled,
    Set<String>? mutedEvents,
  });

  /// Admins only (NOT_ALLOWED otherwise).
  Future<AdminDeliveryStatus> adminDeliveryStatus();
}
