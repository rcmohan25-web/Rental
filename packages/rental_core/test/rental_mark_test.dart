import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

/// Build 0.8: the brand mark drawn in code (splash motion).
void main() {
  testWidgets('draws at any progress and is labelled for screen readers', (
    tester,
  ) async {
    for (final p in [0.0, 0.3, 0.7, 1.0]) {
      await tester.pumpWidget(
        MaterialApp(home: Center(child: RentalMark(size: 120, progress: p))),
      );
      expect(tester.takeException(), isNull);
    }
    expect(find.bySemanticsLabel('Rental'), findsOneWidget);
  });

  test('repaints only when something changed', () {
    RentalMarkPainter painter(double p) => RentalMarkPainter(
          progress: p,
          color: Colors.white,
          accent: BrandColors.hotPink,
        );
    expect(painter(0.5).shouldRepaint(painter(0.5)), isFalse);
    expect(painter(0.5).shouldRepaint(painter(0.6)), isTrue);
  });
}
