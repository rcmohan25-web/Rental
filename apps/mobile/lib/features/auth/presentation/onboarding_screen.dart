import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../../../shared/brand_assets.dart';

class _Page {
  const _Page(this.image, this.title, this.body);
  final String image;
  final String title;
  final String body;
}

/// "How Rental works" (Build 0.8): three pages with the brand onboarding illustrations, opened from the welcome
/// screen. Swipe or Next; Skip goes back; the last page leads to Create account. The texts follow
/// docs/honesty-rules.md (manual payment and manual ID checks are named as such).
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  static const List<_Page> _pages = [
    _Page(
      BrandAssets.onboardingFind,
      'Find it nearby',
      'Cameras, tents, tools, instruments and more from people in Kathmandu, '
          'Lalitpur and Bhaktapur. See the daily price and the refundable deposit '
          'before you ask.',
    ),
    _Page(
      BrandAssets.onboardingBookAndPay,
      'Book, then pay Sapati',
      'Pick your dates and send a request. When the owner accepts, pay Sapati by '
          'eSewa, Khalti or bank and upload the receipt. A Sapati admin checks every '
          'payment by hand.',
    ),
    _Page(
      BrandAssets.onboardingSafeHandover,
      'Hand over with a code',
      'Everyone’s ID is checked by Sapati. At pickup the owner checks your ID and '
          'types your six-digit code. Return on time and your deposit comes back.',
    ),
  ];

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pager = PageController();
  int _index = 0;

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/welcome');
    }
  }

  void _next() {
    if (_index == OnboardingScreen._pages.length - 1) {
      context.go('/sign-up');
      return;
    }
    _pager.nextPage(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = OnboardingScreen._pages;
    final last = _index == pages.length - 1;
    return Scaffold(
      backgroundColor: BrandColors.surface,
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: _close, child: const Text('Skip')),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pager,
                itemCount: pages.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (context, i) => _PageView(page: pages[i]),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < pages.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == _index ? 24 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _index
                          ? BrandColors.hotPink
                          : BrandColors.border,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
              child: PrimaryButton(
                label: last ? 'Create account' : 'Next',
                onPressed: _next,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PageView extends StatelessWidget {
  const _PageView({required this.page});

  final _Page page;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          children: [
            SizedBox(
              height: (box.maxHeight * 0.62).clamp(180.0, 420.0),
              child: Image.asset(page.image, fit: BoxFit.contain),
            ),
            const SizedBox(height: 12),
            Text(
              page.title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: BrandColors.navy,
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 10),
            Text(
              page.body,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                height: 1.4,
                color: BrandColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
