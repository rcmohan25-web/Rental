import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import 'support/accessibility.dart';

void main() {
  test('the colours that carry text or meaning are strong enough', () {
    const pages = [BrandColors.surface, BrandColors.background];
    for (final page in pages) {
      for (final text in [
        BrandColors.navy,
        BrandColors.pinkStrong,
        BrandColors.textPrimary,
        BrandColors.textMuted,
        BrandColors.success,
        BrandColors.warning,
        BrandColors.danger,
      ]) {
        expect(
          contrast(text, page),
          greaterThanOrEqualTo(4.5),
          reason: '$text',
        );
      }
      expect(contrast(BrandColors.inputBorder, page), greaterThan(3));
    }
    expect(contrast(Colors.white, BrandColors.pinkStrong), greaterThan(4.5));
    // Why the brand pink never carries text.
    expect(contrast(Colors.white, BrandColors.hotPink), lessThan(4.5));
  });

  Future<List<String>> check(WidgetTester tester, Widget child) async {
    showOn(tester, const Size(360, 700));
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: Scaffold(body: child)),
    );
    final problems = await accessibilityProblems(tester);
    semantics.dispose();
    return problems;
  }

  testWidgets('the check itself finds what is wrong', (tester) async {
    expect(
      await check(
        tester,
        const Center(child: Text('Pale', style: TextStyle(color: Colors.grey))),
      ),
      contains(contains('"Pale"')),
    );
    expect(
      await check(
        tester,
        Center(
          child: GestureDetector(
            onTap: () {},
            child: Container(width: 20, height: 20, color: BrandColors.navy),
          ),
        ),
      ),
      allOf(
        contains(contains('tap target')),
        contains(contains('semantic label')),
      ),
    );
    expect(
      await check(
        tester,
        const Row(children: [SizedBox(width: 400, height: 9)]),
      ),
      contains(contains('overflowed')),
    );
    expect(await check(tester, const Text('Fine')), isEmpty);
  });

  testWidgets('buttons of the theme can stand in a row', (tester) async {
    expect(
      await check(
        tester,
        Row(
          children: [
            FilledButton(onPressed: () {}, child: const Text('One')),
            OutlinedButton(onPressed: () {}, child: const Text('Two')),
            ElevatedButton(onPressed: () {}, child: const Text('Three')),
          ],
        ),
      ),
      isEmpty,
    );
  });

  testWidgets('a password can be shown', (tester) async {
    await check(
      tester,
      AppTextField(
        label: 'Password',
        controller: TextEditingController(text: 'secret'),
        obscureText: true,
      ),
    );
    bool hidden() =>
        tester.widget<EditableText>(find.byType(EditableText)).obscureText;
    expect(hidden(), isTrue);
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(hidden(), isFalse);
    await tester.tap(find.byTooltip('Hide password'));
    await tester.pump();
    expect(hidden(), isTrue);
  });

  test('the apps use the shared states and colours', () {
    final own = {
      // A message with a button.
      'push_controller.dart': 'SnackBar(',
      // The brand pink beside the logo, on navy and without text.
      'admin_sign_in_frame.dart': 'hotPink',
    };
    final found = <String>[];
    for (final app in ['mobile', 'admin_web']) {
      for (final file in Directory('../../apps/$app/lib')
          .listSync(recursive: true)
          .whereType<File>()) {
        final name = file.uri.pathSegments.last;
        if (!name.endsWith('.dart')) continue;
        final code = file.readAsStringSync();
        for (final word in [
          'SnackBar(',
          'CircularProgressIndicator',
          'hotPink',
        ]) {
          final uses =
              RegExp('(?<![A-Za-z])${RegExp.escape(word)}').hasMatch(code);
          if (uses && own[name] != word) found.add('$name: $word');
        }
      }
    }
    expect(found, isEmpty);
  });
}
