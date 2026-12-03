import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

import '../../renter_handover_return/application/handover_providers.dart';

/// The Renter's earnings: settled rows and earnings on hold, newest first.
final earningsProvider = FutureProvider.autoDispose<List<EarningLine>>(
  (ref) => ref.watch(renterHandoverRepositoryProvider).earnings(),
);
