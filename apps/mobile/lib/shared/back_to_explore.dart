import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// For screens that can be the first one of the app (a link, a push notification): with nothing to go
/// back to, the phone's back button leads to Explore instead of closing the app. Use together with
/// [backToExploreButton] in the app bar.
class BackToExplore extends StatelessWidget {
  const BackToExplore({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: ModalRoute.canPopOf(context) ?? true,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go('/explore');
      },
      child: child,
    );
  }
}

/// The `leading` of an app bar. Null when there is a screen to go back to: then the app bar shows its own
/// back button.
Widget? backToExploreButton(BuildContext context) {
  if (ModalRoute.canPopOf(context) ?? true) return null;
  return IconButton(
    tooltip: 'Back to Explore',
    icon: const BackButtonIcon(),
    onPressed: () => context.go('/explore'),
  );
}
