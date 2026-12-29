@Timeout(Duration(minutes: 1))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:rental_data/rental_data.dart';
import 'package:rental_data/repositories/supabase/supabase_repositories.dart';

import 'support/local_stack.dart';
import 'support/people.dart';

/// Switching the marketplace mode against the real API. Leaves Managed Rental active, because the
/// other tests make bookings.
void main() {
  test('only an admin with the permission switches, and requests follow',
      () async {
    final admin = await Person.newAdmin('Mode Admin');
    final user = await Person.signUp('Ram');
    final desk = SupabaseMarketplaceRepository(admin.client);
    final app = SupabaseMarketplaceRepository(user.client);

    final before = await app.config();
    expect(before.mode, MarketplaceMode.managedRental);
    expect(await errorCode(app.adminConfig), 'NOT_ADMIN');

    Future<MarketplaceConfig> to(MarketplaceMode mode, int version) =>
        desk.setMode(mode: mode, expectedVersion: version, reason: 'Live test');
    Future<String?> refusal(MarketplaceMode mode, int version) =>
        errorCode(() => to(mode, version));

    expect((await desk.adminConfig()).canChange, isFalse);
    expect(
      await refusal(MarketplaceMode.peerToPeer, before.version),
      'PERMISSION_REQUIRED',
    );
    await LocalStack.allowModeSwitch(admin.id);
    expect((await desk.adminConfig()).canChange, isTrue);
    await SupabaseAdminTermsRepository(admin.client).publish(
      audience: TermsAudience.peerToPeer,
      body: 'Peer-to-Peer terms for the live test.',
    );

    final peer = await to(MarketplaceMode.peerToPeer, before.version);
    addTearDown(() async {
      final now = await desk.config();
      if (now.mode != MarketplaceMode.managedRental) {
        await to(MarketplaceMode.managedRental, now.version);
      }
    });
    expect(await app.config(), peer);
    expect(
      await refusal(MarketplaceMode.managedRental, before.version),
      'STALE_VERSION',
    );
    // The mode is checked before the listing and the person.
    expect(
      await errorCode(
        () => SupabaseBookingRepository(user.client).createBookingRequest(
          itemId: LocalStack.newUuid(),
          startDate: DateTime.now().add(const Duration(days: 2)),
          endDate: DateTime.now().add(const Duration(days: 3)),
          idempotencyKey: LocalStack.newUuid(),
        ),
      ),
      'MODE_NOT_ACTIVE',
    );

    await to(MarketplaceMode.managedRental, peer.version);
    final page = await desk.adminConfig();
    expect(page.config.version, before.version + 2);
    expect(page.updatedByName, isNotEmpty);
    expect(page.history.first.reason, 'Live test');
    expect(page.history.first.to, MarketplaceMode.managedRental);
  });
}
