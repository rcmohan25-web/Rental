import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';

/// The first app version that shows Peer-to-Peer. Raise it if a release without those screens is
/// published first (docs/operations/release-runbook.md, section 4).
const String firstPeerToPeerVersion = '1.1.0';

/// The mode, its history and whether this admin may switch. Invalidate to reload.
final marketplaceAdminProvider =
    FutureProvider.autoDispose<MarketplaceAdminConfig>(
  (ref) => ref.watch(adminMarketplaceRepositoryProvider).adminConfig(),
);

/// Whether everybody is asked to have an app that shows Peer-to-Peer. A failure counts as no: the page
/// then shows its warning and still works.
final appsShowPeerToPeerProvider =
    FutureProvider.autoDispose<bool>((ref) async {
  try {
    final status = await ref.watch(adminAppStatusRepositoryProvider).status();
    final minimum = status.minAppVersion;
    return minimum != null &&
        compareAppVersions(minimum, firstPeerToPeerVersion) >= 0;
  } on Object {
    return false;
  }
});

/// What a mode means, in the words of docs/business-rules.md section 13.
String modeMeaning(MarketplaceMode mode) => switch (mode) {
      MarketplaceMode.managedRental =>
        'Renters send a rental request. Sapati checks the payment, holds the '
            'deposit, and settles the rental after the return. Commission, '
            'handover codes and disputes belong to this mode.',
      MarketplaceMode.peerToPeer =>
        'Renters write to the Owner, and the two arrange everything '
            'themselves. No payment, deposit, commission or handover code. '
            'Reports and blocking protect both people.',
    };

/// What a switch to [mode] changes for people.
String switchEffect(MarketplaceMode mode) => switch (mode) {
      MarketplaceMode.managedRental =>
        'New rental requests can be sent again. Open conversations continue, '
            'and nobody can start a new one.',
      MarketplaceMode.peerToPeer =>
        'Nobody can send a new rental request. Renters write to Owners '
            'instead.',
    };
