import 'package:go_router/go_router.dart';

import 'presentation/esewa_payments_screen.dart';
import 'presentation/payments_screen.dart';

/// Routes of the payments feature (owner: Mohan).
/// Aggregated by the app router, do not add paths anywhere else.
final List<RouteBase> paymentsRoutes = [
  GoRoute(
    path: '/payments',
    builder: (context, state) => const PaymentsScreen(),
  ),
  // Build 1.3.
  GoRoute(
    path: '/payments/esewa',
    builder: (context, state) => const EsewaPaymentsScreen(),
  ),
];
