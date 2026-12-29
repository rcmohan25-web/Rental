import 'package:go_router/go_router.dart';

import 'presentation/confirm_email_screen.dart';
import 'presentation/forgot_password_screen.dart';
import 'presentation/login_screen.dart';
import 'presentation/onboarding_screen.dart';
import 'presentation/sign_up_id_screen.dart';
import 'presentation/sign_up_screen.dart';
import 'presentation/splash_screen.dart';
import 'presentation/welcome_screen.dart';

/// Routes of the auth feature.
/// Aggregated by the app router, do not add paths anywhere else.
final List<RouteBase> authRoutes = [
  GoRoute(path: '/splash', builder: (_, __) => const SplashScreen()),
  GoRoute(path: '/welcome', builder: (_, __) => const WelcomeScreen()),
  GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
  GoRoute(
    path: '/forgot-password',
    builder: (_, __) => const ForgotPasswordScreen(),
  ),
  GoRoute(
    path: '/confirm-email',
    builder: (_, state) => ConfirmEmailScreen(
      email: state.uri.queryParameters['email'] ?? '',
    ),
  ),
  // "How Rental works", from the welcome screen.
  GoRoute(path: '/onboarding', builder: (_, __) => const OnboardingScreen()),
  GoRoute(path: '/sign-up', builder: (_, __) => const SignUpScreen()),
  GoRoute(path: '/sign-up/id', builder: (_, __) => const SignUpIdScreen()),
];
