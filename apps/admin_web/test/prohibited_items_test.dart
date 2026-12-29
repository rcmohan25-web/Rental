import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_admin/features/prohibited_items/presentation/prohibited_items_screen.dart';
import 'package:rental_admin/features/shell/application/admin_providers.dart';
import 'package:rental_data/rental_data.dart';

void main() {
  testWidgets('an admin switches a group on and adds one', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final repo = FakeProhibitedItemsRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminProhibitedItemsRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(
          home: Scaffold(body: AdminProhibitedItemsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Draft list'), findsOneWidget);

    expect(repo.current.match('Drone'), isNull);
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(repo.current.match('Drone')?.item.name, 'Drones');

    await tester.tap(find.text('Add group'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      find.text('A name and at least one word are needed.'),
      findsOneWidget,
    );
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Boats');
    await tester.enterText(
      find.widgetWithText(TextField, 'Words that stop a title'),
      'Boat, rowing boats',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Boats'), findsOneWidget);
    expect(repo.current.match('Rowing boats')?.item.name, 'Boats');
  });
}
