import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_admin/app.dart';
import 'package:rental_admin/features/shell/application/admin_providers.dart';
import 'package:rental_admin/router/admin_router.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../packages/rental_core/test/support/accessibility.dart';

/// Every page of the admin panel, from the router itself: a new page is checked without a change here.
void main() {
  setUpAll(loadAppFonts);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  /// [userId] null: signed out.
  Future<ProviderContainer> open(
    WidgetTester tester, {
    String? userId = FakeIdentityStore.adminId,
    AdminOrderRepository? orders,
    FakeBookingStore? store,
  }) async {
    final identity = FakeIdentityStore(currentUserId: userId);
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        retry: retryLostConnection,
        overrides: [
          adminAuthRepositoryProvider
              .overrideWithValue(FakeAuthRepository(store: identity)),
          adminProfileRepositoryProvider
              .overrideWithValue(FakeProfileRepository(store: identity)),
          adminTwoStepRepositoryProvider
              .overrideWithValue(FakeTwoStepRepository()),
          if (store != null) ...[
            adminLedgerRepositoryProvider
                .overrideWithValue(FakeAdminLedgerRepository(store: store)),
            adminCaseRepositoryProvider
                .overrideWithValue(FakeAdminCaseRepository(store: store)),
          ],
          if (orders != null)
            adminOrderRepositoryProvider.overrideWithValue(orders),
        ],
        child: const RentalAdminApp(),
      ),
    );
    await settle(tester);
    return ProviderScope.containerOf(
      tester.element(find.byType(RentalAdminApp)),
    );
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 60));
  }

  // The panel at its usual size, at 200% zoom, and at 400% zoom or on a phone.
  for (final size in const [
    Size(1440, 4000),
    Size(720, 5000),
    Size(360, 9000),
  ]) {
    testWidgets('every page at ${size.width.toInt()} wide', (tester) async {
      final semantics = tester.ensureSemantics();
      showOn(tester, size);
      final found = <String, List<String>>{};
      final router = (await open(tester)).read(adminRouterProvider);
      for (final path in screenPaths(router)) {
        if (path == '/login' || path == '/two-step') continue;
        router.go(path.replaceFirst(':id', 'demo-returned'));
        await settle(tester);
        found[path] = await accessibilityProblems(tester);
      }
      await close(tester);

      final outside = (await open(tester, userId: null));
      for (final path in ['/login', '/login?denied=1']) {
        outside.read(adminRouterProvider).go(path);
        await settle(tester);
        found[path] = await accessibilityProblems(tester);
      }
      await close(tester);
      semantics.dispose();
      found.removeWhere((_, problems) => problems.isEmpty);
      expect(
        found.keys,
        isEmpty,
        reason: [
          for (final MapEntry(:key, :value) in found.entries)
            '$key\n  ${value.join('\n  ')}',
        ].join('\n'),
      );
    });
  }

  testWidgets('the dialogs with a form', (tester) async {
    final semantics = tester.ensureSemantics();
    showOn(tester, const Size(1440, 2000));
    final store = FakeBookingStore()..ensureSeeded(DateTime.now());
    final booking = store.bookings.first;
    store.ledger.add(
      FakeLedgerRow(
        id: 'due',
        bookingId: booking.id,
        userId: booking.ownerId,
        kind: 'lender_earning',
        amount: 1500,
        status: 'due',
        createdAt: DateTime.now(),
      ),
    );
    final router = (await open(tester, store: store)).read(adminRouterProvider);
    for (final (path, button) in [
      ('/settlement', 'Record payout'),
      ('/prohibited-items', 'Add group'),
    ]) {
      router.go(path);
      await settle(tester);
      if (path == '/settlement') {
        await tester.tap(find.byType(ChoiceChip).at(1));
        await settle(tester);
      }
      await tester.tap(find.text(button).first);
      await settle(tester);
      expect(find.byType(AlertDialog), findsOneWidget, reason: path);
      expect(await accessibilityProblems(tester), isEmpty, reason: path);
      Navigator.of(tester.element(find.byType(AlertDialog))).pop();
      await settle(tester);
    }
    await close(tester);
    semantics.dispose();
  });

  testWidgets('a refused list says so at once, with a way to try again', (
    tester,
  ) async {
    showOn(tester, const Size(1440, 900));
    final container = await open(tester, orders: _Refused());
    container.read(adminRouterProvider).go('/orders');
    await settle(tester);
    expect(find.byType(LoadingView), findsNothing);
    expect(find.text('Retry'), findsOneWidget);
    await close(tester);
  });
}

class _Refused extends Fake implements AdminOrderRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      Future<ListPage<AdminOrder>>.error(
        const AppException('No.', code: 'NOT_ALLOWED'),
      );
}
