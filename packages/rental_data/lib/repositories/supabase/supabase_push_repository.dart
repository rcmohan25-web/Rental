import 'package:supabase_flutter/supabase_flutter.dart';

import '../push_repository.dart';
import 'supabase_helpers.dart';

/// Device tokens and preferences through the Build 1.2 RPCs.
class SupabasePushRepository implements PushRepository {
  SupabasePushRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<void> registerDeviceToken(
    String token, {
    String platform = 'android',
    String? appVersion,
  }) =>
      guarded(() async {
        await _client.rpc(
          'register_device_token',
          params: {
            'p_token': token.trim(),
            'p_platform': platform,
            'p_app_version': appVersion,
          },
        );
      });

  @override
  Future<void> removeDeviceToken(String token) => guarded(() async {
        await _client
            .rpc('remove_device_token', params: {'p_token': token.trim()});
      });

  @override
  Future<NotificationPreferences> getPreferences() => guarded(() async {
        return NotificationPreferences.fromJson(
          asRow(await _client.rpc('get_my_notification_preferences')),
        );
      });

  @override
  Future<NotificationPreferences> setPreferences({
    bool? pushEnabled,
    bool? emailEnabled,
    Set<String>? mutedEvents,
  }) =>
      guarded(() async {
        return NotificationPreferences.fromJson(
          asRow(
            await _client.rpc(
              'set_my_notification_preferences',
              params: {
                'p_push_enabled': pushEnabled,
                'p_email_enabled': emailEnabled,
                'p_muted_events': mutedEvents?.toList(),
              },
            ),
          ),
        );
      });

  @override
  Future<AdminDeliveryStatus> adminDeliveryStatus() => guarded(() async {
        return AdminDeliveryStatus.fromJson(
          asRow(await _client.rpc('admin_delivery_status')),
        );
      });
}
