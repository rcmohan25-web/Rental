import 'package:go_router/go_router.dart';

import 'presentation/agreement_screen.dart';

/// Routes of the agreement feature (Build 1.7; owner: Mohan). Aggregated by the app router.
final List<RouteBase> agreementRoutes = [
  GoRoute(
    path: '/agreement/:id',
    builder: (context, state) =>
        AgreementScreen(bookingId: state.pathParameters['id']!),
  ),
];
