import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental/features/notifications/application/notification_providers.dart';
import 'package:rental/features/notifications/application/notification_text.dart';
import 'package:rental/features/notifications/presentation/notifications_screen.dart';
import 'package:rental/features/profile_kyc/application/profile_providers.dart';
import 'package:rental/features/profile_kyc/presentation/delete_account_screen.dart';
import 'package:rental/features/reviews/application/review_providers.dart';
import 'package:rental/features/reviews/presentation/reviews_screen.dart';
import 'package:rental/shared/report_dialog.dart';
import 'package:rental/shared/safety_providers.dart';
import 'package:rental_core/rental_core.dart' show AppException;
import 'package:rental_data/rental_data.dart';

/// Build 0.7 (Mohan): notification centre, ratings, reports and account deletion on fakes.
Booking _booking(String id, BookingStatus status) {
  final seed = FakeData.seedBookings(DateTime.now()).first;
  return Booking.fromJson({
    ...seed.toJson(),
    'id': id,
    'borrower_id': FakeData.borrowerId,
    'status': status.wire,
  });
}

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

class _RefusingAccount implements AccountRepository {
  @override
  Future<AccountDeletionResult> deleteMyAccount() async =>
      throw const AppException('busy', code: 'ACTIVE_BOOKINGS_EXIST');
}

void main() {
  test('notification text: routes by role, unknown events stay readable', () {
    final verified = AppNotification(
      id: 'n1',
      event: 'booking_payment_verified',
      bookingId: 'b1',
      itemTitle: 'Tent',
      createdAt: DateTime.utc(2026, 12, 10),
      role: NotificationRole.renter,
    );
    expect(notificationCopy(verified).route, '/handover/b1');
    expect(notificationCopy(verified).body, contains('6-digit code'));
    final pay = AppNotification(
      id: 'n2',
      event: 'reminder_pay_now',
      bookingId: 'b2',
      createdAt: DateTime.utc(2026, 12, 10),
      role: NotificationRole.borrower,
    );
    expect(notificationCopy(pay).route, '/bookings/b2/pay');
    final unknown = AppNotification(
      id: 'n3',
      event: 'something_new',
      createdAt: DateTime.utc(2026, 12, 10),
    );
    expect(notificationCopy(unknown).title, 'Update');
  });

  testWidgets('the notification centre lists updates and marks all read', (
    tester,
  ) async {
    _tall(tester);
    final store = FakeBookingStore()
      ..ensureSeeded(
        DateTime.now(),
        seed: [_booking('b-paid', BookingStatus.paymentVerified)],
      );
    final repo = FakeNotificationRepository(store: store);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [notificationRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: NotificationsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Welcome to Rental'), findsOneWidget);
    expect(find.text('Payment verified'), findsOneWidget);
    expect(find.text('Mark all read'), findsOneWidget);

    await tester.tap(find.text('Mark all read'));
    await tester.pumpAndSettle();
    expect(find.text('Mark all read'), findsNothing);
    // A fake's Future.delayed never fires under the test's fake clock: read it with real async.
    expect(await tester.runAsync(repo.unreadCount), 0);
  });

  testWidgets('a completed booking can be rated once', (tester) async {
    _tall(tester);
    final store = FakeBookingStore()
      ..ensureSeeded(
        DateTime.now(),
        seed: [_booking('b-done', BookingStatus.completed)],
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          reviewRepositoryProvider.overrideWithValue(
            FakeReviewRepository(store: store),
          ),
        ],
        child: const MaterialApp(home: ReviewsScreen(bookingId: 'b-done')),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Send rating'));
    await tester.pumpAndSettle();
    expect(find.text('Choose 1 to 5 stars.'), findsOneWidget);

    await tester.tap(find.byTooltip('4 stars'));
    await tester.pump();
    await tester.tap(find.text('Send rating'));
    await tester.pumpAndSettle();

    expect(find.text('Your rating'), findsOneWidget);
    expect(find.text('4 of 5'), findsOneWidget);
    expect(find.text('Send rating'), findsNothing);
  });

  testWidgets('a listing is reported with a reason', (tester) async {
    final reports = FakeReportRepository();
    final item = FakeData.items.first;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [reportRepositoryProvider.overrideWithValue(reports)],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => TextButton(
                onPressed: () =>
                    showReportDialog(context, ref, itemId: item.id),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Report this listing'), findsOneWidget);

    await tester.tap(find.text('Asked to pay outside Sapati'));
    await tester.pump();
    await tester.tap(find.text('Send report'));
    await tester.pumpAndSettle();

    expect(
      find.text('Thank you. Sapati will review your report.'),
      findsOneWidget,
    );
    expect(reports.submitted.single.$2, 'Asked to pay outside Sapati');
  });

  testWidgets('account deletion needs DELETE and explains a refusal', (
    tester,
  ) async {
    _tall(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountRepositoryProvider.overrideWithValue(_RefusingAccount()),
        ],
        child: const MaterialApp(home: DeleteAccountScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // Disabled until the user types DELETE.
    await tester.tap(find.text('Delete my account'));
    await tester.pumpAndSettle();
    expect(find.textContaining('booking in progress'), findsNothing);

    await tester.enterText(find.byType(TextField), 'delete');
    await tester.pump();
    await tester.tap(find.text('Delete my account'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('You have a booking in progress'),
      findsOneWidget,
    );
  });
}
