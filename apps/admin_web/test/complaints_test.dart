import 'package:rental_admin/features/complaints/presentation/complaints_screen.dart';
import 'package:rental_admin/features/shell/application/admin_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_data/rental_data.dart';

void main() {
  testWidgets('an admin reviews and answers a complaint', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final store = FakeComplaintStore(now: () => DateTime.utc(2020));
    await tester.runAsync(
      () => FakeComplaintRepository(store: store).submit(
        category: ComplaintCategory.payment,
        description: 'The refund never arrived.',
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminComplaintRepositoryProvider
              .overrideWithValue(FakeAdminComplaintRepository(store: store)),
        ],
        child: const MaterialApp(home: Scaffold(body: AdminComplaintsScreen())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Late'), findsOneWidget);

    await tester.tap(find.text('Take in review'));
    await tester.pumpAndSettle();
    expect(store.all.single.status, ComplaintStatus.inReview);
    expect(find.text('Take in review'), findsNothing);

    await tester.tap(find.text('Answer and close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not upheld'));
    await tester.tap(find.text('Send answer and close'));
    await tester.pumpAndSettle();
    expect(find.text('Write the answer. The user reads it.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'It was paid on 3 January.');
    await tester.tap(find.text('Send answer and close'));
    await tester.pumpAndSettle();
    expect(store.all.single.status, ComplaintStatus.rejected);
    expect(find.text('No open complaints'), findsOneWidget);

    await tester.tap(find.text('Closed'));
    await tester.pumpAndSettle();
    expect(find.textContaining('It was paid on 3 January.'), findsOneWidget);
  });
}
