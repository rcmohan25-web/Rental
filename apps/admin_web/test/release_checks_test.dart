import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_admin/features/release/presentation/release_screen.dart';
import 'package:rental_admin/features/shell/application/admin_providers.dart';
import 'package:rental_data/rental_data.dart';

/// The release checks screen on the fake repository.
Future<void> _pump(
  WidgetTester tester,
  Widget screen,
  List<Override> overrides,
) async {
  tester.view.physicalSize = const Size(2000, 4000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(home: Scaffold(body: screen)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('release checks: summary, every check, terms and app status', (
    tester,
  ) async {
    final repo = FakeAdminReleaseRepository();
    await _pump(tester, const ReleaseScreen(), [
      adminReleaseRepositoryProvider.overrideWithValue(repo),
    ]);
    expect(find.textContaining('Ready for the demo'), findsOneWidget);
    expect(find.text('Row level security on every table'), findsOneWidget);
    expect(find.text('Handover code secret in Vault'), findsOneWidget);
    expect(find.text('Record review'), findsNWidgets(5));
    expect(find.text('Privacy policy, version 1'), findsOneWidget);
    expect(find.text('App version and notice'), findsOneWidget);
  });

  testWidgets('an admin records the legal review of one terms version', (
    tester,
  ) async {
    final repo = FakeAdminReleaseRepository();
    await _pump(tester, const ReleaseScreen(), [
      adminReleaseRepositoryProvider.overrideWithValue(repo),
    ]);
    await tester.tap(find.text('Record review').first);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Sapati legal, memo 12',
    );
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Record review'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Record review'), findsNWidgets(4));
    expect(find.textContaining('Sapati legal, memo 12'), findsOneWidget);
  });

  testWidgets('the minimum version is validated and saved', (tester) async {
    final status = FakeAppStatusRepository();
    final repo = FakeAdminReleaseRepository(appStatus: status);
    await _pump(tester, const ReleaseScreen(), [
      adminReleaseRepositoryProvider.overrideWithValue(repo),
    ]);
    final version = find.widgetWithText(TextFormField, 'Minimum app version');
    await tester.enterText(version, '1.2');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Use three numbers, for example 1.0.0.'), findsOneWidget);
    expect((await status.status()).minAppVersion, '1.0.0');

    await tester.enterText(version, '1.2.0');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect((await status.status()).minAppVersion, '1.2.0');
  });
}
