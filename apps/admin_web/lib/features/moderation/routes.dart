import 'package:go_router/go_router.dart';

import 'presentation/moderation_screen.dart';

/// Routes of the moderation feature (Build 1.5, owner: Mohan).
/// Aggregated by the app router, do not add paths anywhere else.
final List<RouteBase> moderationRoutes = [
  GoRoute(
    path: '/moderation',
    builder: (context, state) => const ModerationScreen(),
  ),
];
