import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

final legalInfoRepositoryProvider = Provider<LegalInfoRepository>(
  (ref) => RentalBackend.legalInfo(),
);

/// Company details and privacy policy. Works before sign-in.
final legalInfoProvider = FutureProvider.autoDispose<LegalInfo>(
  (ref) => ref.watch(legalInfoRepositoryProvider).info(),
  // The screens offer a retry button instead.
  retry: (_, __) => null,
);
