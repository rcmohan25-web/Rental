import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_admin/features/analytics/presentation/analytics_screen.dart';
import 'package:rental_admin/features/audit_log/presentation/audit_log_screen.dart';
import 'package:rental_admin/features/overview/presentation/overview_screen.dart';
import 'package:rental_admin/features/reports/presentation/reports_screen.dart';
import 'package:rental_admin/features/settlement/application/payout_proof_picker.dart';
import 'package:rental_admin/features/settlement/presentation/settlement_screen.dart';
import 'package:rental_admin/features/shell/application/admin_providers.dart';
import 'package:rental_data/rental_data.dart';

/// Overview and "Run checks now", reports, analytics, audit log, payout proof (fake data).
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

class _FixedProof implements PayoutProofPicker {
  @override
  Future<ImageUpload?> pick() async => ImageUpload(
        bytes: Uint8List.fromList(const [1, 2, 3]),
        fileName: 'transfer.png',
        contentType: 'image/png',
      );
}

void main() {
  testWidgets('the overview counts work and runs the checks by hand', (
    tester,
  ) async {
    final store = FakeBookingStore();
    await _pump(tester, const OverviewScreen(), [
      adminOverviewRepositoryProvider.overrideWithValue(
        FakeAdminOverviewRepository(store: store),
      ),
    ]);
    expect(find.text('Needs work'), findsOneWidget);
    expect(find.text('Payments to verify'), findsOneWidget);
    expect(find.text('Not scheduled: run by hand'), findsOneWidget);
    expect(find.text('No check has run yet.'), findsOneWidget);

    await tester.tap(find.text('Run checks now'));
    await tester.pumpAndSettle();

    expect(find.text('No check has run yet.'), findsNothing);
    expect(find.text('Reminders'), findsOneWidget);
  });

  testWidgets('an admin actions a listing report and pauses the listing', (
    tester,
  ) async {
    final reports = FakeAdminReportRepository();
    await _pump(tester, const ReportsScreen(), [
      adminReportRepositoryProvider.overrideWithValue(reports),
    ]);
    expect(find.text('Decide'), findsNWidgets(2));

    // The one that waits longest comes first; the listing report is the second.
    await tester.tap(find.text('Decide').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pause the listing'));
    await tester.enterText(find.byType(TextField).last, 'Copied photos');
    await tester.tap(find.text('Save decision'));
    await tester.pumpAndSettle();

    expect(find.text('Report closed and the listing paused.'), findsOneWidget);
    expect(find.text('Decide'), findsOneWidget);
    // A fake's Future.delayed never fires under the test's fake clock: read it with real async.
    final closed = await tester.runAsync(
      () => reports.list(status: ReportStatus.actioned),
    );
    expect(closed!.items.single.itemStatus, 'paused');
    expect(closed.items.single.resolutionNote, 'Copied photos');
  });

  testWidgets('analytics show the totals and the charts', (tester) async {
    await _pump(tester, const AnalyticsScreen(), [
      adminAnalyticsRepositoryProvider.overrideWithValue(
        FakeAdminAnalyticsRepository(store: FakeBookingStore()),
      ),
    ]);
    expect(find.text('Requests'), findsWidgets);
    expect(find.text('Sapati commission'), findsOneWidget);
    expect(find.text('Daily activity'), findsOneWidget);
    expect(find.text('Bookings now, by status'), findsOneWidget);

    await tester.tap(find.text('Last 7 days'));
    await tester.pumpAndSettle();
    expect(find.text('Daily activity'), findsOneWidget);
  });

  testWidgets('the audit log lists and filters entries', (tester) async {
    await _pump(tester, const AuditLogScreen(), [
      adminAuditRepositoryProvider
          .overrideWithValue(FakeAdminAuditRepository()),
    ]);
    // The closed action dropdown may also build its item labels, so look inside the tiles.
    final tile = find.widgetWithText(ExpansionTile, 'Report decided');
    expect(tile, findsOneWidget);
    expect(
      find.widgetWithText(ExpansionTile, 'Payout or refund recorded'),
      findsOneWidget,
    );

    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.text('Before'), findsOneWidget);
  });

  testWidgets('a payout is recorded with a screenshot', (tester) async {
    final store = FakeBookingStore();
    await _pump(tester, const SettlementScreen(), [
      adminCaseRepositoryProvider.overrideWithValue(
        FakeAdminCaseRepository(store: store),
      ),
      adminLedgerRepositoryProvider.overrideWithValue(
        FakeAdminLedgerRepository(store: store),
      ),
      payoutProofPickerProvider.overrideWithValue(_FixedProof()),
    ]);
    await tester
        .tap(find.widgetWithText(ChoiceChip, 'Payouts and refunds due'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Record payout'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Attach screenshot'));
    await tester.pumpAndSettle();
    expect(find.text('transfer.png'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'ESW-PROOF-1');
    await tester.tap(find.text('Record as paid'));
    await tester.pumpAndSettle();
    expect(
      store.ledger.singleWhere((e) => e.id == 'demo-ledger-earning').reference,
      'ESW-PROOF-1',
    );
  });
}
