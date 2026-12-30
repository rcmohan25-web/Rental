import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rental_admin/app.dart';
import 'package:rental_admin/features/overview/application/overview_providers.dart';
import 'package:rental_admin/features/shell/application/admin_providers.dart';
import 'package:rental_data/rental_data.dart';

ProviderScope _app(FakeIdentityStore store, {AdminDeliveryStatus? delivery}) =>
    ProviderScope(
      overrides: [
        if (delivery != null)
          adminDeliveryStatusProvider.overrideWith((ref) async => delivery),
        adminAuthRepositoryProvider.overrideWithValue(
          FakeAuthRepository(store: store),
        ),
        adminProfileRepositoryProvider.overrideWithValue(
          FakeProfileRepository(store: store),
        ),
      ],
      child: const RentalAdminApp(),
    );

void main() {
  testWidgets('a signed-in admin sees the shell with the overview', (
    tester,
  ) async {
    final store = FakeIdentityStore(currentUserId: FakeIdentityStore.adminId);
    await tester.pumpWidget(_app(store));
    await tester.pumpAndSettle();

    expect(find.text('Rental Admin'), findsOneWidget);
    // The overview is a real screen. Only its top is built on the 800x600 test
    // surface, so check the first heading (the scheduled checks card is further down).
    expect(find.text('Needs work'), findsOneWidget);
  });

  for (final (stuck, label) in [(0, 'Set up'), (26, 'Not sending')]) {
    testWidgets('the card for push and e-mail says "$label"', (tester) async {
      tester.view.physicalSize = const Size(1400, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = FakeIdentityStore(currentUserId: FakeIdentityStore.adminId);
      await tester.pumpWidget(
        _app(
          store,
          delivery: AdminDeliveryStatus.fromJson({
            'pg_net': true,
            'vault_configured': true,
            'stuck': stuck,
          }),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(label), findsOneWidget);
      expect(
        find.textContaining('could not be sent for more than an hour'),
        stuck > 0 ? findsOneWidget : findsNothing,
      );
    });
  }

  testWidgets('a signed-out visitor sees the login page', (tester) async {
    await tester.pumpWidget(_app(FakeIdentityStore()));
    await tester.pumpAndSettle();

    expect(
      find.text('Sign in with your Sapati staff account.'),
      findsOneWidget,
    );
    expect(find.text('Needs work'), findsNothing);
  });

  testWidgets('a normal user is refused and signed out', (tester) async {
    final store = FakeIdentityStore(
      accounts: [
        FakeAccount(
          id: 'u1',
          email: 'user@example.test',
          password: 'longenough',
          fullName: 'Normal User',
        ),
      ],
      currentUserId: 'u1',
    );
    await tester.pumpWidget(_app(store));
    await tester.pumpAndSettle();

    expect(find.text('This account is not a Sapati admin.'), findsOneWidget);
    expect(store.currentUserId, isNull);
  });
}
