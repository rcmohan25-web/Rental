import 'package:go_router/go_router.dart';
import 'package:rental_data/rental_data.dart';

import 'presentation/about_screen.dart';
import 'presentation/accepted_terms_detail_screen.dart';
import 'presentation/accepted_terms_screen.dart';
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
  // Build 0.8.
  GoRoute(
    path: '/profile/terms',
    builder: (context, state) => AcceptedTermsScreen(
      bookingId: state.uri.queryParameters['booking'],
    ),
  ),
  GoRoute(
    path: '/profile/terms/view',
    builder: (context, state) => AcceptedTermsDetailScreen(
      accepted:
          state.extra is AcceptedTerms ? state.extra! as AcceptedTerms : null,
    ),
  ),
  GoRoute(
    path: '/profile/about',
    builder: (context, state) => const AboutScreen(),
  ),
];
