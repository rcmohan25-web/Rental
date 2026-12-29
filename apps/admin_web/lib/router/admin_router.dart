import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/agreements/routes.dart';
import '../features/analytics/routes.dart';
import '../features/audit_log/routes.dart';
import '../features/complaints/routes.dart';
import '../features/disputes/routes.dart';
import '../features/kyc_queue/routes.dart';
import '../features/marketplace/routes.dart';
import '../features/moderation/routes.dart';
import '../features/orders/routes.dart';
import '../features/overview/routes.dart';
import '../features/payments/routes.dart';
import '../features/prohibited_items/routes.dart';
import '../features/release/routes.dart';
import '../features/reports/routes.dart';
import '../features/settings/routes.dart';
import '../features/settlement/routes.dart';
import '../features/shell/application/admin_providers.dart';
import '../features/shell/presentation/admin_login_screen.dart';
import '../features/shell/presentation/admin_shell.dart';
import '../features/shell/presentation/two_step_screen.dart';
import '../features/terms_manager/routes.dart';
import '../features/users/routes.dart';

/// Every admin screen lives inside the shell (side navigation), except
/// login and the second step. Keep this file thin: add paths in the feature's own routes.dart.
final adminRouterProvider = Provider<GoRouter>((ref) {
  final gate = ref.watch(adminGateProvider);
  return GoRouter(
    initialLocation: '/',
    refreshListenable: ref.watch(adminAuthRefreshProvider),
    redirect: (context, state) => gate.redirect(state.uri.toString()),
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => AdminLoginScreen(
          denied: state.uri.queryParameters['denied'] == '1',
        ),
      ),
      GoRoute(
        path: '/two-step',
        builder: (context, state) => const TwoStepScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) =>
            AdminShell(location: state.uri.path, child: child),
        routes: [
          ...overviewRoutes,
          ...usersRoutes,
          ...kycQueueRoutes,
          ...ordersRoutes,
          ...paymentsRoutes,
          ...settlementRoutes,
          ...disputesRoutes,
          ...complaintsRoutes,
          ...reportsRoutes,
          ...moderationRoutes,
          ...agreementsRoutes,
          ...prohibitedItemsRoutes,
          ...termsManagerRoutes,
          ...marketplaceRoutes,
          ...settingsRoutes,
          ...analyticsRoutes,
          ...auditLogRoutes,
          ...releaseRoutes,
        ],
      ),
    ],
  );
});
