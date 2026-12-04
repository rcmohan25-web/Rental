import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental/features/auth/presentation/onboarding_screen.dart';
import 'package:rental/features/auth/presentation/welcome_screen.dart';

/// Build 0.8 branding: the landing design and "How Rental works".
Widget _router(String start) => MaterialApp.router(
      routerConfig: GoRouter(
        initialLocation: start,
        routes: [
          GoRoute(path: '/welcome', builder: (_, __) => const WelcomeScreen()),
          GoRoute(
            path: '/onboarding',
            builder: (_, __) => const OnboardingScreen(),
          ),
          GoRoute(
            path: '/sign-up',
            builder: (_, __) => const Scaffold(body: Text('sign-up page')),
          ),
        ],
      ),
    );

void main() {
  testWidgets('the welcome screen shows the promise and both actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_router('/welcome'));
    await tester.pumpAndSettle();
    expect(find.text('Borrow what you need.'), findsOneWidget);
    expect(find.text('Create account'), findsOneWidget);
    expect(find.text('Log in'), findsOneWidget);

    await tester.tap(find.text('How Rental works'));
    await tester.pumpAndSettle();
    expect(find.text('Find it nearby'), findsOneWidget);
  });

  testWidgets('onboarding pages through to Create account', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_router('/onboarding'));
    await tester.pumpAndSettle();
    expect(find.text('Find it nearby'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Book, then pay Sapati'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Hand over with a code'), findsOneWidget);
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.text('sign-up page'), findsOneWidget);
  });
}
