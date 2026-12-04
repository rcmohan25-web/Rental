import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental/features/profile_kyc/application/terms_history_providers.dart';
import 'package:rental/features/profile_kyc/application/terms_pdf.dart';
import 'package:rental/features/profile_kyc/presentation/about_screen.dart';
import 'package:rental/features/profile_kyc/presentation/accepted_terms_screen.dart';
import 'package:rental/shared/app_status.dart';
import 'package:rental_data/rental_data.dart';

/// Build 0.8 (Phase 5, Mohan): update and notice banners, "Terms you accepted" with its PDF, About.

class _Status implements AppStatusRepository {
  _Status(this.value);
  final AppStatus value;
  @override
  Future<AppStatus> status() async => value;
}

class _Failing implements AppStatusRepository {
  @override
  Future<AppStatus> status() async => throw StateError('offline');
}

AcceptedTerms _accepted({
  bool archived = false,
  String body = 'Clause one.\n\nClause two.',
}) =>
    AcceptedTerms(
      acceptanceId: 'acc-1',
      bookingId: 'b-1',
      itemTitle: 'Sony Alpha A7 III Camera',
      startDate: DateTime(2026, 12, 10),
      endDate: DateTime(2026, 12, 12),
      role: 'borrower',
      acceptedAt: DateTime.utc(2026, 12, 4, 6, 30),
      appVersion: '1.0.0+1',
      terms: TermsDocument(
        id: 't-1',
        title: 'borrower terms',
        version: '1',
        body: body,
        status: TermsStatus.published,
        audience: TermsAudience.borrower,
        createdAt: DateTime.utc(2026, 11, 1),
        publishedAt: DateTime.utc(2026, 11, 1),
      ),
      archived: archived,
    );

Widget _app(Widget home, List<Override> overrides) => ProviderScope(
      overrides: overrides,
      child: MaterialApp(home: Scaffold(body: home)),
    );

void main() {
  group('app status banners', () {
    testWidgets('an old build is asked to update', (tester) async {
      await tester.pumpWidget(
        _app(const AppStatusBanners(), [
          appStatusRepositoryProvider.overrideWithValue(
            _Status(const AppStatus(minAppVersion: '1.1.0')),
          ),
          currentAppVersionProvider.overrideWithValue('1.0.0+1'),
        ]),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('update-banner')), findsOneWidget);
      expect(find.textContaining('1.1.0 or newer'), findsOneWidget);
      expect(find.byKey(const Key('service-notice')), findsNothing);
    });

    testWidgets('a current build sees only the notice', (tester) async {
      await tester.pumpWidget(
        _app(const AppStatusBanners(), [
          appStatusRepositoryProvider.overrideWithValue(
            _Status(
              const AppStatus(
                minAppVersion: '1.0.0',
                serviceNotice: 'Payments are checked 9:00 to 18:00.',
              ),
            ),
          ),
          currentAppVersionProvider.overrideWithValue('1.0.0+1'),
        ]),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('update-banner')), findsNothing);
      expect(find.text('Payments are checked 9:00 to 18:00.'), findsOneWidget);
    });

    testWidgets('a failing status call shows nothing and never blocks',
        (tester) async {
      await tester.pumpWidget(
        _app(const AppStatusBanners(), [
          appStatusRepositoryProvider.overrideWithValue(_Failing()),
        ]),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('update-banner')), findsNothing);
      expect(find.byKey(const Key('service-notice')), findsNothing);
    });
  });

  group('terms you accepted', () {
    testWidgets('lists each accepted version with booking and time',
        (tester) async {
      await tester.pumpWidget(
        _app(const AcceptedTermsScreen(), [
          myAcceptedTermsProvider(null).overrideWith(
            (ref) async => [_accepted(), _accepted(archived: true)],
          ),
        ]),
      );
      await tester.pumpAndSettle();
      expect(find.text('Borrower terms, version 1'), findsNWidgets(2));
      expect(find.textContaining('Sony Alpha A7 III Camera'), findsNWidgets(2));
      expect(find.textContaining('A newer version exists'), findsOneWidget);
    });

    testWidgets('empty state explains when terms are ticked', (tester) async {
      await tester.pumpWidget(
        _app(const AcceptedTermsScreen(bookingId: 'b-9'), [
          myAcceptedTermsProvider('b-9').overrideWith((ref) async => []),
        ]),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nothing accepted yet'), findsOneWidget);
    });

    test('pdfSafe keeps Latin-1 and replaces the rest', () {
      expect(pdfSafe('It’s “fine” – ok…'), 'It\'s "fine" - ok...');
      expect(pdfSafe('Café NPR 1,000'), 'Café NPR 1,000');
      expect(pdfSafe('नेपाल'), '?????'); // 5 code points: न े प ा ल
      expect(pdfSafe('line\nbreak'), 'line\nbreak');
    });

    test('the PDF is a real PDF with a sensible file name', () async {
      final a = _accepted(
        body: List.filled(80, 'A long clause of the terms.').join('\n\n'),
      );
      final bytes = await buildTermsPdf(a);
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      expect(bytes.length, greaterThan(1000));
      expect(
        termsPdfFileName(a),
        matches(r'^rental-terms-borrower-\d{4}-\d{2}-\d{2}\.pdf$'),
      );
    });
  });

  testWidgets('About shows the version and the honesty notes', (tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appStatusRepositoryProvider.overrideWithValue(
            _Status(const AppStatus(minAppVersion: '1.0.0')),
          ),
          currentAppVersionProvider.overrideWithValue('1.0.0+1'),
        ],
        child: const MaterialApp(home: AboutScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Version 1.0.0+1'), findsOneWidget);
    expect(find.text('This version is supported.'), findsOneWidget);
    expect(find.textContaining('outside the app'), findsWidgets);
    expect(find.text('Open source licences'), findsOneWidget);
  });
}
