import 'package:go_router/go_router.dart';

import 'presentation/overview_screen.dart';

/// Routes of the overview feature (owner: Mohan). The panel's home page.
/// Aggregated by the app router, do not add paths anywhere else.
final List<RouteBase> overviewRoutes = [
  GoRoute(
    path: '/',
    builder: (context, state) => const OverviewScreen(),
  ),
];
