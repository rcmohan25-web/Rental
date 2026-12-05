/// Build-time configuration. Values come from
/// `--dart-define-from-file=../../env/dev.json` (see env/README.md).
/// Only the anon key is ever used in the apps.
abstract final class AppEnv {
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY');

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  /// Build 0.8: shown at the bottom of the side navigation. Release builds pass
  /// --dart-define=APP_VERSION from pubspec.yaml.
  static const String appVersion =
      String.fromEnvironment('APP_VERSION', defaultValue: '1.0.0+1');

  // Build 1.6: Sentry (free tier). Empty = crash reporting off. The DSN is not a secret but stays in the
  // git-ignored env file or the release workflow's secrets.
  static const String sentryDsn = String.fromEnvironment('SENTRY_DSN');
  static const String sentryEnvironment =
      String.fromEnvironment('SENTRY_ENVIRONMENT', defaultValue: 'development');
}
