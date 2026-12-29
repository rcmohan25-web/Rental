/// Where the signed-in admin stands with the second sign-in step.
enum TwoStepStatus {
  /// This session passed it.
  done,

  /// An authenticator app is set up; its code is still missing.
  codeNeeded,

  /// No authenticator app yet, and the platform requires one.
  setupNeeded,

  /// No authenticator app yet, and the platform does not require one.
  offered,
}

/// A new key for an authenticator app. Show it once; never store or log it.
class TwoStepKey {
  const TwoStepKey({required this.id, required this.secret, required this.uri});

  final String id;

  /// Typed into the app when the QR code cannot be scanned.
  final String secret;

  /// The `otpauth://` address behind the QR code.
  final String uri;
}

/// Two-step sign-in with an authenticator app (Google Authenticator, 2FAS and
/// others). For admins: the database refuses an admin whose session did not
/// pass the second step (docs/security.md, "Two-step sign-in for admins").
///
/// Failures throw AppException with INVALID_CODE, TOO_MANY_REQUESTS,
/// TWO_STEP_REQUIRED or NETWORK.
abstract class TwoStepRepository {
  Future<TwoStepStatus> status();

  /// Makes a new key. A set-up that was never finished is thrown away.
  /// TWO_STEP_REQUIRED when an app is already set up.
  Future<TwoStepKey> startSetup();

  /// Turns the second step on. This session then counts as [TwoStepStatus.done]
  /// and every other session of the account is signed out.
  Future<void> finishSetup(TwoStepKey key, String code);

  /// The code of the app that is already set up.
  Future<void> enterCode(String code);
}
