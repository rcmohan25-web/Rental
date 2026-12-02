import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

// The ONE place where the app chooses which repositories the Borrower screens
// use. Items, settings and bookings come from RentalBackend: the Supabase
// repositories when the app has SUPABASE_URL and the anon key, the in-memory
// fakes otherwise. Since Build 0.5 bookings are live too (create_booking_request,
// cancel_booking and get_blocked_dates exist in the database).

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => RentalBackend.settings(),
);

final itemRepositoryProvider = Provider<ItemRepository>(
  (ref) => RentalBackend.items(),
);

final bookingRepositoryProvider = Provider<BookingRepository>(
  (ref) => RentalBackend.bookings(),
);

/// Whether "Send rental request" is available. True since Build 0.5; kept as a provider so
/// tests can switch it off.
final bookingRequestsEnabledProvider = Provider<bool>((ref) => true);
