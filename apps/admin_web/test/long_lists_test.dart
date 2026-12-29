import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_admin/features/audit_log/application/audit_providers.dart';
import 'package:rental_admin/features/orders/application/orders_providers.dart';
import 'package:rental_admin/features/orders/presentation/orders_screen.dart';
import 'package:rental_admin/features/settlement/presentation/settlement_screen.dart';
import 'package:rental_admin/features/shell/application/admin_providers.dart';
import 'package:rental_admin/features/shell/application/paged.dart';
import 'package:rental_core/rental_core.dart' show Formatters, ListPage;
import 'package:rental_data/rental_data.dart';

/// Long lists: every row can be reached, and a list that is not complete says so.
Booking _booking(int n, BookingStatus status) => Booking.fromJson({
      ...FakeData.seedBookings(DateTime(2026, 6)).first.toJson(),
      'id': 'many-$n',
      'status': status.wire,
      'created_at':
          DateTime.utc(2026).add(Duration(hours: n)).toIso8601String(),
    });

FakeBookingStore _store(int count, BookingStatus status) {
  final store = FakeBookingStore()..ensureSeeded(DateTime.now(), seed: []);
  for (var n = 0; n < count; n++) {
    store.add(_booking(n, status));
  }
  return store;
}

Future<void> _pump(
  WidgetTester tester,
  Widget screen,
  List<Override> overrides, {
  double height = 900,
}) async {
  tester.view.physicalSize = Size(1200, height);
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
  ProviderContainer container(List<Override> overrides) {
    final c = ProviderContainer(overrides: overrides);
    addTearDown(c.dispose);
    return c;
  }

  test('orders: what waits longest first, closed ones newest first', () async {
    for (final (filter, status, first) in [
      (OrderFilter.requested, BookingStatus.requested, 'many-0'),
      (OrderFilter.closed, BookingStatus.completed, 'many-119'),
    ]) {
      final c = container([
        adminOrderRepositoryProvider.overrideWithValue(
          FakeAdminOrderRepository(store: _store(120, status)),
        ),
      ]);
      final provider = adminOrdersProvider(filter);
      c.listen(provider, (_, __) {});
      expect((await c.read(provider.future)).items.first.booking.id, first);
      await c.read(provider.notifier).loadMore();
      expect(c.read(provider).value!.items, hasLength(100));
      expect(c.read(provider).value!.hasMore, isTrue);
      await c.read(provider.notifier).loadMore();
      final all = c.read(provider).value!;
      expect(all.items.map((o) => o.booking.id).toSet(), hasLength(120));
      expect(all.hasMore, isFalse);
    }
  });

  test('two taps load one page, a failed page can be tried again', () async {
    var calls = 0;
    var broken = false;
    final provider =
        AsyncNotifierProvider.autoDispose<PagedNotifier<int>, ListPage<int>>(
      () => PagedNotifier(
        (ref) => (after) async {
          calls++;
          if (broken) throw Exception('offline');
          return ListPage.part([for (var i = 0; i < 9; i++) i], after, 3);
        },
      ),
    );
    final c = container([]);
    c.listen(provider, (_, __) {});
    await c.read(provider.future);
    final notifier = c.read(provider.notifier);
    await Future.wait([notifier.loadMore(), notifier.loadMore()]);
    expect(calls, 2);

    broken = true;
    await notifier.loadMore();
    expect(c.read(provider).value!.moreFailed, isTrue);
    expect(c.read(provider).value!.items, hasLength(6), reason: 'rows stay');
    broken = false;
    await notifier.loadMore();
    expect(c.read(provider).value!.items, hasLength(9));

    // Reloaded while a page is on its way: the late page is dropped.
    c.invalidate(provider);
    await c.read(provider.future);
    final late = c.read(provider.notifier).loadMore();
    c.invalidate(provider);
    await c.read(provider.future);
    await late;
    expect(c.read(provider).value!.items, [0, 1, 2]);
  });

  testWidgets('the orders screen shows that there is more', (tester) async {
    await _pump(tester, const OrdersScreen(), [
      adminOrderRepositoryProvider.overrideWithValue(
        FakeAdminOrderRepository(
          store: _store(60, BookingStatus.ownerAccepted),
        ),
      ),
    ]);
    final list = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(
      find.text('First 50 shown. There are more.'),
      2000,
      scrollable: list,
      maxScrolls: 100,
    );
    await tester.ensureVisible(find.text('Show more'));
    await tester.tap(find.text('Show more'));
    await tester.pumpAndSettle();
    expect(find.text('First 50 shown. There are more.'), findsNothing);
  });

  testWidgets('the sums of the ledger cover every row', (tester) async {
    final store = _store(60, BookingStatus.completed);
    for (var n = 0; n < 60; n++) {
      store.ledger.add(
        FakeLedgerRow(
          id: 'row-$n',
          bookingId: 'many-$n',
          userId: FakeData.ownerPrasantaId,
          kind: n.isEven ? 'lender_earning' : 'deposit_refund',
          amount: 100,
          status: 'due',
          createdAt: DateTime.utc(2026),
        ),
      );
    }
    await _pump(tester, const SettlementScreen(), [
      adminCaseRepositoryProvider
          .overrideWithValue(FakeAdminCaseRepository(store: store)),
      adminLedgerRepositoryProvider
          .overrideWithValue(FakeAdminLedgerRepository(store: store)),
    ]);
    await tester.tap(find.text('Payouts and refunds due'));
    await tester.pumpAndSettle();
    // The fake adds its own demo rows, so count what is really there.
    final due = store.ledger.where((r) => r.status == 'due').toList();
    expect(due.length, greaterThan(ListPage.size));
    String sum(String kind) => Formatters.npr(
          due.where((r) => r.kind == kind).fold(0, (t, r) => t + r.amount),
        );
    expect(
      find.text(
        'All ${due.length}: Owner earnings ${sum('lender_earning')}  |  '
        'Deposit refunds ${sum('deposit_refund')}',
      ),
      findsOneWidget,
    );
  });

  test('the audit log goes back to its first entry', () async {
    final c = container([
      adminAuditRepositoryProvider.overrideWithValue(_LongAudit()),
    ]);
    final provider = adminAuditProvider('');
    c.listen(provider, (_, __) {});
    await c.read(provider.future);
    while (c.read(provider).value!.hasMore) {
      await c.read(provider.notifier).loadMore();
    }
    expect(
      c.read(provider).value!.items.map((e) => e.id),
      [for (var i = 130; i > 0; i--) i],
    );
  });
}

class _LongAudit implements AdminAuditRepository {
  @override
  Future<AuditPage> list({String? action, int limit = 100, int? beforeId}) =>
      Future.value(
        AuditPage(
          entries: [
            for (var i = (beforeId ?? 131) - 1;
                i > 0 && i >= (beforeId ?? 131) - limit;
                i--)
              AuditEntry(
                id: i,
                createdAt: DateTime.utc(2026),
                action: 'review_kyc',
                targetId: '$i',
                actorId: 'admin',
                actorName: 'Asha',
                actorRole: 'admin',
              ),
          ],
          actions: const ['review_kyc'],
        ),
      );
}
