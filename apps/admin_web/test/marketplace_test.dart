import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_admin/features/marketplace/presentation/marketplace_screen.dart';
import 'package:rental_admin/features/shell/application/admin_providers.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

/// Fails the first switch the way a lost connection does.
class _Offline extends FakeMarketplaceRepository {
  _Offline({super.terms});
  bool online = false;

  @override
  Future<MarketplaceConfig> setMode({
    required MarketplaceMode mode,
    required int expectedVersion,
    required String reason,
  }) async {
    if (!online) throw const AppException('No connection.', code: 'NETWORK');
    return super
        .setMode(mode: mode, expectedVersion: expectedVersion, reason: reason);
  }
}

class _NoPeerTerms extends FakeAdminTermsRepository {
  @override
  TermsDocument? active(TermsAudience audience) =>
      audience == TermsAudience.peerToPeer ? null : super.active(audience);
}

class _BrokenStatus implements AppStatusRepository {
  @override
  Future<AppStatus> status() async =>
      throw const AppException('No connection.', code: 'NETWORK');
}

void main() {
  // The in-memory terms start with a published version of each document.
  final terms = FakeAdminTermsRepository();

  Future<void> open(
    WidgetTester tester,
    FakeMarketplaceRepository repo, {
    AppStatusRepository? status,
    Size size = const Size(1200, 1600),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminMarketplaceRepositoryProvider.overrideWithValue(repo),
          adminAppStatusRepositoryProvider.overrideWithValue(
            status ??
                FakeAppStatusRepository(
                  current: const AppStatus(minAppVersion: '1.1.0'),
                ),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: MarketplaceScreen())),
      ),
    );
    await tester.pumpAndSettle();
  }

  bool enabled(WidgetTester tester, String label) => tester
      .widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text(label),
          matching: find.bySubtype<ButtonStyleButton>(),
        ),
      )
      .enabled;

  String active(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const Key('active-mode'))).data!;

  Future<void> fill(WidgetTester tester, String reason, String name) async {
    await tester.enterText(find.widgetWithText(TextField, 'Reason'), reason);
    await tester.enterText(find.byType(TextField).last, name);
    await tester.pump();
  }

  Future<void> confirm(WidgetTester tester) async {
    await tester.tap(find.text('Switch the mode'));
    await tester.pumpAndSettle();
  }

  testWidgets('a switch needs a reason and the name, and lands in the history',
      (tester) async {
    final repo = FakeMarketplaceRepository(terms: terms);
    await open(tester, repo);
    expect(active(tester), 'Managed Rental');
    expect(find.text('Nobody has switched the mode yet.'), findsOneWidget);

    await tester.tap(find.text('Switch to Peer-to-Peer'));
    await tester.pumpAndSettle();
    await fill(tester, 'Pilot starts', 'Managed Rental');
    expect(enabled(tester, 'Switch the mode'), isFalse);
    await fill(tester, '  ', 'Peer-to-Peer');
    expect(enabled(tester, 'Switch the mode'), isFalse);
    await fill(tester, 'Pilot starts', ' peer-to-peer ');
    await confirm(tester);

    expect(active(tester), 'Peer-to-Peer');
    expect(find.text('Managed Rental to Peer-to-Peer'), findsOneWidget);
    expect(find.textContaining('Pilot starts'), findsOneWidget);
    expect(find.text('Switch to Managed Rental'), findsOneWidget);
  });

  testWidgets('Cancel changes nothing', (tester) async {
    final repo = FakeMarketplaceRepository(terms: terms);
    await open(tester, repo);
    await tester.tap(find.text('Switch to Peer-to-Peer'));
    await tester.pumpAndSettle();
    await fill(tester, 'Pilot starts', 'Peer-to-Peer');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repo.store.marketplace.mode, MarketplaceMode.managedRental);
  });

  testWidgets('when another admin was faster, the page says so and reloads',
      (tester) async {
    final repo = FakeMarketplaceRepository(terms: terms);
    await open(tester, repo);
    await tester.tap(find.text('Switch to Peer-to-Peer'));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => repo.setMode(
        mode: MarketplaceMode.peerToPeer,
        expectedVersion: 1,
        reason: 'The other admin',
      ),
    );
    await fill(tester, 'Pilot starts', 'Peer-to-Peer');
    await confirm(tester);

    expect(find.byType(AlertDialog), findsNothing);
    expect(
      find.textContaining('switched while this page was open'),
      findsOneWidget,
    );
    expect(active(tester), 'Peer-to-Peer');
    expect(find.textContaining('The other admin'), findsOneWidget);
    expect(find.byIcon(Icons.swap_horiz), findsNWidgets(2));
  });

  testWidgets('a lost connection keeps the dialog and what was typed',
      (tester) async {
    final repo = _Offline(terms: terms);
    await open(tester, repo);
    await tester.tap(find.text('Switch to Peer-to-Peer'));
    await tester.pumpAndSettle();
    await fill(tester, 'Pilot starts', 'Peer-to-Peer');
    await confirm(tester);
    expect(find.textContaining('No connection'), findsOneWidget);
    expect(find.text('Pilot starts'), findsOneWidget);

    repo.online = true;
    await confirm(tester);
    expect(active(tester), 'Peer-to-Peer');
  });

  testWidgets('without the permission the page is read-only', (tester) async {
    await open(
      tester,
      FakeMarketplaceRepository(terms: terms, canChange: false),
    );
    expect(find.text('You can look, but not switch'), findsOneWidget);
    expect(find.textContaining('Switch to'), findsNothing);
    expect(find.text('What each mode means'), findsOneWidget);
  });

  testWidgets('without Peer-to-Peer terms the button is off', (tester) async {
    await open(tester, FakeMarketplaceRepository(terms: _NoPeerTerms()));
    expect(find.text('Peer-to-Peer terms are missing'), findsOneWidget);
    expect(enabled(tester, 'Switch to Peer-to-Peer'), isFalse);
  });

  for (final (name, status) in <(String, AppStatusRepository)>[
    ('an older minimum version', FakeAppStatusRepository()),
    ('a minimum version that cannot be read', _BrokenStatus()),
  ]) {
    testWidgets('$name warns, also in the dialog', (tester) async {
      await open(
        tester,
        FakeMarketplaceRepository(terms: terms),
        status: status,
      );
      expect(find.text('Older apps cannot show Peer-to-Peer'), findsOneWidget);
      await tester.tap(find.text('Switch to Peer-to-Peer'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Warning: apps older than'), findsOneWidget);
    });
  }

  testWidgets('no warning once every app can show it', (tester) async {
    await open(tester, FakeMarketplaceRepository(terms: terms));
    expect(find.text('Older apps cannot show Peer-to-Peer'), findsNothing);
  });

  testWidgets('the page and the dialog fit a phone', (tester) async {
    await open(
      tester,
      FakeMarketplaceRepository(terms: terms),
      status: FakeAppStatusRepository(),
      size: const Size(360, 640),
    );
    await tester.tap(find.text('Switch to Peer-to-Peer'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
