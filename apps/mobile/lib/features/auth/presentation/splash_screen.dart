import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../application/auth_providers.dart';

/// Animated brand splash (Build 0.8, the brand files in `docs/brand/source/`). A 1.7 second motion graphic,
/// drawn in code so it is sharp on every screen and adds nothing to the APK size:
///
/// 1. a soft halo opens behind the mark,
/// 2. the "R" draws itself on (stem, bowl, then the pink leg),
/// 3. "Rental" rises in, 4. "from Sapati" fades in at the bottom.
///
/// It starts from the same picture as the native Android launch screen (navy with the white R), so the handover
/// from Android to Flutter is invisible. When the phone asks for reduced motion the finished frame is shown at
/// once. Afterwards: signed-in users go to Explore, others to the welcome screen.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  /// Length of the motion. The widget test pumps two seconds, so keep it under that.
  static const Duration duration = Duration(milliseconds: 1700);

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: SplashScreen.duration,
  )..addStatusListener(_onStatus);

  bool _left = false;

  late final Animation<double> _halo = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 0.45, curve: Curves.easeOutCubic),
  );
  late final Animation<double> _draw = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.08, 0.72, curve: Curves.easeInOutCubic),
  );
  late final Animation<double> _word = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.55, 0.85, curve: Curves.easeOutCubic),
  );
  late final Animation<double> _footer = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.72, 1, curve: Curves.easeOut),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isAnimating || _controller.isCompleted) return;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      // Reduced motion: the finished frame, a short pause, then on.
      _controller.value = 1;
      Future<void>.delayed(const Duration(milliseconds: 600), _leave);
    } else {
      _controller.forward();
    }
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) _leave();
  }

  void _leave() {
    if (!mounted || _left) return;
    _left = true;
    final signedIn = ref.read(authRepositoryProvider).currentUserId != null;
    context.go(signedIn ? '/explore' : '/welcome');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shortest = MediaQuery.sizeOf(context).shortestSide;
    final markSize = (shortest * 0.30).clamp(96.0, 180.0);
    return Scaffold(
      backgroundColor: BrandColors.navy,
      body: DecoratedBox(
        // Same radial light as the brand splash preview (docs/brand/source/splash_screen_1440x3120_preview.png).
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            radius: 0.9,
            colors: [Color(0xFF1B2B5E), BrandColors.navy],
          ),
        ),
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => Stack(
            children: [
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox.square(
                      dimension: markSize * 2.2,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Transform.scale(
                            scale: 0.6 + 0.4 * _halo.value,
                            child: Container(
                              width: markSize * 2.2,
                              height: markSize * 2.2,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white
                                    .withValues(alpha: 0.07 * _halo.value),
                              ),
                            ),
                          ),
                          RentalMark(
                            size: markSize * 1.25,
                            progress: _draw.value,
                            semanticLabel: null,
                          ),
                        ],
                      ),
                    ),
                    Opacity(
                      opacity: _word.value,
                      child: Transform.translate(
                        offset: Offset(0, 24 * (1 - _word.value)),
                        child: const Text(
                          AppConstants.appName,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 44,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 32),
                    child: Opacity(
                      opacity: _footer.value,
                      child: const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'from',
                            style: TextStyle(
                              color: Color(0xFFAEB8DA),
                              fontSize: 14,
                              letterSpacing: 1.5,
                            ),
                          ),
                          Text(
                            AppConstants.companyName,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
