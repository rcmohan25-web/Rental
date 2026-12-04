import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../../../shared/brand_assets.dart';

/// Landing screen for signed-out users (Build 0.8, the brand landing design): the navy brand background with
/// the floating items, and a light sheet with the promise, Create account, Log in and "How Rental works".
/// The sheet slides up once when the screen opens.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: BrandColors.navy,
      body: Stack(
        children: [
          const Positioned.fill(
            child: Image(
              image: AssetImage(BrandAssets.landingBackground),
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              semanticLabel: 'Rental: cameras, tents, tools, bicycles and '
                  'instruments to rent',
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 1, end: 0),
              duration: const Duration(milliseconds: 450),
              curve: Curves.easeOutCubic,
              builder: (context, t, child) => FractionalTranslation(
                translation: Offset(0, 0.25 * t),
                child: Opacity(opacity: 1 - t, child: child),
              ),
              child: Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: BrandColors.background,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
                ),
                child: SafeArea(
                  top: false,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Borrow what you need.',
                          textAlign: TextAlign.center,
                          style: text.headlineSmall?.copyWith(
                            color: BrandColors.navy,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Lend what you don’t.',
                          textAlign: TextAlign.center,
                          style: text.headlineSmall?.copyWith(
                            color: BrandColors.hotPink,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Rent items from people nearby in Kathmandu, Lalitpur '
                          'and Bhaktapur, or earn by lending what you already own.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            color: BrandColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 20),
                        PrimaryButton(
                          label: 'Create account',
                          onPressed: () => context.go('/sign-up'),
                        ),
                        const SizedBox(height: 12),
                        SecondaryButton(
                          label: 'Log in',
                          onPressed: () => context.go('/login'),
                        ),
                        TextButton(
                          onPressed: () => context.push('/onboarding'),
                          child: const Text('How Rental works'),
                        ),
                        const Text(
                          'Run by ${AppConstants.companyName}. '
                          '${HonestyTexts.manualPayment}.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: BrandColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
