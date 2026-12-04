import 'dart:ui' show PathMetric;

import 'package:material_ui/material_ui.dart';

import '../theme/brand_colors.dart';

/// The Rental "R" mark, drawn from the same geometry as the brand file
/// `docs/brand/source/rental_mark_on_light.svg` (512 x 512 box, 56 px round strokes):
/// stem `M171 128V384`, bowl `M171 128H251A76 76 0 0 1 251 280H171`, pink leg `M241 290L341 384`.
///
/// [progress] from 0 to 1 draws it on stroke by stroke (stem, bowl, then the leg), which is the
/// motion of the splash screen; 1 (the default) is the finished mark. Owner: Mohan (Build 0.8).
class RentalMark extends StatelessWidget {
  const RentalMark({
    this.size = 96,
    this.progress = 1,
    this.color = Colors.white,
    this.accent = BrandColors.hotPink,
    this.semanticLabel = 'Rental',
    super.key,
  });

  final double size;
  final double progress;

  /// Stem and bowl. White on navy, navy on light backgrounds.
  final Color color;

  /// The leg (brand hot pink).
  final Color accent;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final mark = CustomPaint(
      size: Size.square(size),
      painter: RentalMarkPainter(
        progress: progress,
        color: color,
        accent: accent,
      ),
    );
    return semanticLabel == null
        ? ExcludeSemantics(child: mark)
        : Semantics(label: semanticLabel, image: true, child: mark);
  }
}

/// Paints the mark into any square. See [RentalMark].
class RentalMarkPainter extends CustomPainter {
  RentalMarkPainter({
    required this.progress,
    required this.color,
    required this.accent,
  });

  final double progress;
  final Color color;
  final Color accent;

  static final Path _stem = Path()
    ..moveTo(171, 128)
    ..lineTo(171, 384);

  static final Path _bowl = Path()
    ..moveTo(171, 128)
    ..lineTo(251, 128)
    ..arcToPoint(
      const Offset(251, 280),
      radius: const Radius.circular(76),
    )
    ..lineTo(171, 280);

  static final Path _leg = Path()
    ..moveTo(241, 290)
    ..lineTo(341, 384);

  /// Part of [path] from its start to [t] (0 to 1) of its length.
  static Path _partial(Path path, double t) {
    final out = Path();
    if (t <= 0) return out;
    for (final PathMetric m in path.computeMetrics()) {
      out.addPath(m.extractPath(0, m.length * t.clamp(0.0, 1.0)), Offset.zero);
    }
    return out;
  }

  /// Local progress of one stroke that runs from [start] to [end] of the whole animation.
  static double _phase(double p, double start, double end) =>
      ((p - start) / (end - start)).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 512;
    canvas
      ..save()
      ..translate(
        (size.width - 512 * scale) / 2,
        (size.height - 512 * scale) / 2,
      )
      ..scale(scale);
    Paint stroke(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 56
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    final p = progress.clamp(0.0, 1.0);
    final main = stroke(color);
    if (p >= 1) {
      canvas
        ..drawPath(_stem, main)
        ..drawPath(_bowl, main)
        ..drawPath(_leg, stroke(accent));
    } else {
      canvas
        ..drawPath(_partial(_stem, _phase(p, 0, 0.35)), main)
        ..drawPath(_partial(_bowl, _phase(p, 0.25, 0.72)), main)
        ..drawPath(_partial(_leg, _phase(p, 0.68, 1)), stroke(accent));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(RentalMarkPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.accent != accent;
}
