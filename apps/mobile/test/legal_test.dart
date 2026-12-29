import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental/features/auth/presentation/sign_up_screen.dart';
import 'package:rental/features/legal/application/legal_providers.dart';
import 'package:rental/features/legal/routes.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

/// Privacy policy, help and company details.

class _Info implements LegalInfoRepository {
  _Info(this.value);
  LegalInfo? value;

  @override
  Future<LegalInfo> info() async =>
      value ?? (throw const AppException('No connection.', code: 'NETWORK'));
}

Future<void> _open(
  WidgetTester tester,
  String location,
  LegalInfoRepository repo,
) async {
  tester.view.physicalSize = const Size(1000, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(path: '/sign-up', builder: (_, __) => const SignUpScreen()),
      ...legalRoutes,
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [legalInfoRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

PrivacyPolicy _policy({required bool reviewed}) => PrivacyPolicy(
      version: '2',
      body: 'The whole policy.',
      publishedAt: DateTime.utc(2026, 12, 29),
      reviewed: reviewed,
    );

void main() {
  testWidgets('sign-up links to the policy and to help', (tester) async {
    await _open(
      tester,
      '/sign-up',
      _Info(LegalInfo(privacy: _policy(reviewed: false))),
    );
    await tester.tap(find.text('Privacy policy'));
    await tester.pumpAndSettle();
    expect(find.text('The whole policy.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Help and contact'));
    await tester.pumpAndSettle();
    expect(find.text('Who runs Rental'), findsOneWidget);
  });

  testWidgets('a policy without a legal review is called a draft',
      (tester) async {
    await _open(
      tester,
      '/privacy',
      _Info(LegalInfo(privacy: _policy(reviewed: false))),
    );
    expect(find.text(HonestyTexts.privacyDraft), findsOneWidget);
    expect(find.textContaining('Version 2'), findsOneWidget);
  });

  testWidgets('a reviewed policy has no draft label', (tester) async {
    await _open(
      tester,
      '/privacy',
      _Info(LegalInfo(privacy: _policy(reviewed: true))),
    );
    expect(find.text(HonestyTexts.privacyDraft), findsNothing);
    expect(find.text('The whole policy.'), findsOneWidget);
  });

  testWidgets('without a policy the app says so and shows a summary',
      (tester) async {
    await _open(tester, '/privacy', _Info(const LegalInfo()));
    expect(find.text(HonestyTexts.privacyNotPublished), findsOneWidget);
    expect(find.text(HonestyTexts.privacySummary), findsOneWidget);
  });

  testWidgets('a policy that cannot be loaded can be retried', (tester) async {
    final repo = _Info(null);
    await _open(tester, '/privacy', repo);
    repo.value = LegalInfo(privacy: _policy(reviewed: true));
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('The whole policy.'), findsOneWidget);
  });

  testWidgets('help shows only the details that are filled in', (tester) async {
    await _open(tester, '/help', _Info(const LegalInfo()));
    expect(find.text(AppConstants.supportEmail), findsOneWidget);
    expect(find.text(HonestyTexts.companyNotRegistered), findsOneWidget);
    expect(find.text('Registration number'), findsNothing);
    expect(find.text('Call'), findsNothing);
  });

  testWidgets('help shows the company and its own contact', (tester) async {
    await _open(
      tester,
      '/help',
      _Info(
        const LegalInfo(
          company: CompanyDetails(
            name: 'Example Pvt. Ltd.',
            registrationNumber: '123/081',
            supportEmail: 'help@example.test',
            supportPhone: '+977 1 5550123',
          ),
        ),
      ),
    );
    expect(find.text('Example Pvt. Ltd.'), findsOneWidget);
    expect(find.text('123/081'), findsOneWidget);
    expect(find.text('help@example.test'), findsOneWidget);
    expect(find.text('+977 1 5550123'), findsOneWidget);
    expect(find.text(HonestyTexts.companyNotRegistered), findsNothing);
  });

  testWidgets('help still gives an address without a connection',
      (tester) async {
    await _open(tester, '/help', _Info(null));
    expect(find.text(AppConstants.supportEmail), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text(HonestyTexts.companyNotRegistered), findsNothing);
  });
}
