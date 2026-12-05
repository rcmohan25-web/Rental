import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_admin/features/moderation/presentation/moderation_screen.dart';
import 'package:rental_admin/features/payments/presentation/esewa_payments_screen.dart';
import 'package:rental_admin/features/settings/application/settings_values.dart';
import 'package:rental_admin/features/shell/application/admin_providers.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

/// Builds 1.3 to 1.5 on the admin side: eSewa list, moderation, new settings.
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
  testWidgets('eSewa payments: test-mode label and empty list', (tester) async {
    final repo = FakeGatewayPaymentRepository(store: FakeBookingStore());
    await _pump(tester, const EsewaPaymentsScreen(), [
      adminGatewayRepositoryProvider.overrideWithValue(repo),
    ]);
    expect(find.text(HonestyTexts.gatewayTestMode), findsOneWidget);
    expect(find.text('No eSewa payments'), findsOneWidget);
  });

  testWidgets('moderation: the demo review can be hidden with a reason', (
    tester,
  ) async {
    final repo = FakeAdminModerationRepository();
    await _pump(tester, const ModerationScreen(), [
      adminModerationRepositoryProvider.overrideWithValue(repo),
    ]);
    expect(find.text('Late and rude.'), findsOneWidget);
    await tester.tap(find.text('Hide'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Abusive language');
    await tester.tap(find.widgetWithText(TextButton, 'Hide').last);
    await tester.pumpAndSettle();
    expect(find.text('Show again'), findsOneWidget);
  });

  test('new settings have specs and parse', () {
    final hold =
        settingSpecs.firstWhere((s) => s.key == SettingKeys.paymentHoldMinutes);
    expect(parseSettingInput(hold, '30'), 30);
    expect(() => parseSettingInput(hold, '2'), throwsFormatException);
    expect(
      settingSpecs.map((s) => s.key),
      containsAll([
        SettingKeys.gatewayPayments,
        SettingKeys.deliveryAddressRequired,
      ]),
    );
  });
}
