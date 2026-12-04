import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

/// "My accepted terms" (Build 0.8, owner Mohan).
final termsHistoryRepositoryProvider = Provider<TermsHistoryRepository>(
  (ref) => RentalBackend.termsHistory(),
);

/// Every accepted version, or only those of one booking (argument = booking id or null).
final myAcceptedTermsProvider =
    FutureProvider.autoDispose.family<List<AcceptedTerms>, String?>(
  (ref, bookingId) => ref
      .watch(termsHistoryRepositoryProvider)
      .myAcceptedTerms(bookingId: bookingId),
);
