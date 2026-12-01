import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';

/// Every terms version, newest first. Invalidate after publishing.
final adminTermsProvider = FutureProvider.autoDispose<List<TermsDocument>>(
  (ref) => ref.watch(adminTermsRepositoryProvider).listAll(),
);
