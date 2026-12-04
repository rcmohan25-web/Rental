import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental/app.dart';
import 'package:rental_core/rental_core.dart';

/// Build 0.8 (Phase 5): smoke test of the real app on a phone or emulator, in fake mode (no
/// --dart-define keys, so nothing touches Supabase). Run from apps/mobile:
///
///   flutter test integration_test/app_smoke_test.dart -d &lt;device &gt;
///
/// It signs in with the seeded fake account, opens Explore and an item, walks the four tabs and opens
/// About and "Terms you accepted". The full lifecycle on live data is the manual script in
/// docs/release/demo-script.md; the lifecycle on fakes is packages/rental_data/test/release_lifecycle_test.dart.
Future<void> _settle(WidgetTester tester) async {
  // Fake repositories answer after about 300 ms of real time.
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('fake mode: log in, browse, open an item, visit every tab', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: RentalApp()));
    await tester.pump(const Duration(seconds: 2)); // splash
    await _settle(tester);

    expect(find.text('Create account'), findsOneWidget);
    await tester.tap(find.widgetWithText(SecondaryButton, 'Log in'));
    await _settle(tester);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'E-mail'),
      'admin@sapati.test',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'admin12345',
    );
    await tester.tap(find.widgetWithText(PrimaryButton, 'Log in'));
    await _settle(tester);

    // Explore with the demo listings.
    expect(find.text('Explore'), findsWidgets);
    expect(find.text('Sony Alpha A7 III Camera'), findsWidgets);
    await tester.tap(find.text('Sony Alpha A7 III Camera').first);
    await _settle(tester);
    expect(find.textContaining('Sony Alpha A7 III Camera'), findsWidgets);
    expect(find.textContaining('NPR'), findsWidgets);
    await tester.pageBack();
    await _settle(tester);

    for (final tab in ['Bookings', 'Listings', 'Profile']) {
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(tab),
        ),
      );
      await _settle(tester);
      expect(find.byType(NavigationBar), findsOneWidget);
    }

    // Profile > About.
    await tester.scrollUntilVisible(
      find.text('About ${AppConstants.appName}'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('About ${AppConstants.appName}'));
    await _settle(tester);
    expect(find.byKey(const Key('about-version')), findsOneWidget);
    await tester.pageBack();
    await _settle(tester);

    // Profile > Terms you accepted (empty or a list, never an error).
    await tester.scrollUntilVisible(
      find.text('Terms you accepted'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Terms you accepted'));
    await _settle(tester);
    expect(find.textContaining('Something went wrong'), findsNothing);
  });
}
