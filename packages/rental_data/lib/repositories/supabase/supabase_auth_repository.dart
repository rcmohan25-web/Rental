import 'package:rental_core/rental_core.dart' show AppException, NepaliPhone;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth_repository.dart';
import 'supabase_helpers.dart';

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  @override
  String? get currentUserId => _client.auth.currentUser?.id;

  @override
  String? get currentEmail => _client.auth.currentUser?.email;

  @override
  Stream<String?> watchUserId() async* {
    yield currentUserId;
    yield* _client.auth.onAuthStateChange.map((s) => s.session?.user.id);
  }

  @override
  Future<SignUpResult> signUp({
    required String email,
    required String password,
    required String fullName,
    String? phone,
  }) =>
      guarded(() async {
        final cleanPhone = phone == null ? null : NepaliPhone.normalize(phone);
        if (phone != null && cleanPhone == null) {
          throw const AppException(
            'Enter a Nepali mobile number, for example 98XXXXXXXX.',
            code: 'INVALID_PHONE',
          );
        }
        // The database trigger creates the profile from display_name and
        // keeps the phone in profile_private when no other account uses it.
        final response = await _client.auth.signUp(
          email: email.trim(),
          password: password,
          data: {
            'display_name': fullName.trim(),
            if (cleanPhone != null) 'phone': cleanPhone,
          },
        );
        return SignUpResult(needsEmailConfirmation: response.session == null);
      });

  @override
  Future<void> signIn({required String email, required String password}) =>
      guarded(
        () => _client.auth.signInWithPassword(
          email: email.trim(),
          password: password,
        ),
      );

  @override
  Future<void> signOut() => guarded(_client.auth.signOut);

  @override
  Future<void> confirmSignUp({required String email, required String code}) =>
      guarded(() => _verify(email, code, OtpType.signup));

  @override
  Future<void> resendSignUpCode(String email) => guarded(
        () => _client.auth.resend(email: email.trim(), type: OtpType.signup),
      );

  @override
  Future<void> sendPasswordResetCode(String email) =>
      guarded(() => _client.auth.resetPasswordForEmail(email.trim()));

  @override
  Future<void> confirmPasswordResetCode({
    required String email,
    required String code,
  }) =>
      guarded(() => _verify(email, code, OtpType.recovery));

  @override
  Future<void> setNewPassword(String newPassword) => guarded(
        () => _updatePassword(UserAttributes(password: newPassword)),
      );

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) =>
      guarded(() async {
        await _checkPassword(currentPassword);
        await _updatePassword(
          UserAttributes(
            password: newPassword,
            currentPassword: currentPassword,
          ),
        );
      });

  @override
  Future<void> requestEmailChange({
    required String currentPassword,
    required String newEmail,
  }) =>
      guarded(() async {
        await _checkPassword(currentPassword);
        await _client.auth.updateUser(UserAttributes(email: newEmail.trim()));
      });

  @override
  Future<void> confirmEmailChange({
    required String email,
    required String code,
  }) =>
      guarded(() => _verify(email, code, OtpType.emailChange));

  Future<void> _verify(String email, String code, OtpType type) =>
      _client.auth.verifyOTP(
        email: email.trim(),
        token: code.trim(),
        type: type,
      );

  /// Someone holding an unlocked phone must not be able to take the account over.
  Future<void> _checkPassword(String password) =>
      _client.auth.signInWithPassword(email: currentEmail, password: password);

  Future<void> _updatePassword(UserAttributes attributes) async {
    await _client.auth.updateUser(attributes);
    await _client.auth.signOut(scope: SignOutScope.others);
  }
}
