import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental/features/complaints/application/complaint_providers.dart';
import 'package:rental/features/complaints/routes.dart';
import 'package:rental/features/notifications/application/notification_text.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

/// Sending a complaint and reading its status, deadline and answer.

Future<void> _open(
  WidgetTester tester,
  String location,
  ComplaintRepository repo,
) async {
  tester.view.physicalSize = const Size(1000, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final router = GoRouter(initialLocation: location, routes: complaintsRoutes);
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [complaintRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _fill(WidgetTester tester, String text) async {
  await tester.tap(find.byType(DropdownButtonFormField<ComplaintCategory>));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Item or delivery').last);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextFormField), text);
  await tester.tap(find.text('Send complaint'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('sending one from a booking shows its number and deadline',
      (tester) async {
    final repo = FakeComplaintRepository(
      store: FakeComplaintStore(now: () => DateTime.utc(2027, 1, 7, 6)),
    );
    await _open(tester, '/complaints/new?booking=b-1', repo);
    await _fill(tester, 'The tent arrived without poles.');
    expect(find.text('C-2027-00001'), findsOneWidget);
    expect(
      find.textContaining(
        Formatters.date(DateTime.utc(2027, 1, 22, 6).toLocal()),
      ),
      findsOneWidget,
    );
    expect(repo.store.all.single.bookingId, 'b-1');

    await tester.tap(find.text('See my complaints'));
    await tester.pumpAndSettle();
    expect(find.text('Received'), findsOneWidget);
    expect(find.text('The tent arrived without poles.'), findsOneWidget);
  });

  testWidgets('nothing is sent without a category and enough text',
      (tester) async {
    final repo = FakeComplaintRepository();
    await _open(tester, '/complaints/new', repo);
    await tester.tap(find.text('Send complaint'));
    await tester.pumpAndSettle();
    expect(find.text('Choose one.'), findsOneWidget);
    expect(find.text('Write at least 10 characters.'), findsOneWidget);
    expect(repo.store.all, isEmpty);
  });

  testWidgets('five open complaints: the sixth is explained', (tester) async {
    final repo = FakeComplaintRepository();
    await tester.runAsync(() async {
      for (var i = 0; i < ComplaintLimits.maxOpen; i++) {
        await repo.submit(
          category: ComplaintCategory.other,
          description: 'Complaint number $i',
        );
      }
    });
    await _open(tester, '/complaints/new', repo);
    await _fill(tester, 'One more complaint.');
    expect(
      find.textContaining('5 complaints without an answer'),
      findsOneWidget,
    );
  });

  testWidgets('the list shows a late answer and a given answer',
      (tester) async {
    final store = FakeComplaintStore(now: () => DateTime.utc(2020));
    final repo = FakeComplaintRepository(store: store);
    await _open(tester, '/complaints', repo);
    expect(find.text('No complaints'), findsOneWidget);

    await tester.runAsync(() async {
      final first = await repo.submit(
        category: ComplaintCategory.payment,
        description: 'The refund never arrived.',
      );
      await repo.submit(
        category: ComplaintCategory.privacy,
        description: 'Please delete my photo.',
      );
      await FakeAdminComplaintRepository(store: store)
          .close(first.id, upheld: true, answer: 'Paid today.');
    });
    await tester.pumpWidget(const SizedBox());
    await _open(tester, '/complaints', repo);
    expect(find.text('Paid today.'), findsOneWidget);
    expect(find.textContaining('is late'), findsOneWidget);
  });

  test('complaint notifications open the list', () {
    for (final event in [
      'complaint_received',
      'complaint_in_review',
      'complaint_answered',
    ]) {
      final copy = notificationCopy(
        AppNotification(
          id: 'n',
          event: event,
          createdAt: DateTime.utc(2027),
          role: NotificationRole.borrower,
        ),
      );
      expect(copy.route, '/complaints', reason: event);
      expect(copy.title, startsWith('Complaint'));
    }
  });
}
