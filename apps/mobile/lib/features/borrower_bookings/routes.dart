import 'package:go_router/go_router.dart';

import 'presentation/booking_detail_screen.dart';
import 'presentation/borrower_bookings_screen.dart';
import 'presentation/payment_screen.dart';

/// Routes of the borrower_bookings feature (owner: Smaran).
/// Aggregated by the app router, do not add paths anywhere else.
final List<RouteBase> borrowerBookingsRoutes = [
  GoRoute(
    path: '/bookings',
    builder: (context, state) => const BorrowerBookingsScreen(),
  ),
  GoRoute(
    path: '/bookings/:id',
    builder: (context, state) =>
        BookingDetailScreen(bookingId: state.pathParameters['id']!),
  ),
  GoRoute(
    path: '/bookings/:id/pay',
    builder: (context, state) =>
        PaymentScreen(bookingId: state.pathParameters['id']!),
  ),
];
