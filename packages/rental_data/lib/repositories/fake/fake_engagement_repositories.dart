import 'dart:async';

import 'package:rental_core/rental_core.dart' show AppException;

import '../../models/models.dart';
import '../notification_repository.dart';
import '../review_repository.dart';
import '../safety_repositories.dart';
import 'fake_booking_store.dart';
import 'fake_data.dart';
import 'fake_identity_store.dart';

Never _fail(String code) => throw AppException(code, code: code);

/// In-memory notification centre: one notification per status of each booking of the fake Borrower
/// (built from the shared [FakeBookingStore]) plus a welcome note. Owner: Mohan (Build 0.7).
class FakeNotificationRepository implements NotificationRepository {
  FakeNotificationRepository({
    FakeBookingStore? store,
    this.currentUserId = FakeData.borrowerId,
    this.latency = Duration.zero,
  }) : store = store ?? FakeBookingStore() {
    this.store.ensureSeeded(DateTime.now());
  }

  final FakeBookingStore store;
  final String currentUserId;
  final Duration latency;

  final Map<String, DateTime> _read = {};
  final StreamController<void> _changes = StreamController<void>.broadcast();

  List<AppNotification> _all() {
    final now = DateTime.now().toUtc();
    final out = <AppNotification>[
      AppNotification(
        id: 'note-welcome',
        event: 'welcome',
        createdAt: now.subtract(const Duration(days: 3)),
        readAt: _read['note-welcome'],
      ),
    ];
    for (final b in store.bookings) {
      final role = b.borrowerId == currentUserId
          ? NotificationRole.borrower
          : b.lenderId == currentUserId
              ? NotificationRole.renter
              : null;
      if (role == null) continue;
      final id = 'note-${b.id}-${b.status.wire}';
      out.add(
        AppNotification(
          id: id,
          event: 'booking_${b.status.wire}',
          bookingId: b.id,
          itemTitle: store.itemTitle(b.itemId),
          createdAt: b.updatedAt.toUtc(),
          readAt: _read[id],
          role: role,
        ),
      );
    }
    out.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return out;
  }

  @override
  Future<List<AppNotification>> list({int limit = 50}) async {
    await Future<void>.delayed(latency);
    return _all().take(limit.clamp(1, 100)).toList();
  }

  @override
  Future<int> markRead({List<String>? ids}) async {
    await Future<void>.delayed(latency);
    final now = DateTime.now().toUtc();
    var changed = 0;
    for (final n in _all()) {
      if (n.isUnread && (ids == null || ids.contains(n.id))) {
        _read[n.id] = now;
        changed++;
      }
    }
    if (changed > 0) _changes.add(null);
    return changed;
  }

  int _unread() => _all().where((n) => n.isUnread).length;

  @override
  Future<int> unreadCount() async {
    await Future<void>.delayed(latency);
    return _unread();
  }

  /// No latency here: the bell watches this on every tab screen.
  @override
  Stream<int> watchUnreadCount() async* {
    yield _unread();
    final merged = StreamController<void>();
    final a = _changes.stream.listen((_) => merged.add(null));
    final b = store.changes.listen((_) => merged.add(null));
    try {
      await for (final _ in merged.stream) {
        yield _unread();
      }
    } finally {
      await a.cancel();
      await b.cancel();
      await merged.close();
    }
  }
}

class _FakeReview {
  _FakeReview(this.bookingId, this.reviewerId, this.rating, this.comment);
  final String bookingId;
  final String reviewerId;
  final int rating;
  final String? comment;
  final DateTime createdAt = DateTime.now().toUtc();
}

/// In-memory reviews with one demo review per demo item. Owner: Mohan (Build 0.7).
class FakeReviewRepository implements ReviewRepository {
  FakeReviewRepository({
    FakeBookingStore? store,
    this.currentUserId = FakeData.borrowerId,
    this.latency = Duration.zero,
  }) : store = store ?? FakeBookingStore() {
    this.store.ensureSeeded(DateTime.now());
  }

  final FakeBookingStore store;
  final String currentUserId;
  final Duration latency;

  /// Reviews live with the shared [FakeBookingStore] (like rows in one database), so the Borrower's
  /// and the Renter's repositories built on the same store see each other's reviews.
  static final Expando<List<_FakeReview>> _byStore = Expando('fakeReviews');
  List<_FakeReview> get _reviews => _byStore[store] ??= <_FakeReview>[];

