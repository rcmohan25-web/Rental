import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_data/rental_data.dart';

import 'app.dart';
import 'config/app_env.dart';
import 'shared/monitoring.dart';
import 'shared/push/push_setup.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Without SUPABASE_URL and SUPABASE_ANON_KEY (--dart-define-from-file) the
  // app runs on the in-memory fakes, so every screen can be tried offline.
  if (AppEnv.isConfigured) {
    await RentalBackend.initialize(
      url: AppEnv.supabaseUrl,
      anonKey: AppEnv.supabaseAnonKey,
    );
  }
  // Build 1.2: push needs the Firebase values in the env file; without them
  // it stays off and nothing else changes.
  await PushSetup.initialize();
  // Build 1.6: crash reports when SENTRY_DSN is set (no personal data).
  await Monitoring.run(() => runApp(const ProviderScope(child: RentalApp())));
}
