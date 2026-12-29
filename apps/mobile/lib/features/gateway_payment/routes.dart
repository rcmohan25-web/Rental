import 'package:go_router/go_router.dart';

import 'presentation/esewa_checkout_screen.dart';

/// Routes of the gateway_payment feature.
/// Aggregated by the app router, do not add paths anywhere else.
final List<RouteBase> gatewayPaymentRoutes = [
  GoRoute(
    path: '/pay/esewa/:id',
    builder: (context, state) =>
        EsewaCheckoutScreen(bookingId: state.pathParameters['id']!),
  ),
];
