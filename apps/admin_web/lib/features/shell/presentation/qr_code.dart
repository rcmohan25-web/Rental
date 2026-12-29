import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';
import 'package:rental_core/rental_core.dart';

/// Draws [data] as a QR code. Drawn here, in the browser: a key for an
/// authenticator app must never go to a QR web service.
class QrCodeView extends StatelessWidget {
  const QrCodeView({
    required this.data,
    required this.semanticLabel,
    this.size = 200,
    super.key,
  });

  final String data;
  final String semanticLabel;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        label: semanticLabel,
        image: true,
        child: CustomPaint(
          size: Size.square(size),
          painter: _QrPainter(data),
        ),
      );
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.data)
      : _image = QrImage(
          QrCode.fromData(
            data: data,
            errorCorrectLevel: QrErrorCorrectLevel.M,
          ),
        );

  final String data;
  final QrImage _image;

  /// Empty modules a scanner needs around the code.
  static const int _margin = 4;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final count = _image.moduleCount;
    final side = size.width / (count + 2 * _margin);
    final dark = Paint()
      ..color = BrandColors.navy
      ..isAntiAlias = false;
    for (var row = 0; row < count; row++) {
      for (var col = 0; col < count; col++) {
        if (!_image.isDark(row, col)) continue;
        canvas.drawRect(
          Rect.fromLTWH(
            (col + _margin) * side,
            (row + _margin) * side,
            side,
            side,
          ),
          dark,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.data != data;
}