  static const List<(int, String?, String)> _demo = [
    (5, 'Exactly as described, easy pickup.', 'Anisha'),
    (4, 'Good condition. Pickup was a bit late.', 'Rohan'),
  ];

  Booking? _booking(String id) {
    for (final b in store.bookings) {
      if (b.id == id) return b;
    }
    return null;
  }

  ReviewView _view(_FakeReview r, Booking b) => ReviewView(
        rating: r.rating,
        comment: r.comment,
        createdAt: r.createdAt,
        reviewerRole: r.reviewerId == b.borrowerId
            ? ReviewerRole.borrower
            : ReviewerRole.renter,
      );

  @override
  Future<BookingReviews> bookingReviews(String bookingId) async {
    await Future<void>.delayed(latency);
    final b = _booking(bookingId);
    if (b == null ||
        (b.borrowerId != currentUserId && b.lenderId != currentUserId)) {
      _fail('NOT_ALLOWED');
    }
    final mine = _reviews.where(
      (r) => r.bookingId == bookingId && r.reviewerId == currentUserId,
    );
    final theirs = _reviews.where(
      (r) => r.bookingId == bookingId && r.reviewerId != currentUserId,
    );
    return BookingReviews(
      bookingId: bookingId,
      canReview: b.status == BookingStatus.completed && mine.isEmpty,
      mine: mine.isEmpty ? null : _view(mine.first, b),
      theirs: theirs.isEmpty ? null : _view(theirs.first, b),
    );
  }

  @override
  Future<void> submit({
    required String bookingId,
    required int rating,
    String? comment,
  }) async {
    await Future<void>.delayed(latency);
    final text = comment?.trim();
    if (rating < 1 || rating > 5 || (text != null && text.length > 500)) {
      _fail('INVALID_VALUE');
    }
    final b = _booking(bookingId);
    if (b == null ||
        (b.borrowerId != currentUserId && b.lenderId != currentUserId)) {
      _fail('NOT_ALLOWED');
    }
    if (b.status != BookingStatus.completed) _fail('INVALID_STATE');
    if (_reviews.any(
      (r) => r.bookingId == bookingId && r.reviewerId == currentUserId,
    )) {
      _fail('ALREADY_REVIEWED');
    }
    _reviews.add(
      _FakeReview(
        bookingId,
        currentUserId,
        rating,
        (text == null || text.isEmpty) ? null : text,
      ),
    );
  }

  @override
  Future<ItemReviews> itemReviews(String itemId) async {
    await Future<void>.delayed(latency);
    final reviews = <ItemReview>[
      for (final r in _reviews)
        if (_booking(r.bookingId)?.itemId == itemId &&
            _booking(r.bookingId)?.borrowerId == r.reviewerId)
          ItemReview(
            rating: r.rating,
            comment: r.comment,
            reviewerFirstName: 'You',
            createdAt: r.createdAt,
          ),
    ];
    // Demo reviews on every second demo item, so the screen shows both cases.
    final index = FakeData.items.indexWhere((i) => i.id == itemId);
    if (index >= 0 && index.isEven) {
      final created = DateTime.now().toUtc().subtract(const Duration(days: 9));
      for (final (rating, comment, name) in _demo) {
        reviews.add(
          ItemReview(
            rating: rating,
            comment: comment,
            reviewerFirstName: name,
            createdAt: created,
          ),
        );
      }
    }
    final average = reviews.isEmpty
        ? null
        : (reviews.map((r) => r.rating).reduce((a, b) => a + b) /
                    reviews.length *
                    10)
                .round() /
            10;
    return ItemReviews(
      summary: RatingSummary(average: average, count: reviews.length),
      reviews: reviews,
    );
  }

  @override
  Future<RatingSummary> userRating(String userId) async {
    await Future<void>.delayed(latency);
    final mine = [
      for (final r in _reviews)
        if (_booking(r.bookingId) case final b?)
          if ((r.reviewerId == b.borrowerId ? b.lenderId : b.borrowerId) ==
              userId)
            r.rating,
    ];
    if (mine.isEmpty) return const RatingSummary(average: 4.5, count: 2);
    final avg = mine.reduce((a, b) => a + b) / mine.length;
    return RatingSummary(average: (avg * 10).round() / 10, count: mine.length);
  }
}

