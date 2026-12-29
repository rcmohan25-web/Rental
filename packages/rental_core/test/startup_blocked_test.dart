import 'package:flutter_test/flutter_test.dart';
import 'package:rental_core/rental_core.dart';

void main() {
  testWidgets('says that the build cannot be used and shows the reason code', (
    tester,
  ) async {
    await tester.pumpWidget(
      const StartupBlockedApp(
        title: 'Rental',
        problem: BackendKeysProblem.missing,
      ),
    );
    expect(find.text('Rental cannot start'), findsOneWidget);
    expect(find.textContaining('BACKEND_KEYS_MISSING'), findsOneWidget);
  });
}
