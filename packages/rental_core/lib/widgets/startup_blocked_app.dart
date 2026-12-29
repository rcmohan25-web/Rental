import 'package:material_ui/material_ui.dart';

import '../config/backend_keys.dart';
import '../theme/app_theme.dart';
import '../theme/brand_colors.dart';

/// The whole app when a build may not start: no login, no data, only the reason.
/// It replaces the in-memory data a release build must never show.
class StartupBlockedApp extends StatelessWidget {
  const StartupBlockedApp({
    required this.title,
    required this.problem,
    super.key,
  });

  final String title;
  final BackendKeysProblem problem;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: title,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline,
                  size: 56,
                  color: BrandColors.danger,
                ),
                const SizedBox(height: 12),
                Text(
                  '$title cannot start',
                  textAlign: TextAlign.center,
                  style: AppTheme.light.textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  'This version was not set up correctly. Please install the '
                  'latest version, or tell Sapati.\n\nCode: ${problem.code}',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
