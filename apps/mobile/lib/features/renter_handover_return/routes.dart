import 'package:go_router/go_router.dart';

import 'presentation/damage_screen.dart';
import 'presentation/handover_screen.dart';
import 'presentation/renter_handover_return_screen.dart';
import 'presentation/return_screen.dart';

/// Routes of the renter_handover_return feature (owner: Srijan).
/// Aggregated by the app router, do not add paths anywhere else.
final List<RouteBase> renterHandoverReturnRoutes = [
  GoRoute(
    path: '/handover',
    builder: (context, state) => const RenterHandoverReturnScreen(),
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
