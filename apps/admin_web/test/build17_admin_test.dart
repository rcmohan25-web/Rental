import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_admin/features/agreements/presentation/agreements_screen.dart';
import 'package:rental_admin/features/shell/application/admin_providers.dart';
import 'package:rental_admin/features/shell/presentation/admin_login_screen.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

/// Build 1.7 on the admin side: the agreements page and the new login (no photo).
void main() {
  testWidgets('agreements: a bad id is refused with a hint', (tester) async {
    tester.view.physicalSize = const Size(2000, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminAgreementRepositoryProvider.overrideWithValue(
            FakeAgreementRepository(store: FakeBookingStore()),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: AgreementsScreen()),
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField).first, 'not-an-id');
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(
      find.text('Paste a booking id (from Orders or Settlement).'),
      findsOneWidget,
    );
  });

  testWidgets('the wide login has no photo and keeps the sign-in form', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          home: const AdminLoginScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsNothing);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text(AppConstants.adminTitle), findsWidgets);
  });
}
