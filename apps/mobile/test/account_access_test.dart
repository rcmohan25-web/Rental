import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental/features/auth/application/auth_error_messages.dart';
import 'package:rental/features/auth/application/auth_providers.dart';
import 'package:rental/features/auth/routes.dart';
import 'package:rental/features/profile_kyc/presentation/change_email_screen.dart';
import 'package:rental/features/profile_kyc/presentation/change_password_screen.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

/// Forgot password, e-mail confirmation, change password and change e-mail, with the app's own
/// routes and guard on the in-memory accounts.
void main() {
  late FakeIdentityStore store;
  late FakeAuthRepository auth;

  setUp(() {
    store = FakeIdentityStore(
      accounts: [
        FakeAccount(
          id: 'mina',
          email: 'mina@example.test',
          password: 'first-password',
          fullName: 'Mina Tamang',
        ),
      ],
    );
    auth = FakeAuthRepository(store: store);
  });

  Future<void> open(WidgetTester tester, String location) async {
    // Tall enough for the whole form, so every button can be tapped.
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Widget page(String text) => Scaffold(body: Text(text));
    final refresh = AuthRefresh(auth.watchUserId());
    addTearDown(refresh.dispose);
    final router = GoRouter(
      initialLocation: location,
      refreshListenable: refresh,
      redirect: (_, state) => mobileRedirect(
        userId: auth.currentUserId,
        location: state.uri.path,
      ),
      routes: [
        for (final route in authRoutes)
          if ((route as GoRoute).path != '/sign-up/id') route,
        GoRoute(path: '/sign-up/id', builder: (_, __) => page('ID step')),
        GoRoute(path: '/explore', builder: (_, __) => page('Explore page')),
        GoRoute(path: '/profile', builder: (_, __) => page('Profile page')),
        GoRoute(
          path: '/profile/change-password',
          builder: (_, __) => const ChangePasswordScreen(),
        ),
        GoRoute(
          path: '/profile/change-email',
          builder: (_, __) => const ChangeEmailScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(auth)],
        child: MaterialApp.router(
          theme: AppTheme.light,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String label, String text) =>
      tester.enterText(find.widgetWithText(TextFormField, label), text);

  Future<void> press(WidgetTester tester, String label) async {
    // A screen title can have the same words as its button.
    final button = find.widgetWithText(PrimaryButton, label);
    await tester.tap(button.evaluate().isEmpty ? find.text(label) : button);
    await tester.pumpAndSettle();
  }

  testWidgets('forgot password: code from the e-mail, then a new password', (
    tester,
  ) async {
    await open(tester, '/login');
    await press(tester, 'Forgot password?');
    await type(tester, 'E-mail', 'mina@example.test');
    await press(tester, 'Send code');

    await type(tester, 'Code from the e-mail', '999999');
    await press(tester, 'Continue');
    expect(find.text(friendlyAuthError(_invalidCode)), findsOneWidget);
    expect(auth.currentUserId, isNull);

    await type(tester, 'Code from the e-mail', FakeIdentityStore.code);
    await press(tester, 'Continue');
    await type(tester, 'New password', 'second-password');
    await type(tester, 'Repeat new password', 'other-password');
    await press(tester, 'Save new password');
    expect(find.text('Passwords do not match.'), findsOneWidget);

    await type(tester, 'Repeat new password', 'second-password');
    await press(tester, 'Save new password');
    expect(find.text('Explore page'), findsOneWidget);
    expect(store.byEmail('mina@example.test')!.password, 'second-password');
  });

  testWidgets('an unknown address gets the same answer as a known one', (
    tester,
  ) async {
    await open(tester, '/forgot-password');
    await type(tester, 'E-mail', 'nobody@example.test');
    await press(tester, 'Send code');
    expect(
      find.textContaining('If nobody@example.test has an account'),
      findsOneWidget,
    );
  });

  testWidgets('sign-up with confirmation asks for the code, then the ID step', (
    tester,
  ) async {
    store.requireEmailConfirmation = true;
    await open(tester, '/sign-up');
    await type(tester, 'Full name', 'Nabin Rai');
    await type(tester, 'E-mail', 'nabin@example.test');
    await type(tester, 'Mobile number', '9841000009');
    await type(tester, 'Password', 'first-password');
    await type(tester, 'Confirm password', 'first-password');
    await press(tester, 'Create account');
    expect(find.textContaining('nabin@example.test'), findsOneWidget);

    await type(tester, 'Code from the e-mail', FakeIdentityStore.code);
    await press(tester, 'Confirm');
    expect(find.text('ID step'), findsOneWidget);
  });

  testWidgets('log in before confirming leads to the code screen', (
    tester,
  ) async {
    store.byEmail('mina@example.test')!.emailConfirmed = false;
    await open(tester, '/login');
    await type(tester, 'E-mail', 'mina@example.test');
    await type(tester, 'Password', 'first-password');
    await press(tester, 'Log in');
    expect(find.text('Confirm your e-mail'), findsOneWidget);
    expect(find.textContaining('mina@example.test'), findsOneWidget);
  });

  testWidgets('change password refuses a wrong current password', (
    tester,
  ) async {
    store.setCurrent('mina');
    await open(tester, '/profile/change-password');
    await type(tester, 'Current password', 'nope');
    await type(tester, 'New password', 'second-password');
    await type(tester, 'Repeat new password', 'second-password');
    await press(tester, 'Save new password');
    expect(find.text('Your current password is not correct.'), findsOneWidget);

    await type(tester, 'Current password', 'first-password');
    await press(tester, 'Save new password');
    expect(find.text('Profile page'), findsOneWidget);
    expect(store.me.password, 'second-password');
  });

  testWidgets('change e-mail needs the codes of both addresses', (
    tester,
  ) async {
    store.setCurrent('mina');
    await open(tester, '/profile/change-email');
    expect(find.textContaining('mina@example.test'), findsOneWidget);
    await type(tester, 'New e-mail', 'mina.new@example.test');
    await type(tester, 'Current password', 'first-password');
    await press(tester, 'Send codes');

    await type(tester, 'Code sent to mina@example.test', '123456');
    await type(tester, 'Code sent to mina.new@example.test', '999999');
    await press(tester, 'Change e-mail');
    expect(store.me.email, 'mina@example.test');
    expect(find.text(friendlyAuthError(_invalidCode)), findsOneWidget);

    // The first code was accepted already and is not asked or sent again.
    await type(tester, 'Code sent to mina.new@example.test', '123456');
    await press(tester, 'Change e-mail');
    expect(store.me.email, 'mina.new@example.test');
    expect(find.text('Profile page'), findsOneWidget);
  });

  test('a code is six to ten digits', () {
    expect(validateCode(' 123456 '), isNull);
    expect(validateCode('12345678'), isNull);
    expect(validateCode('12345'), isNotNull);
    expect(validateCode('12345a'), isNotNull);
    expect(validateCode(''), isNotNull);
  });
}

const _invalidCode = AppException('x', code: 'INVALID_CODE');
