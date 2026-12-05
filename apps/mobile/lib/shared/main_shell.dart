import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import 'app_status.dart';
import 'connectivity.dart';

class _Tab {
  const _Tab(this.label, this.icon, this.path);
  final String label;
  final IconData icon;
  final String path;
}

const List<_Tab> _tabs = [
  _Tab('Explore', Icons.search, '/explore'),
  _Tab('Bookings', Icons.receipt_long_outlined, '/bookings'),
  _Tab('Listings', Icons.inventory_2_outlined, '/listings'),
  _Tab('Profile', Icons.person_outline, '/profile'),
];

/// Bottom navigation for the signed-in app. The bar only shows on the four
/// tab screens, so forms and detail screens get the full height. Build 1.7: floating navy bar. Build 0.7: an offline bar on top
/// while the backend cannot be reached. Build 0.8: "please update" and service notice banners.
class MainShell extends ConsumerWidget {
  const MainShell({required this.location, required this.child, super.key});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final index = _tabs.indexWhere((t) => t.path == location);
    final online = ref.watch(onlineProvider).value ?? true;
    final status = AppStatusBanners.visible(ref);
    return Scaffold(
      // Same tree online and offline (the banner is only added), so the tab keeps its state.
      body: Column(
        children: [
          if (!online) const OfflineBanner(),
          if (online && status) const AppStatusBanners(),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: !online || status,
              child: child,
            ),
          ),
        ],
      ),
      bottomNavigationBar: index == -1
          ? null
          // Build 1.7: the floating navy bar of the approved mockups.
          : FloatingNavBar(
              selectedIndex: index,
              onSelected: (i) => context.go(_tabs[i].path),
              items: [
                for (final t in _tabs)
                  FloatingNavItem(label: t.label, icon: t.icon),
              ],
            ),
    );
  }
}
