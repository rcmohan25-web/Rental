import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

/// Brand area above the bottom form panel on Log in and Create account (Build 1.7, decision 12): back button,
/// the drawn R, a title and a line under it, white on the navy gradient.
class AuthBrandTop extends StatelessWidget {
  const AuthBrandTop({
    required this.title,
    required this.subtitle,
    required this.onBack,
    super.key,
  });

  final String title;
  final String subtitle;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IconButton(
          tooltip: 'Back',
          onPressed: onBack,
          icon: const Icon(Icons.arrow_back, color: Colors.white),
        ),
        const SizedBox(height: 24),
        const RentalMark(size: 56, semanticLabel: null),
        const SizedBox(height: 16),
        Semantics(
          header: true,
          child: Text(
            title,
            style: const TextStyle(
              fontFamily: AppTheme.fontFamily,
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: const TextStyle(
            fontFamily: AppTheme.fontFamily,
            color: Colors.white70,
            fontSize: 15,
          ),
        ),
      ],
    );
  }
}
