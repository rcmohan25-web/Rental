@Timeout(Duration(minutes: 1))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:rental_core/rental_core.dart' show SettingKeys;
import 'package:rental_data/rental_data.dart';
import 'package:rental_data/repositories/supabase/supabase_repositories.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/local_stack.dart';
import 'support/totp.dart';

/// Two-step sign-in of an admin against the real Auth server and the real
/// database rules. See docs/development/testing.md.
void main() {
  const password = 'admin-password';

  Future<String> newAdmin() async {
    final client = LocalStack.appClient();
    final auth = SupabaseAuthRepository(client);
    final email = LocalStack.newEmail('admin');
    await auth.signUp(
      email: email,
      password: password,
      fullName: 'Asha Admin',
      phone: LocalStack.newPhone(),
    );
    await auth.confirmSignUp(
      email: email,
      code: await LocalStack.codeFor(email, subject: 'Your Rental code'),
    );
    await LocalStack.makeAdmin(auth.currentUserId!);
    return email;
  }

  Future<SupabaseClient> signIn(String email) async {
    final client = LocalStack.appClient();
    await SupabaseAuthRepository(client)
        .signIn(email: email, password: password);
    return client;
  }

  test('the password alone stops working once the app is set up', () async {
    final email = await newAdmin();
    final first = await signIn(email);
    final setup = SupabaseTwoStepRepository(first);
    expect(await setup.status(), TwoStepStatus.offered);
    expect(await SupabaseAdminSettingsRepository(first).getAll(), isNotEmpty);

    // A set-up that was abandoned does not get in the way of the next one.
    await setup.startSetup();
    final key = await setup.startSetup();
    expect(key.uri, startsWith('otpauth://totp/'));
    expect(key.uri, contains(key.secret));
    expect(
      await errorCode(() => setup.finishSetup(key, '000000')),
      'INVALID_CODE',
    );
    await setup.finishSetup(key, totpCode(key.secret));
    expect(await setup.status(), TwoStepStatus.done);

    // Someone who only knows the password.
    final second = await signIn(email);
    final thief = SupabaseTwoStepRepository(second);
    expect(await thief.status(), TwoStepStatus.codeNeeded);
    expect(
      await errorCode(
        () => SupabaseAdminOrderRepository(second).listOrders(),
      ),
      'NOT_ADMIN',
    );
    expect(await errorCode(thief.startSetup), 'TWO_STEP_REQUIRED');
    expect(await errorCode(() => thief.enterCode('000000')), 'INVALID_CODE');
    expect(await thief.status(), TwoStepStatus.codeNeeded);

    // The admin, with the phone.
    await thief.enterCode(totpCode(key.secret));
    expect(await thief.status(), TwoStepStatus.done);
    await SupabaseAdminOrderRepository(second).listOrders();
  });

  test('an admin can require it, and the others must then set it up', () async {
    final email = await newAdmin();
    final other = await signIn(await newAdmin());
    final client = await signIn(email);
    final settings = SupabaseAdminSettingsRepository(client);
    Future<void> require(bool on) =>
        settings.update(SettingKeys.adminTwoStepRequired, on);

    expect(await errorCode(() => require(true)), 'TWO_STEP_REQUIRED');
    final twoStep = SupabaseTwoStepRepository(client);
    final key = await twoStep.startSetup();
    await twoStep.finishSetup(key, totpCode(key.secret));
    await require(true);
    addTearDown(() => require(false));

    expect(
      await SupabaseTwoStepRepository(other).status(),
      TwoStepStatus.setupNeeded,
    );
  });
}
