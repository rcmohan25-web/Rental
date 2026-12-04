import 'package:go_router/go_router.dart';

import 'presentation/release_screen.dart';

/// Routes of the release feature (owner: Mohan, Build 0.8).
/// Aggregated by the app router, do not add paths anywhere else.
final List<RouteBase> releaseRoutes = [
  GoRoute(
    path: '/release',
    builder: (context, state) => const ReleaseScreen(),
  ),
];
