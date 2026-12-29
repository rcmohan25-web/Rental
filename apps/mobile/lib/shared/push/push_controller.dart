import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_data/rental_data.dart';

import '../../config/app_env.dart';
import '../../features/notifications/application/notification_providers.dart';
import '../../features/notifications/application/notification_text.dart';
import '../../router/mobile_router.dart';
import 'push_setup.dart';

/// Shows a banner when a push arrives while the app is open.
final rootMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// Whether this phone can receive push right now (shown in the settings).
enum PushAvailability { notSetUp, notAllowed, on }

/// Registers this phone for push after sign-in, removes it before sign-out,
/// and opens the right screen when a push is tapped. Does nothing when
/// Firebase is not set up.
class PushController {
  PushController(this._ref);

  final Ref _ref;
  final List<StreamSubscription<Object?>> _subscriptions = [];
  String? _token;
  bool _started = false;
  PushAvailability _availability = PushAvailability.notSetUp;

  PushAvailability get availability =>
      PushSetup.isReady ? _availability : PushAvailability.notSetUp;

  /// Called when a user is signed in. Safe to call more than once.
  Future<void> start() async {
    if (!PushSetup.isReady || _started) return;
    _started = true;
    final messaging = FirebaseMessaging.instance;
    try {
      final settings = await messaging.requestPermission();
      final allowed =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
              settings.authorizationStatus == AuthorizationStatus.provisional;
      _availability =
          allowed ? PushAvailability.on : PushAvailability.notAllowed;
      if (!allowed) return;
      // firebase_messaging 17: listen to onRegistered (first token and every
      // new one), then register(). If no token came after 15 seconds, ask
      // once with the older call as a fallback.
      _subscriptions.add(messaging.onRegistered.listen(_register));
      await messaging.register();
      unawaited(_fallbackToken(messaging));
      _subscriptions
        ..add(FirebaseMessaging.onMessage.listen(_onForeground))
        ..add(FirebaseMessaging.onMessageOpenedApp.listen(open));
      final initial = await messaging.getInitialMessage();
      if (initial != null) open(initial);
    } catch (e) {
      debugPrint('Push registration failed: $e');
    }
  }

  Future<void> _fallbackToken(FirebaseMessaging messaging) async {
    await Future<void>.delayed(const Duration(seconds: 15));
    if (_token != null || !_started) return;
    try {
      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      if (token != null && _token == null) await _register(token);
    } catch (_) {
      // onRegistered may still deliver it.
    }
  }

  /// Called before sign-out, while the session still exists.
  Future<void> beforeSignOut() async {
    final token = _token;
    _token = null;
    _started = false;
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    _subscriptions.clear();
    if (token == null) return;
    try {
      await _ref.read(pushRepositoryProvider).removeDeviceToken(token);
    } catch (_) {
      // The next sign-in on this phone moves the token anyway.
    }
  }

  Future<void> _register(String token) async {
    _token = token;
    try {
      await _ref.read(pushRepositoryProvider).registerDeviceToken(
            token,
            appVersion: AppEnv.appVersion,
          );
    } catch (e) {
      debugPrint('Push token not saved: $e');
    }
  }

  void _onForeground(RemoteMessage message) {
    _ref.invalidate(notificationsProvider);
    final title = message.notification?.title ?? 'New update';
    rootMessengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text(title),
        action: SnackBarAction(label: 'Open', onPressed: () => open(message)),
      ),
    );
  }

  /// Opens the screen of a tapped push on top of what is open.
  void open(RemoteMessage message) {
    final n = notificationFromPushData(message.data);
    if (n == null) return;
    unawaited(_markRead(n.id));
    final route = notificationCopy(n).route ?? '/notifications';
    unawaited(_ref.read(mobileRouterProvider).push(route));
  }

  Future<void> _markRead(String id) async {
    try {
      await _ref.read(notificationRepositoryProvider).markRead(ids: [id]);
      _ref.invalidate(notificationsProvider);
    } catch (_) {
      // Opening the screen matters more than the read mark.
    }
  }

  void dispose() {
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
  }
}

/// The notification a push stands for, from its data block (sent by the
/// deliver-notifications Edge Function). Null when the data is not ours.
AppNotification? notificationFromPushData(Map<String, dynamic> data) {
  final id = data['notification_id'];
  final event = data['event'];
  if (id is! String || id.isEmpty || event is! String || event.isEmpty) {
    return null;
  }
  String? text(String key) {
    final v = data[key];
    return v is String && v.isNotEmpty ? v : null;
  }

  return AppNotification(
    id: id,
    event: event,
    createdAt: DateTime.now(),
    bookingId: text('booking_id'),
    conversationId: text('conversation_id'),
    itemTitle: text('item_title'),
    role: NotificationRole.fromWire(text('role')),
  );
}

final pushControllerProvider = Provider<PushController>((ref) {
  final controller = PushController(ref);
  ref.onDispose(controller.dispose);
  return controller;
});
