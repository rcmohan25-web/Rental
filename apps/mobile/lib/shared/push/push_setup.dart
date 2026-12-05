import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../../config/app_env.dart';

/// Runs in a background isolate when a push arrives while the app is closed.
/// Android shows the notification itself, so there is nothing to do here.
@pragma('vm:entry-point')
Future<void> rentalBackgroundMessage(RemoteMessage message) async {}

/// Starts Firebase for push (Build 1.2). Owner: Mohan (shared).
abstract final class PushSetup {
  static bool _ready = false;

  /// True when Firebase started: the env file has the four FIREBASE_ values.
  static bool get isReady => _ready;

  static Future<void> initialize() async {
    if (!AppEnv.isFirebaseConfigured || kIsWeb) return;
    try {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: AppEnv.firebaseApiKey,
          appId: AppEnv.firebaseAppId,
          messagingSenderId: AppEnv.firebaseSenderId,
          projectId: AppEnv.firebaseProjectId,
        ),
      );
      FirebaseMessaging.onBackgroundMessage(rentalBackgroundMessage);
      _ready = true;
    } catch (e) {
      // Push is extra: the app keeps working with the in-app bell.
      debugPrint('Push is off: $e');
    }
  }
}
