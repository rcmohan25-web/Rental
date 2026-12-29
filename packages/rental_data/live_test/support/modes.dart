import 'package:flutter_test/flutter_test.dart';
import 'package:rental_data/rental_data.dart';
import 'package:rental_data/repositories/supabase/supabase_repositories.dart';

import 'local_stack.dart';
import 'people.dart';

/// Switches to Peer-to-Peer as an admin who may do so, with published terms. The test ends in Managed
/// Rental again, because the other tests make bookings.
Future<MarketplaceRepository> switchToPeerToPeer(Person admin) async {
  final desk = SupabaseMarketplaceRepository(admin.client);
  await LocalStack.allowModeSwitch(admin.id);
  await SupabaseAdminTermsRepository(admin.client).publish(
    audience: TermsAudience.peerToPeer,
    body: 'Peer-to-Peer terms for the live test.',
  );
  addTearDown(() => switchMode(desk, MarketplaceMode.managedRental));
  await switchMode(desk, MarketplaceMode.peerToPeer);
  return desk;
}

/// Does nothing when [mode] is active already.
Future<void> switchMode(
  MarketplaceRepository desk,
  MarketplaceMode mode,
) async {
  final now = await desk.config();
  if (now.mode == mode) return;
  await desk.setMode(
    mode: mode,
    expectedVersion: now.version,
    reason: 'Live test',
  );
}
