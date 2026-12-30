import 'package:rental_core/rental_core.dart' show AppException, NepaliPhone;

import '../auth_repository.dart';
import 'fake_identity_store.dart';

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({FakeIdentityStore? store, this.latency = Duration.zero})
      : store = store ?? FakeIdentityStore();

  final FakeIdentityStore store;
  final Duration latency;

  @override
  String? get currentUserId => store.currentUserId;

  @override
  String? get currentEmail =>
      store.currentUserId == null ? null : store.me.email;

  @override
  Stream<String?> watchUserId() async* {
    yield store.currentUserId;
    yield* store.changes;
  }

  @override
  Future<SignUpResult> signUp({
    required String email,
    required String password,
    required String fullName,
    String? phone,
  }) async {
    await Future<void>.delayed(latency);
    final cleanPhone = phone == null ? null : NepaliPhone.normalize(phone);
    if (phone != null && cleanPhone == null) {
      throw const AppException(
        'Enter a Nepali mobile number, for example 98XXXXXXXX.',
        code: 'INVALID_PHONE',
      );
    }
    final clean = email.trim().toLowerCase();
    if (store.byEmail(clean) != null) {
      throw const AppException(
        'This e-mail already has an account.',
        code: 'EMAIL_TAKEN',
      );
    }
    _checkStrength(password);
    final account = FakeAccount(
      id: store.nextId(),
      email: clean,
      password: password,
      fullName: fullName.trim(),
      // Like the database trigger: a taken number is not stored.
      phone:
          store.accounts.any((a) => a.phone == cleanPhone) ? null : cleanPhone,
      emailConfirmed: !store.requireEmailConfirmation,
    );
    store.accounts.add(account);
    if (!account.emailConfirmed) {
      return const SignUpResult(needsEmailConfirmation: true);
    }
    store.setCurrent(account.id);
    return const SignUpResult(needsEmailConfirmation: false);
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    await Future<void>.delayed(latency);
    final account = store.byEmail(email);
    if (account == null || account.password != password) {
      throw const AppException(
        'Wrong e-mail or password.',
        code: 'INVALID_CREDENTIALS',
      );
    }
    if (!account.emailConfirmed) {
      throw const AppException(
        'Confirm your e-mail first.',
        code: 'EMAIL_NOT_CONFIRMED',
      );
    }
    store.setCurrent(account.id);
  }

  @override
  Future<void> signOut() async {
    await Future<void>.delayed(latency);
    store.setCurrent(null);
  }

  @override
  Future<void> confirmSignUp({
    required String email,
    required String code,
  }) async {
    await Future<void>.delayed(latency);
    final account = store.byEmail(email);
    _checkCode(code, asked: account != null && !account.emailConfirmed);
    account!.emailConfirmed = true;
    store.setCurrent(account.id);
  }

  @override
  Future<void> resendSignUpCode(String email) => Future<void>.delayed(latency);

  @override
  Future<void> sendPasswordResetCode(String email) async {
    await Future<void>.delayed(latency);
    final account = store.byEmail(email);
    if (account != null) store.resetCodes.add(account.email);
  }

  @override
  Future<void> confirmPasswordResetCode({
    required String email,
    required String code,
  }) async {
    await Future<void>.delayed(latency);
    final account = store.byEmail(email);
    _checkCode(code, asked: store.resetCodes.contains(account?.email));
    store.resetCodes.remove(account!.email);
    store.setCurrent(account.id);
  }

  @override
  Future<void> setNewPassword(String newPassword) async {
    await Future<void>.delayed(latency);
    _replacePassword(newPassword);
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await Future<void>.delayed(latency);
    _checkPassword(currentPassword);
    _replacePassword(newPassword);
  }

  @override
  Future<void> requestEmailChange({
    required String currentPassword,
    required String newEmail,
  }) async {
    await Future<void>.delayed(latency);
    _checkPassword(currentPassword);
    if (store.byEmail(newEmail) != null) {
      throw const AppException(
        'This e-mail already has an account.',
        code: 'EMAIL_TAKEN',
      );
    }
    store.newEmail = newEmail.trim().toLowerCase();
    store.emailChangeCodes
      ..clear()
      ..addAll([store.me.email, store.newEmail!]);
  }

  @override
  Future<void> confirmEmailChange({
    required String email,
    required String code,
  }) async {
    await Future<void>.delayed(latency);
    final clean = email.trim().toLowerCase();
    _checkCode(code, asked: store.emailChangeCodes.contains(clean));
    store.emailChangeCodes.remove(clean);
    if (store.emailChangeCodes.isEmpty) {
      store.me.email = store.newEmail!;
      store.newEmail = null;
    }
  }

  void _checkCode(String code, {required bool asked}) {
    if (asked && code.trim() == FakeIdentityStore.code) return;
    throw const AppException('Wrong or expired code.', code: 'INVALID_CODE');
  }

  void _checkPassword(String password) {
    if (store.me.password == password) return;
    throw const AppException(
      'Wrong e-mail or password.',
      code: 'INVALID_CREDENTIALS',
    );
  }

  void _checkStrength(String password) {
    if (password.length >= 8) return;
    throw const AppException(
      'Password must be at least 8 characters.',
      code: 'WEAK_PASSWORD',
    );
  }

  void _replacePassword(String newPassword) {
    _checkStrength(newPassword);
    if (store.me.password == newPassword) {
      throw const AppException('Same password.', code: 'SAME_PASSWORD');
    }
    store.me.password = newPassword;
  }
}
