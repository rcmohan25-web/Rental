import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shell/application/admin_providers.dart';

/// Every stored setting. Invalidate after a save.
final adminSettingsProvider = FutureProvider.autoDispose<Map<String, Object?>>(
  (ref) => ref.watch(adminSettingsRepositoryProvider).getAll(),
);
