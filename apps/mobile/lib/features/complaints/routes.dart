import 'package:go_router/go_router.dart';

import 'presentation/complaint_form_screen.dart';
import 'presentation/complaints_screen.dart';

/// Routes of the complaints feature. Aggregated by the app router. They need a
/// session; the Help screen gives signed-out users the support address.
final List<RouteBase> complaintsRoutes = [
  GoRoute(
    path: '/complaints',
    builder: (context, state) => const ComplaintsScreen(),
  ),
  GoRoute(
    path: '/complaints/new',
    builder: (context, state) => ComplaintFormScreen(
      bookingId: state.uri.queryParameters['booking'],
    ),
  ),
];
