import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import 'app.dart';
import 'config/app_env.dart';
import 'shared/monitoring.dart';
import 'shared/push/push_setup.dart';
import 'shared/retry.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // A release build without usable keys stops here. It must never run on in-memory data.
  final problem = checkBackendKeys(
    url: AppEnv.supabaseUrl,
    anonKey: AppEnv.supabaseAnonKey,
    release: kReleaseMode,
  );
  if (problem != null) {
    runApp(
      StartupBlockedApp(title: AppConstants.appName, problem: problem),
    );
    return;
  }
  // A development build without keys (--dart-define-from-file) runs on the in-memory fakes,
  // so every screen can be tried offline.
  if (AppEnv.isConfigured) {
    await RentalBackend.initialize(
      url: AppEnv.supabaseUrl,
      anonKey: AppEnv.supabaseAnonKey,
    );
  }
  // Push needs the Firebase values in the env file; without them
  // it stays off and nothing else changes.
  await PushSetup.initialize();
  // Crash reports when SENTRY_DSN is set (no personal data).
  await Monitoring.run(
    () => runApp(
      const ProviderScope(retry: retryLostConnection, child: RentalApp()),
    ),
  );
}
