import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:rental_core/rental_core.dart';

import '../../../config/app_env.dart';
import '../../../config/brand_assets.dart';

class _Destination {
  const _Destination(this.label, this.icon, this.path);
  final String label;
  final IconData icon;
  final String path;
}

const List<_Destination> _destinations = [
  _Destination('Overview', Icons.dashboard_outlined, '/'),
  _Destination('Users', Icons.people_outline, '/users'),
  _Destination('ID verification queue', Icons.badge_outlined, '/kyc'),
  _Destination('Orders', Icons.receipt_long_outlined, '/orders'),
  _Destination('Rental agreements', Icons.description, '/agreements'),
  _Destination('Payment verification', Icons.payments_outlined, '/payments'),
  _Destination(
    'eSewa payments (test)',
    Icons.account_balance_wallet,
    '/payments/esewa',
  ),
  _Destination(
    'Settlement and ledger',
    Icons.account_balance_wallet_outlined,
    '/settlement',
  ),
  _Destination('Disputes', Icons.gavel_outlined, '/disputes'),
  _Destination('Complaints', Icons.feedback_outlined, '/complaints'),
  _Destination('Reports', Icons.flag_outlined, '/reports'),
  _Destination('Moderation', Icons.shield_outlined, '/moderation'),
  _Destination('Prohibited items', Icons.block, '/prohibited-items'),
  _Destination('Terms manager', Icons.description_outlined, '/terms'),
  _Destination('Marketplace Settings', Icons.storefront, '/marketplace'),
  _Destination('Platform settings', Icons.tune, '/settings'),
  _Destination('Analytics', Icons.bar_chart, '/analytics'),
  _Destination('Audit log', Icons.history, '/audit-log'),
  _Destination('Release checks', Icons.rocket_launch_outlined, '/release'),
];

/// Side navigation for the admin panel (a drawer on narrow screens).
class AdminSideNav extends StatelessWidget {
  const AdminSideNav({required this.location, super.key});

  /// Current route path, used to highlight the selected entry.
  final String location;

  bool _selected(String path) {
    if (path == '/') return location == '/';
    if (!location.startsWith(path)) return false;
    // /payments/esewa has its own entry, so /payments is not also highlighted.
    return !_destinations.any(
      (d) =>
          d.path != path &&
          d.path.startsWith(path) &&
          location.startsWith(d.path),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: BrandColors.surface,
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          // The brand logo; "Admin" says which app this is.
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 8, 16, 12),
            child: Row(
              children: [
                Image(
                  image: AssetImage(AdminBrandAssets.logoHorizontal),
                  height: 44,
                  semanticLabel: AppConstants.appName,
                ),
                SizedBox(width: 4),
                Flexible(
                  child: Text(
                    'Admin',
                    softWrap: false,
                    overflow: TextOverflow.fade,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: BrandColors.pinkStrong,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Rounded pill on the selected entry (pink tint, navy bold text).
          for (final d in _destinations)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              child: ListTile(
                dense: true,
                leading: Icon(d.icon),
                title: Text(
                  d.label,
                  style: TextStyle(
                    fontWeight:
                        _selected(d.path) ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                selected: _selected(d.path),
                selectedColor: BrandColors.navy,
                selectedTileColor: BrandColors.pinkTint,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radius),
                ),
                onTap: () {
                  Scaffold.maybeOf(context)?.closeDrawer();
                  context.go(d.path);
                },
              ),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'Version ${AppEnv.appVersion}',
              style: TextStyle(fontSize: 12, color: BrandColors.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}
