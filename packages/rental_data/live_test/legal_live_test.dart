@Timeout(Duration(minutes: 1))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:rental_core/rental_core.dart' show SettingKeys;
import 'package:rental_data/rental_data.dart';
import 'package:rental_data/repositories/supabase/supabase_repositories.dart';

import 'support/local_stack.dart';
import 'support/people.dart';

/// Company details and privacy policy against the real API: an admin writes
/// them, someone without an account reads them.
void main() {
  test('what an admin publishes is readable without an account', () async {
    final admin = await Person.newAdmin('Asha Admin');
    final settings = SupabaseAdminSettingsRepository(admin.client);
    final terms = SupabaseAdminTermsRepository(admin.client);
    final visitor = SupabaseLegalInfoRepository(LocalStack.appClient());

    final name = 'Example ${DateTime.now().microsecondsSinceEpoch}';
    await settings.update(SettingKeys.companyName, name);
    await terms.publish(audience: TermsAudience.privacy, body: 'Policy: $name');

    final info = await visitor.info();
    expect(info.company.name, name);
    expect(info.privacy!.body, 'Policy: $name');
    expect(info.privacy!.reviewed, isFalse);

    // The admin panel lists the policy next to the terms.
    final all = await terms.listAll();
    expect(all.first.audience, TermsAudience.privacy);

    await settings.update(SettingKeys.companyName, '');
    expect((await visitor.info()).company.name, isNull);

    expect(
      await errorCode(
        () => SupabaseAdminSettingsRepository(LocalStack.appClient())
            .update(SettingKeys.companyName, 'Fake'),
      ),
      isNotNull,
    );
  });
}
