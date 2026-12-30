import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import 'app.dart';
import 'config/app_env.dart';
import 'config/monitoring.dart';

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
      StartupBlockedApp(title: AppConstants.adminTitle, problem: problem),
    );
    return;
  }
  // A development build without keys (--dart-define-from-file) runs on the in-memory fakes,
  // so every screen can be tried offline (sign in with admin@sapati.test / admin12345).
  if (AppEnv.isConfigured) {
    await RentalBackend.initialize(
      url: AppEnv.supabaseUrl,
      anonKey: AppEnv.supabaseAnonKey,
    );
  }
  // Crash reports when SENTRY_DSN is set (no personal data).
  await Monitoring.run(
    () => runApp(
      const ProviderScope(
        retry: retryLostConnection,
        child: RentalAdminApp(),
      ),
    ),
  );
}
