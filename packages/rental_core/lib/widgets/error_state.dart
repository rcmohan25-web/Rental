import 'package:material_ui/material_ui.dart';

import '../theme/brand_colors.dart';
import 'empty_state.dart';
import 'primary_button.dart';

/// Shown when loading fails. Offers a retry. Screen readers read it out when it appears.
class ErrorState extends StatelessWidget {
  const ErrorState({
    this.title = 'This could not be loaded',
    this.message = 'Something went wrong. Please try again.',
    this.onRetry,
    super.key,
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        container: true,
        child: StateLayout(
          icon: Icons.error_outline,
          iconColor: BrandColors.danger,
          title: title,
          message: message,
          action: onRetry == null
              ? null
              : SecondaryButton(
                  label: 'Retry',
                  icon: Icons.refresh,
                  onPressed: onRetry,
                ),
        ),
      );
}