/// In-memory reports with the same rules as `submit_report`. Owner: Mohan (Build 0.7).
class FakeReportRepository implements ReportRepository {
  FakeReportRepository({
    this.currentUserId = FakeData.borrowerId,
    this.latency = Duration.zero,
  });

  final String currentUserId;
  final Duration latency;

  /// Open reports as (target, reason). Public for tests.
  final List<(String, String)> submitted = [];

  Future<void> _submit(String target, String reason, {String? ownerId}) async {
    await Future<void>.delayed(latency);
    final text = reason.trim();
    if (text.isEmpty) _fail('REASON_REQUIRED');
    if (text.length < 5 || text.length > 500) _fail('INVALID_VALUE');
    if (target == currentUserId || ownerId == currentUserId) {
      _fail('NOT_ALLOWED');
    }
    if (target == FakeIdentityStore.adminId) _fail('CANNOT_TARGET_ADMIN');
    if (submitted.any((r) => r.$1 == target)) _fail('ALREADY_REPORTED');
    submitted.add((target, text));
  }

  @override
  Future<void> reportItem({required String itemId, required String reason}) {
    final matches = FakeData.items.where((i) => i.id == itemId);
    return _submit(
      itemId,
      reason,
      ownerId: matches.isEmpty ? null : matches.first.lenderId,
    );
  }

  @override
  Future<void> reportUser({required String userId, required String reason}) =>
      _submit(userId, reason);
}

/// In-memory saved listings over [FakeData.items]. Owner: Mohan (Build 0.7).
class FakeFavouriteRepository implements FavouriteRepository {
  FakeFavouriteRepository({this.latency = Duration.zero});

  final Duration latency;

  /// Saved ids, newest first.
  final List<String> _ids = [];

  @override
  Future<Set<String>> myFavouriteIds() async {
    await Future<void>.delayed(latency);
    return _ids.toSet();
  }

  @override
  Future<bool> toggle(String itemId) async {
    await Future<void>.delayed(latency);
    if (_ids.remove(itemId)) return false;
    final matches = FakeData.items.where((i) => i.id == itemId);
    if (matches.isEmpty || matches.first.status != ItemStatus.active) {
      _fail('ITEM_UNAVAILABLE');
    }
    _ids.insert(0, itemId);
    return true;
  }

  @override
  Future<List<Item>> myFavourites() async {
    await Future<void>.delayed(latency);
    return [
      for (final id in _ids)
        ...FakeData.items.where(
          (i) => i.id == id && i.status == ItemStatus.active,
        ),
    ];
  }
}

/// In-memory account deletion: refuses while the fake Borrower has a booking in progress or a dispute,
/// otherwise removes the signed-in fake account and signs out. Owner: Mohan (Build 0.7).
class FakeAccountRepository implements AccountRepository {
  FakeAccountRepository({
    FakeIdentityStore? identity,
    FakeBookingStore? store,
    this.bookingUserId = FakeData.borrowerId,
    this.latency = Duration.zero,
  })  : identity = identity ?? FakeIdentityStore(),
        store = store ?? FakeBookingStore();

  final FakeIdentityStore identity;
  final FakeBookingStore store;

  /// The fake bookings belong to this user id (not to the signed-up fake account).
  final String bookingUserId;
  final Duration latency;

  @override
  Future<AccountDeletionResult> deleteMyAccount() async {
    await Future<void>.delayed(latency);
    final me = identity.me;
    if (me.role == UserRole.admin) _fail('CANNOT_TARGET_ADMIN');
    final mine = store.bookings.where(
      (b) => b.borrowerId == bookingUserId || b.lenderId == bookingUserId,
    );
    if (mine.any((b) => b.status == BookingStatus.disputed)) {
      _fail('OPEN_CASE_EXISTS');
    }
    if (mine.any(
      (b) => b.status.blocksDates && b.status != BookingStatus.disputed,
    )) {
      _fail('ACTIVE_BOOKINGS_EXIST');
    }
    identity.accounts.removeWhere((a) => a.id == me.id);
    identity.setCurrent(null);
    return const AccountDeletionResult();
  }
}
