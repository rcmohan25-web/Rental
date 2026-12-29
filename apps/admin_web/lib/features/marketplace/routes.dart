import 'package:go_router/go_router.dart';

import 'presentation/marketplace_screen.dart';

/// Routes of the marketplace feature. Aggregated by the app router.
final List<RouteBase> marketplaceRoutes = [
  GoRoute(
    path: '/marketplace',
    builder: (context, state) => const MarketplaceScreen(),
  ),
];
