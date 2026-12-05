import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental/features/notifications/application/notification_providers.dart';
import 'package:rental/features/notifications/application/notification_text.dart';
import 'package:rental/features/notifications/presentation/notification_settings_screen.dart';
import 'package:rental/shared/push/push_controller.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

void main() {
  group('push data', () {
    test('a tapped push opens the same screen as the bell', () {
      final n = notificationFromPushData({
        'notification_id': 'n1',
        'event': 'booking_payment_verified',
        'role': 'renter',
        'booking_id': 'b1',
        'item_title': 'Camera',
      })!;
      expect(n.role, NotificationRole.renter);
      expect(notificationCopy(n).route, '/handover/b1');
    });

    test('empty strings become null and foreign data is ignored', () {
      final n = notificationFromPushData({
        'notification_id': 'n2',
        'event': 'welcome',
        'booking_id': '',
        'item_title': '',
      })!;
      expect(n.bookingId, isNull);
      expect(n.itemTitle, isNull);
      expect(notificationFromPushData({'event': 'welcome'}), isNull);
      expect(notificationFromPushData({'from': 'someone else'}), isNull);
    });
  });

  testWidgets('settings: switch off one event, it is saved as muted',
      (tester) async {
    // A tall screen, so every switch is built without scrolling.
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakePushRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [pushRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const NotificationSettingsScreen(),
        ),
      ),
    );
    await _pumpUntil(tester, find.text('Push notifications'));
    expect(find.text('Push notifications'), findsOneWidget);
    expect(find.textContaining('not set up'), findsOneWidget);

    await tester.tap(find.widgetWithText(SwitchListTile, 'Request accepted'));
    await _settle(tester);
    expect(
      (await _prefs(tester, repo)).mutedEvents,
      contains('booking_renter_accepted'),
    );

    await tester.tap(find.widgetWithText(SwitchListTile, 'E-mails'));
    await _settle(tester);
    expect((await _prefs(tester, repo)).emailEnabled, isFalse);
  });
}

/// Pumps in small steps (Riverpod updates the widget a frame after the fake
/// repository answers) until [finder] matches, for at most two seconds.
Future<void> _pumpUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 20 && finder.evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// A few short frames: enough for a save to finish, without waiting for
/// animations to stop.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Reads the saved settings outside the test's fake clock: the fake repository
/// waits on a timer, which never fires when awaited directly in a widget test.
Future<NotificationPreferences> _prefs(
  WidgetTester tester,
  FakePushRepository repo,
) async =>
    (await tester.runAsync(repo.getPreferences))!;
