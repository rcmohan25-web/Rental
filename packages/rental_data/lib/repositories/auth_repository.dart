/// What happened after a sign-up.
class SignUpResult {
  const SignUpResult({required this.needsEmailConfirmation});

  /// True when the project requires e-mail confirmation: the account exists
  /// but there is no session until the user enters the code from the e-mail.
  final bool needsEmailConfirmation;
}

/// E-mail and password accounts. Failures throw AppException with one of the
/// client codes INVALID_CREDENTIALS, EMAIL_TAKEN, WEAK_PASSWORD, EMAIL_NOT_CONFIRMED,
/// INVALID_CODE, SAME_PASSWORD, TOO_MANY_REQUESTS, TWO_STEP_REQUIRED or NETWORK
/// (these are not RPC codes, see docs/api-contract.md section 11).
///
/// E-mails carry a one-time code that the user types into the app, never a link.
abstract class AuthRepository {
  /// Null when signed out.
  String? get currentUserId;

  /// The address of the signed-in account. Null when signed out.
  String? get currentEmail;

  /// Emits the current user id first, then again on every sign-in or sign-out.
  Stream<String?> watchUserId();

  /// The profile row is created by the database trigger from [fullName].
  /// [phone] is optional: the app asks for it when it is first needed (PHONE_REQUIRED gate). A number
  /// given here is kept when it is a valid Nepali mobile number that no other account uses; otherwise
  /// the account is still created. An invalid number is refused before sign-up with INVALID_PHONE.
  Future<SignUpResult> signUp({
    required String email,
    required String password,
    required String fullName,
    String? phone,
  });

  /// Finishes a sign-up that needed confirmation, and signs in.
  Future<void> confirmSignUp({required String email, required String code});

  Future<void> resendSignUpCode(String email);

  Future<void> signIn({required String email, required String password});

  Future<void> signOut();

  /// Step 1 of "forgot password". Succeeds for an unknown address too, so nobody
  /// can find out who has an account.
  Future<void> sendPasswordResetCode(String email);

  /// Step 2: signs in with the code. Call [setNewPassword] next.
  Future<void> confirmPasswordResetCode({
    required String email,
    required String code,
  });

  /// Step 3. Signs every other device out.
  Future<void> setNewPassword(String newPassword);

  /// Signs every other device out.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });

  /// Sends one code to the current address and one to [newEmail]. The address
  /// changes once both were given to [confirmEmailChange].
  Future<void> requestEmailChange({
    required String currentPassword,
    required String newEmail,
  });

  /// [email] is the address that received [code]. Call it once per address, in
  /// any order.
  Future<void> confirmEmailChange({
    required String email,
    required String code,
  });
}
