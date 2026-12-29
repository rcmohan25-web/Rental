import 'package:go_router/go_router.dart';

import 'presentation/complaints_screen.dart';

/// Routes of the complaints feature. Aggregated by the app router.
final List<RouteBase> complaintsRoutes = [
  GoRoute(
    path: '/complaints',
    builder: (context, state) => const AdminComplaintsScreen(),
  ),
];
