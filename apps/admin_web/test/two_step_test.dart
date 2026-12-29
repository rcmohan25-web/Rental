import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_admin/app.dart';
import 'package:rental_admin/features/settings/presentation/settings_screen.dart';
import 'package:rental_admin/features/shell/application/admin_providers.dart';
import 'package:rental_admin/features/shell/presentation/admin_shell.dart';
import 'package:rental_admin/features/shell/presentation/two_step_screen.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

class _RefusingSettings extends FakeAdminSettingsRepository {
  @override
  Future<void> update(String key, Object value) async =>
      throw const AppException('Code needed.', code: 'TWO_STEP_REQUIRED');
}

class _NoStatus extends FakeTwoStepRepository {
  bool online = false;

  @override
  Future<TwoStepStatus> status() async => online
      ? TwoStepStatus.codeNeeded
      : throw const AppException('No connection.', code: 'NETWORK');
}

void main() {
  late FakeIdentityStore store;

  setUp(() {
    store = FakeIdentityStore(currentUserId: FakeIdentityStore.adminId);
  });

  Future<void> open(WidgetTester tester, FakeTwoStepRepository twoStep) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminAuthRepositoryProvider
              .overrideWithValue(FakeAuthRepository(store: store)),
          adminProfileRepositoryProvider
              .overrideWithValue(FakeProfileRepository(store: store)),
          adminTwoStepRepositoryProvider.overrideWithValue(twoStep),
        ],
        child: const RentalAdminApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> enter(WidgetTester tester, String code) async {
    await tester.enterText(find.byType(TextFormField), code);
    await tester.tap(find.byType(PrimaryButton));
    await tester.pumpAndSettle();
  }

  testWidgets('with an app set up, the panel opens only after its code', (
    tester,
  ) async {
    await open(
      tester,
      FakeTwoStepRepository(current: TwoStepStatus.codeNeeded),
    );
    expect(find.byType(TwoStepScreen), findsOneWidget);
    expect(find.byType(AdminShell), findsNothing);
    expect(find.text('Not now'), findsNothing);

    await enter(tester, '12');
    expect(find.text('Enter the 6 digits.'), findsOneWidget);
    await enter(tester, '000000');
    expect(find.textContaining('That code is not right'), findsOneWidget);
    expect(find.byType(AdminShell), findsNothing);

    await enter(tester, FakeIdentityStore.code);
    expect(find.byType(AdminShell), findsOneWidget);
  });

  testWidgets('a required set-up shows the key and cannot be skipped', (
    tester,
  ) async {
    await open(
      tester,
      FakeTwoStepRepository(current: TwoStepStatus.setupNeeded),
    );
    expect(find.text('Not now'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('QR code')), findsOneWidget);
    expect(
      find.text('JBSW Y3DP EHPK 3PXP JBSW Y3DP EHPK 3PXP'),
      findsOneWidget,
    );
    await enter(tester, FakeIdentityStore.code);
    expect(find.byType(AdminShell), findsOneWidget);
  });

  testWidgets('an offered set-up can wait', (tester) async {
    await open(tester, FakeTwoStepRepository(current: TwoStepStatus.offered));
    expect(find.byType(TwoStepScreen), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.byType(AdminShell), findsOneWidget);
  });

  testWidgets('the key can be copied', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await open(
      tester,
      FakeTwoStepRepository(current: TwoStepStatus.setupNeeded),
    );
    await tester.tap(find.byTooltip('Copy the key'));
    expect(copied, 'JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP');
  });

  testWidgets('no answer about the second step keeps the panel closed', (
    tester,
  ) async {
    final twoStep = _NoStatus();
    await open(tester, twoStep);
    expect(find.byType(AdminShell), findsNothing);
    expect(find.byType(ErrorState), findsOneWidget);
    twoStep.online = true;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsOneWidget);
  });

  testWidgets('an admin can leave the page by signing out', (tester) async {
    await open(
      tester,
      FakeTwoStepRepository(current: TwoStepStatus.codeNeeded),
    );
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(store.currentUserId, isNull);
    expect(find.text('Sign in'), findsOneWidget);
  });

  testWidgets('a switch that is refused says why', (tester) async {
    tester.view.physicalSize = const Size(1600, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminSettingsRepositoryProvider
              .overrideWithValue(_RefusingSettings()),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: SettingsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Two-step sign-in required for admins'));
    await tester.pumpAndSettle();
    expect(
      find.text('Set up two-step sign-in for your own account first, then '
          'require it.'),
      findsOneWidget,
    );
  });
}
