import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

final complaintRepositoryProvider = Provider<ComplaintRepository>(
  (ref) => RentalBackend.complaints(),
);

/// The user's own complaints, newest first. Invalidate after sending one.
final myComplaintsProvider = FutureProvider.autoDispose<List<Complaint>>(
  (ref) => ref.watch(complaintRepositoryProvider).mine(),
  retry: (_, __) => null,
);
