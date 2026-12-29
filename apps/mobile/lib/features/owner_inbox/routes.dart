import 'package:go_router/go_router.dart';

import 'presentation/owner_inbox_screen.dart';

/// Routes of the owner_inbox feature.
/// Aggregated by the app router, do not add paths anywhere else.
final List<RouteBase> ownerInboxRoutes = [
  GoRoute(
    path: '/inbox',
    builder: (context, state) => const OwnerInboxScreen(),
  ),
];
