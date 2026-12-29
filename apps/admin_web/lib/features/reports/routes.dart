import 'package:go_router/go_router.dart';

import 'presentation/reports_screen.dart';

/// Routes of the reports feature.
/// Aggregated by the app router, do not add paths anywhere else.
final List<RouteBase> reportsRoutes = [
  GoRoute(
    path: '/reports',
    builder: (context, state) => const ReportsScreen(),
  ),
];
