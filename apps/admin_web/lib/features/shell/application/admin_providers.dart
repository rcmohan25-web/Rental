import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

/// The one place the admin panel picks its repositories.
final adminAuthRepositoryProvider = Provider<AuthRepository>(
  (ref) => RentalBackend.auth(),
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

// Phase 3 (Build 0.6).
final adminCaseRepositoryProvider = Provider<AdminCaseRepository>(
  (ref) => RentalBackend.adminCases(),
);

final adminLedgerRepositoryProvider = Provider<AdminLedgerRepository>(
  (ref) => RentalBackend.adminLedger(),
);

final adminUserRepositoryProvider = Provider<AdminUserRepository>(
  (ref) => RentalBackend.adminUsers(),
);

// Phase 4 (Build 0.7).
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

/// Go-live checks, legal review of terms and the two release settings (Build 0.8).
final adminReleaseRepositoryProvider = Provider<AdminReleaseRepository>(
  (ref) => RentalBackend.adminRelease(),
);

/// Build 1.3: eSewa attempts (read-only list).
final adminGatewayRepositoryProvider = Provider<GatewayPaymentRepository>(
  (ref) => RentalBackend.gatewayPayments(),
);

/// Build 1.5: reviews, chat reports and the verified legal name.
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

/// Build 1.7: rental agreements (print and fingerprint check).
final adminAgreementRepositoryProvider = Provider<AgreementRepository>(
  (ref) => RentalBackend.agreement(),
);
