import 'package:go_router/go_router.dart';

import 'presentation/help_screen.dart';
import 'presentation/privacy_screen.dart';

/// Routes of the legal feature. Aggregated by the app router. Both screens are
/// open to signed-out users (see `_signedOutPaths` in the auth feature).
final List<RouteBase> legalRoutes = [
  GoRoute(
    path: '/privacy',
    builder: (context, state) => const PrivacyScreen(),
  ),
  GoRoute(
    path: '/help',
    builder: (context, state) => const HelpScreen(),
  ),
];
