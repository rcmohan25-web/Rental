import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

/// The card and background of the pages before the panel: sign-in and the
/// second step. Wide screens: a navy gradient panel with the drawn R on the left.
class AdminSignInFrame extends StatelessWidget {
  const AdminSignInFrame({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final form = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 400),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Align(
                alignment: Alignment.centerLeft,
                child: RentalMark(
                  size: 44,
                  color: BrandColors.navy,
                  semanticLabel: null,
                ),
              ),
              const SizedBox(height: 12),
              child,
            ],
          ),
        ),
      ),
    );
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, box) {
          if (box.maxWidth < 900) {
            return DecoratedBox(
              decoration: const BoxDecoration(
                gradient: AppTheme.headerGradient,
              ),
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: form,
                ),
              ),
            );
          }
          return Row(
            children: [
              const Expanded(flex: 6, child: _BrandPanel()),
              Expanded(
                flex: 5,
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(32),
                    child: form,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Left half of the wide login page: gradient, the R and what the panel is for (no photo).
class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    const white = TextStyle(
      fontFamily: AppTheme.fontFamily,
      color: Colors.white,
    );
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: AppTheme.headerGradient),
      child: Padding(
        padding: const EdgeInsets.all(56),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const RentalMark(size: 72, semanticLabel: null),
            const SizedBox(height: 28),
            Text(
              AppConstants.adminTitle,
              style: white.copyWith(fontSize: 36, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Text(
              'Verify IDs, orders and payments, settle returns and keep the '
              'platform healthy, in one place.',
              style: white.copyWith(fontSize: 17, color: Colors.white70),
            ),
            const SizedBox(height: 32),
            for (final line in const [
              'ID checks and order approval',
              'Payments, eSewa (test mode) and settlement',
              'Disputes, reports and moderation',
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    const Icon(
                      Icons.check_circle,
                      color: BrandColors.hotPink,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Text(line, style: white.copyWith(fontSize: 15)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
