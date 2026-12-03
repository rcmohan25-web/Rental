import 'package:go_router/go_router.dart';

import 'presentation/delete_account_screen.dart';
import 'presentation/profile_kyc_screen.dart';
import 'presentation/saved_items_screen.dart';
import 'presentation/verify_id_screen.dart';

/// Routes of the profile_kyc feature (owner: Mohan).
/// Aggregated by the app router, do not add paths anywhere else.
final List<RouteBase> profileKycRoutes = [
  GoRoute(
    path: '/profile',
    builder: (context, state) => const ProfileKycScreen(),
  ),
  GoRoute(
    path: '/profile/verify-id',
    builder: (context, state) => const VerifyIdScreen(),
  ),
  // Build 0.7.
  GoRoute(
    path: '/profile/saved',
    builder: (context, state) => const SavedItemsScreen(),
  ),
  GoRoute(
    path: '/profile/delete-account',
    builder: (context, state) => const DeleteAccountScreen(),
  ),
];
