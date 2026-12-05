import 'dart:async';

import 'package:sentry_flutter/sentry_flutter.dart';

import '../config/app_env.dart';

/// Build 1.6: crash reports to Sentry's free tier. Off unless the build has SENTRY_DSN
/// (--dart-define-from-file or the release workflow). No personal data: no user, no IP address,
/// no screenshots, no breadcrumbs (they can hold request URLs). Owner: Mohan.
abstract final class Monitoring {
  static bool get enabled => AppEnv.sentryDsn.isNotEmpty;

  /// Runs [appRunner] inside Sentry when it is configured, else directly.
  static Future<void> run(FutureOr<void> Function() appRunner) async {
    if (!enabled) {
      await appRunner();
      return;
    }
    await SentryFlutter.init(
      (options) {
        options.dsn = AppEnv.sentryDsn;
        options.environment = AppEnv.sentryEnvironment;
        options.release = 'rental@${AppEnv.appVersion}';
        options.sendDefaultPii = false;
        options.attachScreenshot = false;
        options.maxBreadcrumbs = 0;
        options.tracesSampleRate = 0;
      },
      appRunner: appRunner,
    );
  }
}
