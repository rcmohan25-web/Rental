import 'package:go_router/go_router.dart';

import 'presentation/auto_accept_screen.dart';
import 'presentation/listing_form_screen.dart';
import 'presentation/prohibited_items_screen.dart';
import 'presentation/renter_listings_screen.dart';

/// Routes of the renter_listings feature.
/// Aggregated by the app router, do not add paths anywhere else.
final List<RouteBase> renterListingsRoutes = [
  GoRoute(
    path: '/listings',
    builder: (context, state) => const RenterListingsScreen(),
  ),
  GoRoute(
    path: '/listings/auto-accept',
    builder: (context, state) => const AutoAcceptScreen(),
  ),
  GoRoute(
    path: '/listings/prohibited',
    builder: (context, state) => const ProhibitedItemsScreen(),
  ),
  GoRoute(
    path: '/listings/new',
    builder: (context, state) => const ListingFormScreen(),
  ),
  GoRoute(
    path: '/listings/:id/edit',
    builder: (context, state) =>
        ListingFormScreen(itemId: state.pathParameters['id']),
  ),
];
