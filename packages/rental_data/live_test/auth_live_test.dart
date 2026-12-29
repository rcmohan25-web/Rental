@Timeout(Duration(minutes: 1))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:rental_data/rental_data.dart';
import 'package:rental_data/repositories/supabase/supabase_repositories.dart';

import 'support/local_stack.dart';

/// Accounts against a real Supabase Auth server, with the e-mails it really
/// sends. Not part of `flutter test`: see docs/development/testing.md.
void main() {
  SupabaseAuthRepository newApp() =>
      SupabaseAuthRepository(LocalStack.appClient());

  Future<String> signUpAndConfirm(
    AuthRepository auth, {
    String password = 'first-password',
  }) async {
    final email = LocalStack.newEmail('user');
    final result = await auth.signUp(
      email: email,
      password: password,
      fullName: 'Mina Tamang',
      phone: LocalStack.newPhone(),
    );
    expect(result.needsEmailConfirmation, isTrue);
    await auth.confirmSignUp(
      email: email,
      code: await LocalStack.codeFor(email, subject: 'Your Rental code'),
    );
    return email;
  }

  test('a new account works only after the code from the e-mail', () async {
    final auth = newApp();
    final email = LocalStack.newEmail('new');
    await auth.signUp(
      email: email,
      password: 'first-password',
      fullName: 'Mina Tamang',
      phone: LocalStack.newPhone(),
    );
    expect(auth.currentUserId, isNull);
    expect(
      await errorCode(
        () => auth.signIn(email: email, password: 'first-password'),
      ),
      'EMAIL_NOT_CONFIRMED',
    );
    expect(
      await errorCode(() => auth.confirmSignUp(email: email, code: '000000')),
      'INVALID_CODE',
    );
    await auth.confirmSignUp(
      email: email,
      code: await LocalStack.codeFor(email, subject: 'Your Rental code'),
    );
    expect(auth.currentUserId, isNotNull);
    expect(auth.currentEmail, email);
  });

  test('the server refuses a password under 8 characters', () async {
    expect(
      await errorCode(
        () => newApp().signUp(
          email: LocalStack.newEmail('weak'),
          password: 'seven77',
          fullName: 'W',
          phone: LocalStack.newPhone(),
        ),
      ),
      'WEAK_PASSWORD',
    );
  });

  test('forgot password: the code opens the account, other phones are out',
      () async {
    final oldPhone = newApp();
    final email = await signUpAndConfirm(oldPhone);

    final newPhone = newApp();
    await newPhone.sendPasswordResetCode(email);
    final code =
        await LocalStack.codeFor(email, subject: 'Reset your Rental password');
    expect(
      await errorCode(
        () => newPhone.confirmPasswordResetCode(email: email, code: '000000'),
      ),
      'INVALID_CODE',
    );
    await newPhone.confirmPasswordResetCode(email: email, code: code);
    await newPhone.setNewPassword('second-password');

    expect(
      await errorCode(
        () => newApp().signIn(email: email, password: 'first-password'),
      ),
      'INVALID_CREDENTIALS',
    );
    await newApp().signIn(email: email, password: 'second-password');
    // The session of the old phone is gone on the server.
    expect(
      await errorCode(() => oldPhone.setNewPassword('thief-password')),
      isNotNull,
    );
    // A code works once.
    expect(
      await errorCode(
        () => newApp().confirmPasswordResetCode(email: email, code: code),
      ),
      'INVALID_CODE',
    );
  });

  test('forgot password does not reveal whether an address has an account',
      () async {
    expect(
      await errorCode(
        () => newApp().sendPasswordResetCode(LocalStack.newEmail('nobody')),
      ),
      isNull,
    );
  });

  test('change password needs the current one', () async {
    final auth = newApp();
    final email = await signUpAndConfirm(auth);
    expect(
      await errorCode(
        () => auth.changePassword(
          currentPassword: 'wrong-password',
          newPassword: 'second-password',
        ),
      ),
      'INVALID_CREDENTIALS',
    );
    expect(
      await errorCode(
        () => auth.changePassword(
          currentPassword: 'first-password',
          newPassword: 'first-password',
        ),
      ),
      'SAME_PASSWORD',
    );
    await auth.changePassword(
      currentPassword: 'first-password',
      newPassword: 'second-password',
    );
    expect(auth.currentUserId, isNotNull);
    await newApp().signIn(email: email, password: 'second-password');
  });

  test('change e-mail needs the password and a code from both addresses',
      () async {
    final auth = newApp();
    final oldEmail = await signUpAndConfirm(auth);
    final userId = auth.currentUserId;
    final newEmail = LocalStack.newEmail('moved');
    expect(
      await errorCode(
        () => auth.requestEmailChange(
          currentPassword: 'wrong-password',
          newEmail: newEmail,
        ),
      ),
      'INVALID_CREDENTIALS',
    );
    await auth.requestEmailChange(
      currentPassword: 'first-password',
      newEmail: newEmail,
    );
    const subject = 'Change your Rental e-mail address';
    final oldCode = await LocalStack.codeFor(oldEmail, subject: subject);
    final newCode = await LocalStack.codeFor(newEmail, subject: subject);

    // One address is not enough.
    await auth.confirmEmailChange(email: oldEmail, code: oldCode);
    expect(auth.currentEmail, oldEmail);
    await auth.confirmEmailChange(email: newEmail, code: newCode);
    expect(auth.currentEmail, newEmail);
    expect(auth.currentUserId, userId);

    await newApp().signIn(email: newEmail, password: 'first-password');
    expect(
      await errorCode(
        () => newApp().signIn(email: oldEmail, password: 'first-password'),
      ),
      'INVALID_CREDENTIALS',
    );
  });

  test('change e-mail refuses an address that has an account', () async {
    final taken = await signUpAndConfirm(newApp());
    final auth = newApp();
    await signUpAndConfirm(auth);
    expect(
      await errorCode(
        () => auth.requestEmailChange(
          currentPassword: 'first-password',
          newEmail: taken,
        ),
      ),
      'EMAIL_TAKEN',
    );
  });
}
