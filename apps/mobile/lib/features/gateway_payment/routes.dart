import 'package:go_router/go_router.dart';

import 'presentation/esewa_checkout_screen.dart';

/// Routes of the gateway_payment feature (Build 1.3; owner: Smaran, built by Mohan).
/// Aggregated by the app router, do not add paths anywhere else.
final List<RouteBase> gatewayPaymentRoutes = [
  GoRoute(
    path: '/pay/esewa/:id',
    builder: (context, state) =>
        EsewaCheckoutScreen(bookingId: state.pathParameters['id']!),
  ),
];
