/// Build-time configuration. Values come from
/// `--dart-define-from-file=../../env/dev.json` (see env/README.md).
/// Only the anon key is ever used in the apps.
abstract final class AppEnv {
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Recorded with every terms tick (`app_version`). Keep equal to pubspec.yaml,
  /// or pass --dart-define=APP_VERSION=... in release builds.
  static const String appVersion =
      String.fromEnvironment('APP_VERSION', defaultValue: '1.0.0+1');

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  // Build 1.2: Firebase Cloud Messaging (push). Values from the Firebase
  // console (google-services.json of the Android app com.sapati.rental):
  // api_key, mobilesdk_app_id, project_number and project_id. They are not
  // secret, but stay in the git-ignored env file. Without them push is off and
  // the in-app bell still works.
  static const String firebaseApiKey =
      String.fromEnvironment('FIREBASE_API_KEY');
  static const String firebaseAppId = String.fromEnvironment('FIREBASE_APP_ID');
  static const String firebaseSenderId =
      String.fromEnvironment('FIREBASE_SENDER_ID');
  static const String firebaseProjectId =
      String.fromEnvironment('FIREBASE_PROJECT_ID');

  static bool get isFirebaseConfigured =>
      firebaseApiKey.isNotEmpty &&
      firebaseAppId.isNotEmpty &&
      firebaseSenderId.isNotEmpty &&
      firebaseProjectId.isNotEmpty;

  // Build 1.6: Sentry (free tier). Empty = crash reporting off. The DSN is not a secret but stays in the
  // git-ignored env file or the release workflow's secrets.
  static const String sentryDsn = String.fromEnvironment('SENTRY_DSN');
  static const String sentryEnvironment =
      String.fromEnvironment('SENTRY_ENVIRONMENT', defaultValue: 'development');
}
