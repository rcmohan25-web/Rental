import 'package:go_router/go_router.dart';

import 'presentation/address_picker_screen.dart';

/// Routes of the delivery feature (Build 1.4; owner: Smaran, built by Mohan).
/// `/delivery/address?booking=<id>` sets one booking's address; without `booking` it edits the saved one.
final List<RouteBase> deliveryRoutes = [
  GoRoute(
    path: '/delivery/address',
    builder: (context, state) => AddressPickerScreen(
      bookingId: state.uri.queryParameters['booking'],
    ),
  ),
];
