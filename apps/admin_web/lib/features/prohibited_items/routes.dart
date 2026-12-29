import 'package:go_router/go_router.dart';

import 'presentation/prohibited_items_screen.dart';

/// Routes of the prohibited items feature. Aggregated by the app router.
final List<RouteBase> prohibitedItemsRoutes = [
  GoRoute(
    path: '/prohibited-items',
    builder: (context, state) => const AdminProhibitedItemsScreen(),
  ),
];
