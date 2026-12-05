import 'package:go_router/go_router.dart';

import 'presentation/agreements_screen.dart';

/// Routes of the rental agreements page (Build 1.7, owner: Mohan).
/// Aggregated by the app router, do not add paths anywhere else. `?booking=<id>` opens one directly.
final List<RouteBase> agreementsRoutes = [
  GoRoute(
    path: '/agreements',
    builder: (context, state) => AgreementsScreen(
      initialBookingId: state.uri.queryParameters['booking'],
    ),
  ),
];
