import 'package:go_router/go_router.dart';

import 'presentation/owner_earnings_screen.dart';

/// Routes of the owner_earnings feature.
/// Aggregated by the app router, do not add paths anywhere else.
final List<RouteBase> ownerEarningsRoutes = [
  GoRoute(
    path: '/earnings',
    builder: (context, state) => const OwnerEarningsScreen(),
  ),
];
