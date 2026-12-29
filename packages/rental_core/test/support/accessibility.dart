// The accessibility check that both apps run on every screen (WCAG 2.1 AA). The two test suites import this
// file by its path, because a library in lib/ would bring flutter_test into the apps.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

/// The real letters. The font of Flutter's tests draws squares, which are wider and say nothing about contrast.
Future<void> loadAppFonts() async {
  final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json'))
      as List<dynamic>;
  for (final entry in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(entry['family'] as String);
    for (final font in entry['fonts'] as List<dynamic>) {
      loader.addFont(
        rootBundle.load((font as Map<String, dynamic>)['asset'] as String),
      );
    }
    await loader.load();
  }
}

/// The full path of every screen of [router], with its parameters (`/bookings/:id`).
List<String> screenPaths(GoRouter router) {
  Iterable<String> under(List<RouteBase> routes) sync* {
    for (final route in routes) {
      if (route is GoRoute) yield route.path;
      yield* under(route.routes);
    }
  }

  return under(router.configuration.routes).toList();
}

/// Everything wrong with the screen that is showing: small or unnamed buttons, pale text, content that does not
/// fit. Empty when all is well.
Future<List<String>> accessibilityProblems(
  WidgetTester tester, {
  Size touch = const Size(48, 48),
}) async {
  final problems = <String>[];
  for (final guideline in [
    MinimumTapTargetGuideline(size: touch, link: 'WCAG 2.5.5'),
    labeledTapTargetGuideline,
  ]) {
    final result = await guideline.evaluate(tester);
    if (!result.passed) {
      problems.addAll(_lines(result.reason ?? guideline.description));
    }
  }
  problems.addAll(await contrastProblems(tester));
  return problems..addAll(layoutProblems(tester));
}

/// Content that does not fit, and anything else a screen threw while it was drawn.
List<String> layoutProblems(WidgetTester tester) {
  final problems = <String>[];
  for (Object? e = tester.takeException(); e != null;) {
    problems.add('$e'.split('\n').take(3).join(' '));
    e = tester.takeException();
  }
  return problems;
}

/// The size of the screen and how large the person has set text on their phone.
void showOn(WidgetTester tester, Size size, {double textScale = 1}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// One line for each control or text, without the coordinates of its picture.
Iterable<String> _lines(String reason) => reason
    .split(RegExp(r'(?=SemanticsNode#)'))
    .map((p) => p.replaceAll(RegExp(r'\s+'), ' ').trim())
    .where((p) => p.isNotEmpty);

/// Pale text (under 4.5 to 1; large text and icons 3 to 1). The colour of the letters comes from the text itself
/// and the background from a picture of the screen: Flutter's own `textContrastGuideline` guesses both from the
/// picture and is wrong for thin letters, for two colours in one line and for badges.
Future<List<String>> contrastProblems(WidgetTester tester) async {
  final view = tester.binding.renderViews.first;
  final layer = view.debugLayer! as OffsetLayer;
  late final ByteData pixels;
  late final int width;
  late final int height;
  await tester.runAsync(() async {
    final image = await layer.toImage(view.paintBounds);
    pixels = (await image.toByteData())!;
    width = image.width;
    height = image.height;
    image.dispose();
  });
  // Text that is just passing under a floating button or bar is read after scrolling.
  final floating = <(Widget, Rect)>[
    for (final scaffold in tester.widgetList<Scaffold>(find.byType(Scaffold)))
      for (final widget in [
        scaffold.floatingActionButton,
        scaffold.bottomNavigationBar,
      ])
        if (widget != null && find.byWidget(widget).evaluate().isNotEmpty)
          (widget, tester.getRect(find.byWidget(widget).first)),
  ];
  // Behind a dialog everything is dimmed, and nobody reads it now.
  final dialog = find.byType(Dialog);
  final all = find.byType(RichText);
  final texts = dialog.evaluate().isEmpty
      ? all
      : find.descendant(of: dialog.last, matching: all);
  final problems = <String>{};
  for (final element in texts.evaluate()) {
    final text = element.renderObject! as RenderParagraph;
    if (text.size.isEmpty || _switchedOff(element)) continue;
    final area = MatrixUtils.transformRect(
      text.getTransformTo(null),
      Offset.zero & text.size,
    ).intersect(Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()));
    if (area.width < 1 || area.height < 1) continue;
    if (floating.any((f) => f.$2.overlaps(area) && !_within(element, f.$1))) {
      continue;
    }
    text.text.visitChildren((span) {
      final style = span.style;
      final color = style?.color;
      if (span is! TextSpan ||
          (span.text ?? '').trim().isEmpty ||
          style == null ||
          color == null) {
        return true;
      }
      final back = _background(pixels, width, area, color);
      if (back == null) return true;
      final ratio = contrast(Color.alphaBlend(color, back), back);
      final icon = (style.fontFamily ?? '').contains('Icons');
      final bold = (style.fontWeight ?? FontWeight.w400).value >= 700;
      final size = style.fontSize ?? 14;
      final needed = icon || size >= 24 || (bold && size >= 18.66) ? 3 : 4.5;
      if (ratio < needed) {
        final what = icon
            ? 'icon ${span.text!.runes.first.toRadixString(16)}'
            : '"${span.text}"';
        problems.add(
          '$what: ${ratio.toStringAsFixed(2)} to 1, needs $needed '
          '(${_hex(color)} on ${_hex(back)})',
        );
      }
      return true;
    });
  }
  return problems.toList();
}

bool _within(Element element, Widget widget) {
  var found = false;
  element.visitAncestorElements((parent) {
    found = identical(parent.widget, widget);
    return !found;
  });
  return found;
}

/// WCAG contrast of two opaque colours.
double contrast(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return ((x > y ? x : y) + 0.05) / ((x > y ? y : x) + 0.05);
}

/// A control that cannot be used now may be pale (WCAG 1.4.3).
bool _switchedOff(Element element) {
  var off = false;
  element.visitAncestorElements((parent) {
    final widget = parent.widget;
    off = switch (widget) {
      ButtonStyleButton() => !widget.enabled,
      IconButton() => widget.onPressed == null,
      RawChip() => !widget.isEnabled,
      ListTile() => !widget.enabled,
      InputDecorator() => !widget.decoration.enabled,
      _ => false,
    };
    return !off && widget is! Scaffold;
  });
  return off;
}

/// The most frequent colour of [area] that is not the colour of the letters.
Color? _background(ByteData pixels, int width, Rect area, Color letters) {
  final counts = <int, int>{};
  for (var y = area.top.floor(); y < area.bottom.floor(); y++) {
    for (var x = area.left.floor(); x < area.right.floor(); x++) {
      final rgba = pixels.getUint32((y * width + x) * 4);
      counts.update(rgba, (n) => n + 1, ifAbsent: () => 1);
    }
  }
  counts.remove((letters.toARGB32() << 8 & 0xFFFFFF00) | 0xFF);
  if (counts.isEmpty) return null;
  final rgba = counts.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
  return Color(0xFF000000 | rgba >> 8);
}

String _hex(Color c) => '#${c.toARGB32().toRadixString(16)}';
