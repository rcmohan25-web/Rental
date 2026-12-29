@Timeout(Duration(minutes: 1))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:rental_core/rental_core.dart' show SettingKeys;
import 'package:rental_data/rental_data.dart';
import 'package:rental_data/repositories/supabase/supabase_repositories.dart';

import 'support/local_stack.dart';
import 'support/people.dart';
import 'support/totp.dart';

/// Two-step sign-in of an admin against the real Auth server and the real
/// database rules. See docs/development/testing.md.
void main() {
  test('the password alone stops working once the app is set up', () async {
    final admin = await Person.newAdmin('Asha Admin');
    final first = admin.client;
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
    final second = (await admin.signInAgain()).client;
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
    final admin = await Person.newAdmin('Asha Admin');
    final other = await Person.newAdmin('Bina Admin');
    final settings = SupabaseAdminSettingsRepository(admin.client);
    Future<void> require(bool on) =>
        settings.update(SettingKeys.adminTwoStepRequired, on);

    expect(await errorCode(() => require(true)), 'TWO_STEP_REQUIRED');
    await admin.setUpTwoStep();
    await require(true);
    addTearDown(() => require(false));

    expect(
      await SupabaseTwoStepRepository(other.client).status(),
      TwoStepStatus.setupNeeded,
    );
  });
}
