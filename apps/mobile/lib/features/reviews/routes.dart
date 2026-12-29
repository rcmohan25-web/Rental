import 'package:go_router/go_router.dart';

import 'presentation/reviews_screen.dart';

/// Routes of the reviews feature.
/// Aggregated by the app router, do not add paths anywhere else.
final List<RouteBase> reviewsRoutes = [
  GoRoute(
    path: '/reviews/:bookingId',
    builder: (context, state) =>
        ReviewsScreen(bookingId: state.pathParameters['bookingId']!),
  ),
];
