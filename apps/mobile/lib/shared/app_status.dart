import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../config/app_env.dart';

/// App status (minimum version and Sapati's service notice). Owner: Mohan (Build 0.8).
final appStatusRepositoryProvider = Provider<AppStatusRepository>(
  (ref) => RentalBackend.appStatus(),
);

/// Read once per app start (and again when invalidated, for example from About). A failure counts as
/// "nothing to show": the status never blocks the app.
final appStatusProvider = FutureProvider<AppStatus>((ref) async {
  try {
    return await ref.watch(appStatusRepositoryProvider).status();
  } on Object {
    return AppStatus.none;
  }
});

/// The version this build reports (also recorded with every terms tick).
final currentAppVersionProvider = Provider<String>((ref) => AppEnv.appVersion);

/// Banners shown on top of the tab screens: "please update" when this build is older than the minimum
/// version, and the service notice. Nothing while loading or when there is nothing to say.
class AppStatusBanners extends ConsumerWidget {
  const AppStatusBanners({super.key});

  /// True when [AppStatusBanners] would show something (the shell uses it to handle the top padding).
  static bool visible(WidgetRef ref) {
    final status = ref.watch(appStatusProvider).value ?? AppStatus.none;
    return status.serviceNotice != null ||
        status.needsUpdate(ref.watch(currentAppVersionProvider));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(appStatusProvider).value ?? AppStatus.none;
    final version = ref.watch(currentAppVersionProvider);
    final update = status.needsUpdate(version);
    final notice = status.serviceNotice;
    if (!update && notice == null) return const SizedBox.shrink();
    return SafeArea(
      bottom: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (update)
            _Bar(
              key: const Key('update-banner'),
              color: BrandColors.danger,
              icon: Icons.system_update,
              text:
                  'This version ($version) is no longer supported. Please install '
                  'Rental ${status.minAppVersion} or newer from ${AppConstants.companyName}.',
            ),
          if (notice != null)
            _Bar(
              key: const Key('service-notice'),
              color: BrandColors.info,
              icon: Icons.campaign_outlined,
              text: notice,
            ),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.color,
    required this.icon,
    required this.text,
    super.key,
  });

  final Color color;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Material(
        color: color,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Icon(icon, color: Colors.white, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
