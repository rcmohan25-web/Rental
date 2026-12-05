// Build 1.7 (UI refresh): theme tokens and the shared widgets of the approved mockups.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

void main() {
  test('the refreshed theme keeps the brand and uses Plus Jakarta Sans', () {
    final theme = AppTheme.light;
    expect(theme.colorScheme.primary, BrandColors.navy);
    expect(theme.colorScheme.secondary, BrandColors.hotPink);
    expect(theme.textTheme.bodyMedium?.fontFamily, contains('PlusJakartaSans'));
    expect(AppTheme.headerGradient.colors.first, BrandColors.navy);
    // Pink buttons keep white bold labels of 16 sp or more.
    final style = theme.elevatedButtonTheme.style!;
    expect(style.textStyle!.resolve({})!.fontSize, greaterThanOrEqualTo(16));
    expect(style.textStyle!.resolve({})!.fontWeight, FontWeight.w700);
  });

  testWidgets('the floating bar shows every label and reports taps', (
    tester,
  ) async {
    var tapped = -1;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          bottomNavigationBar: FloatingNavBar(
            selectedIndex: 0,
            onSelected: (i) => tapped = i,
            items: const [
              FloatingNavItem(label: 'Explore', icon: Icons.search),
              FloatingNavItem(label: 'Bookings', icon: Icons.receipt_long),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Explore'), findsOneWidget);
    expect(find.text('Bookings'), findsOneWidget);
    await tester.tap(find.text('Bookings'));
    expect(tapped, 1);
  });

  testWidgets('gradient header, soft card and the bottom form panel', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: BottomFormPanel(
            top: GradientHeader(title: 'Explore', subtitle: 'Near you'),
            form: SoftCard(child: Text('Form')),
          ),
        ),
      ),
    );
    expect(find.text('Explore'), findsOneWidget);
    expect(find.text('Near you'), findsOneWidget);
    expect(find.text('Form'), findsOneWidget);
    // The form panel sits at the bottom of the screen.
    final form = tester.getBottomLeft(find.text('Form'));
    expect(
      form.dy,
      greaterThan(
        tester.view.physicalSize.height / tester.view.devicePixelRatio / 2,
      ),
    );
  });
}
