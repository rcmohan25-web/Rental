import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

/// Build 1.5: booking chat. The one place this feature picks its repository.
/// Owner: Smaran (built by Mohan).
final chatRepositoryProvider = Provider<ChatRepository>(
  (ref) => RentalBackend.chat(),
);

/// The conversation of one booking, live (Supabase Realtime, RLS: the two parties and admins).
final chatThreadProvider =
    StreamProvider.autoDispose.family<ChatThread, String>(
  (ref, bookingId) => ref.watch(chatRepositoryProvider).watchThread(bookingId),
);

/// Unread messages per booking, for the chat buttons.
final unreadMessagesProvider =
    FutureProvider.autoDispose<({int total, Map<String, int> byBooking})>(
  (ref) => ref.watch(chatRepositoryProvider).unread(),
);
