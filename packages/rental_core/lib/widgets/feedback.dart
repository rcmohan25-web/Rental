import 'package:material_ui/material_ui.dart';

import '../theme/brand_colors.dart';

/// One look for every short answer of the app. Full screens use `LoadingView`, `EmptyState` and `ErrorState`;
/// a part of a screen uses [InlineLoading] and [InlineError]; a form says what is wrong with [FormError]; the
/// result of an action is [successMessage] or [failureMessage]. Always an icon and words, never colour alone.

/// Why a form was not sent, right above its button. Screen readers read it out when it appears.
class FormError extends StatelessWidget {
  const FormError(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        container: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 1),
              child: Icon(
                Icons.error_outline,
                size: 20,
                color: BrandColors.danger,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(color: BrandColors.danger),
              ),
            ),
          ],
        ),
      );
}

/// A part of a screen that could not be loaded; the rest stays usable.
class InlineError extends StatelessWidget {
  const InlineError({
    this.message = 'Could not load this part.',
    this.onRetry,
    super.key,
  });

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          FormError(message),
          if (onRetry != null)
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 20),
              label: const Text('Retry'),
            ),
        ],
      );
}

/// A part of a screen that is loading.
class InlineLoading extends StatelessWidget {
  const InlineLoading({this.label = 'Loading', super.key});

  /// Read out, not shown.
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              semanticsLabel: label,
            ),
          ),
        ),
      );
}

/// The bar at the bottom after something worked.
SnackBar successMessage(String text) =>
    _bar(text, Icons.check_circle_outline, const Duration(seconds: 4));

/// The bar at the bottom after something failed. Stays longer: it usually says what to do.
SnackBar failureMessage(String text) =>
    _bar(text, Icons.error_outline, const Duration(seconds: 8));

SnackBar _bar(String text, IconData icon, Duration duration) => SnackBar(
      duration: duration,
      content: Row(
        children: [
          Icon(icon, color: Colors.white, size: 22),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );
