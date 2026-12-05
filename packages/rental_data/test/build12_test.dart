import 'package:flutter_test/flutter_test.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

Future<String?> _code(Future<Object?> Function() run) async {
  try {
    await run();
    return null;
  } on AppException catch (e) {
    return e.code;
  }
}

void main() {
  test('device tokens: register, register again, remove', () async {
    final repo = FakePushRepository();
    expect(
      await _code(() => repo.registerDeviceToken('short')),
      'INVALID_VALUE',
    );
    await repo.registerDeviceToken('token-aaaaaaaaaaaaaaaaaaaaaaaa');
    await repo.registerDeviceToken('token-aaaaaaaaaaaaaaaaaaaaaaaa');
    expect(repo.tokens, hasLength(1));
    await repo.removeDeviceToken('token-aaaaaaaaaaaaaaaaaaaaaaaa');
    expect(repo.tokens, isEmpty);
  });

  test('preferences: defaults, partial updates, unknown events', () async {
    final repo = FakePushRepository();
    final first = await repo.getPreferences();
    expect(first.pushEnabled, isTrue);
    expect(first.emailEnabled, isTrue);
    expect(first.mutedEvents, isEmpty);
    expect(first.emailEvents, contains('booking_payment_verified'));

    await repo.setPreferences(mutedEvents: {'reminder_pay_now'});
    final second = await repo.setPreferences(emailEnabled: false);
    expect(second.mutedEvents, {'reminder_pay_now'});
    expect(second.emailEnabled, isFalse);
    expect(second.pushEnabled, isTrue);

    expect(
      await _code(() => repo.setPreferences(mutedEvents: {'nope'})),
      'INVALID_VALUE',
    );
  });

  test('preferences come from the server JSON', () {
    final p = NotificationPreferences.fromJson({
      'push_enabled': false,
      'email_enabled': true,
      'muted_events': ['review_received'],
      'events': ['review_received', 'welcome'],
      'email_events': ['booking_completed'],
    });
    expect(p.pushEnabled, isFalse);
    expect(p.isMuted('review_received'), isTrue);
    expect(p.isMuted('welcome'), isFalse);
  });

  test('the backend gives the fake when offline', () {
    expect(RentalBackend.push(), isA<FakePushRepository>());
  });
}
