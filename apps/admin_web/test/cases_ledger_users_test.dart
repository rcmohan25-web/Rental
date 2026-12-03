import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_admin/features/disputes/presentation/case_detail_screen.dart';
import 'package:rental_admin/features/settlement/presentation/settlement_screen.dart';
import 'package:rental_admin/features/shell/application/admin_providers.dart';
import 'package:rental_admin/features/users/presentation/users_screen.dart';
import 'package:rental_data/rental_data.dart';

/// Build 0.6: case decision, settlement and payout recording, user suspension (fake data).
Future<void> _pump(
  WidgetTester tester,
  Widget screen,
  List<Override> overrides,
) async {
  // Very tall, so the long case page is built in one go; wide, so the whole users table fits.
  tester.view.physicalSize = const Size(2400, 6000);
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
  testWidgets('the damage case shows the evidence and opens a dispute', (
    tester,
  ) async {
    final store = FakeBookingStore();
    await _pump(tester, const CaseDetailScreen(bookingId: 'demo-damage'), [
      adminCaseRepositoryProvider.overrideWithValue(
        FakeAdminCaseRepository(store: store),
      ),
    ]);
    expect(find.text('Damage claims'), findsOneWidget);
    expect(find.text('Borrower original ID'), findsOneWidget);
    expect(find.text('Concern at pickup'), findsOneWidget);

    await tester.ensureVisible(find.text('Open dispute'));
    await tester.tap(find.text('Open dispute'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Comparing photos');
    await tester.tap(find.text('Open dispute').last);
    await tester.pumpAndSettle();

    expect(store.byId('demo-damage').status, BookingStatus.disputed);
    expect(store.cases['demo-damage']!.openNote, 'Comparing photos');
  });

  testWidgets('settling a smooth return makes the earning and refund due', (
    tester,
  ) async {
    final store = FakeBookingStore();
    await _pump(tester, const SettlementScreen(), [
      adminCaseRepositoryProvider.overrideWithValue(
        FakeAdminCaseRepository(store: store),
      ),
      adminLedgerRepositoryProvider.overrideWithValue(
        FakeAdminLedgerRepository(store: store),
      ),
    ]);
    // Build 0.7: the late return (late fee approved) is ready to settle too.
    expect(find.text('Settle'), findsNWidgets(2));
    await tester.tap(find.text('Settle').first);
    await tester.pumpAndSettle();
    expect(find.text('Settle'), findsOneWidget);
    await tester.tap(find.text('Settle'));
    await tester.pumpAndSettle();

    expect(store.byId('demo-returned').status, BookingStatus.completed);
    expect(store.byId('demo-late').status, BookingStatus.completed);
    expect(store.cases['demo-late']!.decision, 'deduct');
    expect(
      store.ledger
          .where((e) => e.bookingId == 'demo-returned' && e.status == 'due')
          .length,
      2,
    );
    expect(find.text('Nothing to settle'), findsOneWidget);
  });

  testWidgets('recording a payout needs a reference and marks it paid', (
    tester,
  ) async {
    final store = FakeBookingStore();
    await _pump(tester, const SettlementScreen(), [
      adminCaseRepositoryProvider.overrideWithValue(
        FakeAdminCaseRepository(store: store),
      ),
      adminLedgerRepositoryProvider.overrideWithValue(
        FakeAdminLedgerRepository(store: store),
      ),
    ]);
    final chip = find.widgetWithText(ChoiceChip, 'Payouts and refunds due');
    expect(chip, findsOneWidget);
    await tester.tap(chip);
    await tester.pumpAndSettle();

    // These two expectations say which state the list is in if it fails.
    expect(find.text('Something went wrong. Please try again.'), findsNothing);
    expect(find.text('Nothing to pay'), findsNothing);
    // The demo store starts with one due payout (the earning of demo-settled).
    expect(find.text('Record payout'), findsOneWidget);

    await tester.tap(find.text('Record payout'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'ESW-PAYOUT-9');
    await tester.tap(find.text('Record as paid'));
    await tester.pumpAndSettle();

    expect(
      store.ledger.singleWhere((e) => e.id == 'demo-ledger-earning').status,
      'paid',
    );
    expect(find.text('Nothing to pay'), findsOneWidget);
  });

  testWidgets('an admin suspends a user with a reason', (tester) async {
    final users = FakeAdminUserRepository();
    await _pump(tester, const UsersScreen(), [
      adminUserRepositoryProvider.overrideWithValue(users),
    ]);
    expect(find.text('Sita Maharjan'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'sita');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Prasanta Shrestha'), findsNothing);

    await tester.tap(find.text('Suspend'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Reported twice');
    await tester.tap(find.text('Suspend').last);
    await tester.pumpAndSettle();

    expect(find.text('Suspended'), findsOneWidget);
    expect(find.text('Reactivate'), findsOneWidget);
  });
}
