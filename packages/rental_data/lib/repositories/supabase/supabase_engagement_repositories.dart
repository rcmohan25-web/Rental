import 'package:rental_core/rental_core.dart' show AppException, ListPage;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/models.dart';
import '../notification_repository.dart';
import '../review_repository.dart';
import '../safety_repositories.dart';
import 'supabase_helpers.dart';
import 'table_changes.dart';

String _uid(SupabaseClient client) {
  final id = client.auth.currentUser?.id;
  if (id == null) {
    throw const AppException(
      'Please sign in to continue.',
      code: 'NOT_AUTHENTICATED',
    );
  }
  return id;
}

/// Notification centre through `list_my_notifications`, `mark_notifications_read`,
/// `count_unread_notifications` and Realtime on `notifications` (RLS: own rows only).
class SupabaseNotificationRepository implements NotificationRepository {
  SupabaseNotificationRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<ListPage<AppNotification>> list({
    String? after,
    int limit = ListPage.size,
  }) =>
      guarded(() async {
        final rows = await _client.rpc(
          'list_my_notifications',
          params: {
            'p_limit': limit + 1,
            'p_after': after,
          },
        );
        return ListPage.fromRows(rows, limit, AppNotification.fromJson);
      });

  @override
  Future<int> markRead({List<String>? ids}) => guarded(() async {
        final result = await _client.rpc(
          'mark_notifications_read',
          params: {'p_ids': ids},
        );
        return (result as num?)?.toInt() ?? 0;
      });

  @override
  Future<int> unreadCount() => guarded(() async {
        final result = await _client.rpc('count_unread_notifications');
        return (result as num?)?.toInt() ?? 0;
      });

  @override
  Stream<int> watchUnreadCount() async* {
    yield await unreadCount();
    final changes = tableChanges(
      _client,
      table: 'notifications',
      column: 'user_id',
      value: _uid(_client),
    );
    await for (final _ in changes) {
      yield await unreadCount();
    }
  }
}

/// Reviews through `submit_review`, `get_booking_reviews`, `get_item_reviews`, `get_user_rating`.
class SupabaseReviewRepository implements ReviewRepository {
  SupabaseReviewRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<BookingReviews> bookingReviews(String bookingId) => guarded(() async {
        final result = await _client.rpc(
          'get_booking_reviews',
          params: {'p_booking_id': bookingId},
        );
        return BookingReviews.fromJson(asRow(result));
      });

  @override
  Future<void> submit({
    required String bookingId,
    required int rating,
    String? comment,
  }) =>
      guarded(() async {
        await _client.rpc(
          'submit_review',
          params: {
            'p_booking_id': bookingId,
            'p_rating': rating,
            'p_comment': comment,
          },
        );
      });

  @override
  Future<ItemReviews> itemReviews(String itemId) => guarded(() async {
        final result = await _client.rpc(
          'get_item_reviews',
          params: {'p_item_id': itemId},
        );
        return ItemReviews.fromJson(asRow(result));
      });

  @override
  Future<RatingSummary> userRating(String userId) => guarded(() async {
        final result = await _client.rpc(
          'get_user_rating',
          params: {'p_user_id': userId},
        );
        return RatingSummary.fromJson(asRow(result));
      });
}

/// Reports through `submit_report`.
class SupabaseReportRepository implements ReportRepository {
  SupabaseReportRepository(this._client);

  final SupabaseClient _client;

  Future<void> _submit({
    String? itemId,
    String? userId,
    required String reason,
  }) =>
      guarded(() async {
        await _client.rpc(
          'submit_report',
          params: {
            'p_item_id': itemId,
            'p_user_id': userId,
            'p_reason': reason,
          },
        );
      });

  @override
  Future<void> reportItem({required String itemId, required String reason}) =>
      _submit(itemId: itemId, reason: reason);

  @override
  Future<void> reportUser({required String userId, required String reason}) =>
      _submit(userId: userId, reason: reason);
}

/// Favourites: own rows of `favourites`, `toggle_favourite`, items from `public_items`.
class SupabaseFavouriteRepository implements FavouriteRepository {
  SupabaseFavouriteRepository(this._client);

  final SupabaseClient _client;

  Future<List<Map<String, dynamic>>> _rows() async {
    final rows = await _client
        .from('favourites')
        .select('item_id, created_at')
        .eq('user_id', _uid(_client))
        .order('created_at', ascending: false);
    return [for (final row in rows) asRow(row)];
  }

  @override
  Future<Set<String>> myFavouriteIds() => guarded(() async {
        return {for (final row in await _rows()) row['item_id'] as String};
      });

  @override
  Future<bool> toggle(String itemId) => guarded(() async {
        final result = await _client.rpc(
          'toggle_favourite',
          params: {'p_item_id': itemId},
        );
        return asRow(result)['favourite'] == true;
      });

  @override
  Future<List<Item>> myFavourites() => guarded(() async {
        final ids = [for (final row in await _rows()) row['item_id'] as String];
        if (ids.isEmpty) return const <Item>[];
        final rows =
            await _client.from('public_items').select().inFilter('id', ids);
        final bucket = _client.storage.from('item-photos');
        final byId = <String, Item>{};
        for (final raw in rows) {
          final row = asRow(raw);
          final paths =
              List<String>.from(row['photo_paths'] as List? ?? const []);
          final item = Item.fromJson({
            ...row,
            'photo_urls': [for (final p in paths) bucket.getPublicUrl(p)],
          });
          byId[item.id] = item;
        }
        // Keep the "newest saved first" order; paused or deleted items drop out.
        return [
          for (final id in ids)
            if (byId[id] != null) byId[id]!,
        ];
      });
}

final RegExp _code = RegExp(r'^[A-Z][A-Z0-9_]+$');

/// Account deletion through the `delete-user` Edge Function (the function calls
/// `request_account_deletion` with the user's own token, then removes files and the auth user).
class SupabaseAccountRepository implements AccountRepository {
  SupabaseAccountRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<AccountDeletionResult> deleteMyAccount() async {
    _uid(_client);
    try {
      final response = await _client.functions.invoke('delete-user');
      final data = response.data;
      final warnings = data is Map && data['warnings'] is List
          ? [for (final w in data['warnings'] as List) '$w']
          : const <String>[];
      try {
        await _client.auth.signOut();
      } catch (_) {
        // The auth user is already gone; the local session is cleared anyway.
      }
      return AccountDeletionResult(warnings: warnings);
    } on FunctionException catch (e) {
      final details = e.details;
      final code = details is Map ? '${details['error'] ?? ''}' : '';
      if (_code.hasMatch(code)) throw AppException(code, code: code);
      if (e.status == 404) {
        throw const AppException(
          'Account deletion is not set up on this server yet.',
          code: 'FUNCTION_MISSING',
        );
      }
      throw mapError(e);
    } catch (e) {
      throw mapError(e);
    }
  }
}
