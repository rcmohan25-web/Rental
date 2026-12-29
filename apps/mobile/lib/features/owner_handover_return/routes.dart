import 'package:go_router/go_router.dart';

import 'presentation/damage_screen.dart';
import 'presentation/handover_screen.dart';
import 'presentation/owner_handover_return_screen.dart';
import 'presentation/return_screen.dart';

/// Routes of the owner_handover_return feature.
/// Aggregated by the app router, do not add paths anywhere else.
final List<RouteBase> ownerHandoverReturnRoutes = [
  GoRoute(
    path: '/handover',
    builder: (context, state) => const OwnerHandoverReturnScreen(),
  ),
  GoRoute(
    path: '/handover/:id',
    builder: (context, state) =>
        HandoverScreen(bookingId: state.pathParameters['id']!),
  ),
  GoRoute(
    path: '/handover/:id/return',
    builder: (context, state) =>
        ReturnScreen(bookingId: state.pathParameters['id']!),
  ),
  GoRoute(
    path: '/handover/:id/damage',
    builder: (context, state) =>
        DamageScreen(bookingId: state.pathParameters['id']!),
  ),
];
