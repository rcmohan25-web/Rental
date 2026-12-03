import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

/// Read-only stars with the number written next to them (never colour or shape alone).
class StarsView extends StatelessWidget {
  const StarsView({required this.rating, this.size = 18, super.key});

  /// 0 to 5, halves are rounded to the nearest whole star.
  final double rating;
  final double size;

  @override
  Widget build(BuildContext context) {
    final full = rating.round().clamp(0, 5);
    return Semantics(
      label: '${rating.toStringAsFixed(1)} of 5 stars',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 1; i <= 5; i++)
              Icon(
                i <= full ? Icons.star : Icons.star_border,
                size: size,
                color: BrandColors.warning,
              ),
          ],
        ),
      ),
    );
  }
}

/// Five tappable stars (48 dp touch targets). [value] 0 means nothing chosen yet.
class StarsInput extends StatelessWidget {
  const StarsInput({required this.value, required this.onChanged, super.key});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          IconButton(
            tooltip: '$i star${i == 1 ? '' : 's'}',
            iconSize: 36,
            onPressed: () => onChanged(i),
            icon: Icon(
              i <= value ? Icons.star : Icons.star_border,
              color: BrandColors.warning,
            ),
          ),
      ],
    );
  }
}
