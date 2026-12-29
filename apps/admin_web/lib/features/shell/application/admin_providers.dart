import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

import 'admin_guard.dart';

/// The one place the admin panel picks its repositories.
final adminAuthRepositoryProvider = Provider<AuthRepository>(
  (ref) => RentalBackend.auth(),
);

final adminTwoStepRepositoryProvider = Provider<TwoStepRepository>(
  (ref) => RentalBackend.twoStep(),
);

/// Decides which page a visitor may see (login, second step or the panel).
final adminGateProvider = Provider<AdminGate>(
  (ref) => AdminGate(
    ref.watch(adminAuthRepositoryProvider),
    ref.watch(adminProfileRepositoryProvider),
    ref.watch(adminTwoStepRepositoryProvider),
  ),
);

final adminProfileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => RentalBackend.profiles(),
);

final adminKycRepositoryProvider = Provider<AdminKycRepository>(
  (ref) => RentalBackend.adminKyc(),
);

final adminOrderRepositoryProvider = Provider<AdminOrderRepository>(
  (ref) => RentalBackend.adminOrders(),
);

final adminPaymentRepositoryProvider = Provider<AdminPaymentRepository>(
  (ref) => RentalBackend.adminPayments(),
);

final adminSettingsRepositoryProvider = Provider<AdminSettingsRepository>(
  (ref) => RentalBackend.adminSettings(),
);

final adminTermsRepositoryProvider = Provider<AdminTermsRepository>(
  (ref) => RentalBackend.adminTerms(),
);

// Handover, return and settlement.
final adminCaseRepositoryProvider = Provider<AdminCaseRepository>(
  (ref) => RentalBackend.adminCases(),
);

final adminLedgerRepositoryProvider = Provider<AdminLedgerRepository>(
  (ref) => RentalBackend.adminLedger(),
);

final adminUserRepositoryProvider = Provider<AdminUserRepository>(
  (ref) => RentalBackend.adminUsers(),
);

// Engagement and insight.
final adminOverviewRepositoryProvider = Provider<AdminOverviewRepository>(
  (ref) => RentalBackend.adminOverview(),
);

final adminAnalyticsRepositoryProvider = Provider<AdminAnalyticsRepository>(
  (ref) => RentalBackend.adminAnalytics(),
);

final adminAuditRepositoryProvider = Provider<AdminAuditRepository>(
  (ref) => RentalBackend.adminAudit(),
);

final adminReportRepositoryProvider = Provider<AdminReportRepository>(
  (ref) => RentalBackend.adminReports(),
);

final adminComplaintRepositoryProvider = Provider<AdminComplaintRepository>(
  (ref) => RentalBackend.adminComplaints(),
);

final adminProhibitedItemsRepositoryProvider =
    Provider<ProhibitedItemsRepository>(
  (ref) => RentalBackend.prohibitedItems(),
);

/// The marketplace mode: Managed Rental or Peer-to-Peer.
final adminMarketplaceRepositoryProvider = Provider<MarketplaceRepository>(
  (ref) => RentalBackend.marketplace(),
);

/// What apps read at their start: the minimum version and the notice.
final adminAppStatusRepositoryProvider = Provider<AppStatusRepository>(
  (ref) => RentalBackend.appStatus(),
);

/// Go-live checks, legal review of terms and the two release settings.
final adminReleaseRepositoryProvider = Provider<AdminReleaseRepository>(
  (ref) => RentalBackend.adminRelease(),
);

/// eSewa attempts (read-only list).
final adminGatewayRepositoryProvider = Provider<GatewayPaymentRepository>(
  (ref) => RentalBackend.gatewayPayments(),
);

/// Reviews, chat reports and the verified legal name.
final adminModerationRepositoryProvider = Provider<AdminModerationRepository>(
  (ref) => RentalBackend.adminModeration(),
);

/// Runs the router redirect again when the admin signs in or out.
class AdminAuthRefresh extends ChangeNotifier {
  AdminAuthRefresh(Stream<String?> userIds) {
    _subscription = userIds.listen((_) => notifyListeners());
  }

  late final StreamSubscription<String?> _subscription;

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }
}

final adminAuthRefreshProvider = Provider<AdminAuthRefresh>((ref) {
  final refresh = AdminAuthRefresh(
    ref.watch(adminAuthRepositoryProvider).watchUserId(),
  );
  ref.onDispose(refresh.dispose);
  return refresh;
});

/// Rental agreements (print and fingerprint check).
final adminAgreementRepositoryProvider = Provider<AgreementRepository>(
  (ref) => RentalBackend.agreement(),
);
