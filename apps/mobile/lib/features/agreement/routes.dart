import 'package:go_router/go_router.dart';

import 'presentation/agreement_screen.dart';

/// Routes of the agreement feature. Aggregated by the app router.
final List<RouteBase> agreementRoutes = [
  GoRoute(
    path: '/agreement/:id',
    builder: (context, state) =>
        AgreementScreen(bookingId: state.pathParameters['id']!),
  ),
];
