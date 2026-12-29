import 'dart:async';

import 'package:rental_core/rental_core.dart' show AppException, ListPage;

import '../../models/models.dart';
import '../admin_moderation_repository.dart';
import '../chat_repository.dart';
import '../image_upload.dart';
import '../trust_repository.dart';
import 'fake_booking_store.dart';

const Set<BookingStatus> _closed = {
  BookingStatus.declined,
  BookingStatus.expired,
  BookingStatus.cancelled,
};

const Set<BookingStatus> _unlocked = {
  BookingStatus.paymentVerified,
  BookingStatus.handedOver,
  BookingStatus.returned,
  BookingStatus.completed,
  BookingStatus.disputed,
};

/// The same masking as rental_private.mask_contact: e-mail addresses, links and numbers of
/// 9 or more digits. Dates, prices and times stay. Used by the fakes only; the server is authoritative.
String maskContactDetails(String text) {
  var v = text.replaceAll(
    RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'),
    '[email hidden]',
  );
  v = v.replaceAll(
    RegExp(r'(https?://|www\.)\S+', caseSensitive: false),
    '[link hidden]',
  );
  v = v.replaceAll(
    RegExp(
      r'\b[A-Za-z0-9-]+\.(com|np|net|org|io|me|app|co|info|link|ly|gl)(/\S*)?\b',
      caseSensitive: false,
    ),
    '[link hidden]',
  );
  return v.replaceAllMapped(RegExp(r'\+?[0-9][0-9 ().\-]{6,}[0-9]'), (m) {
    final digits = m[0]!.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.length >= 9 ? '[number hidden]' : m[0]!;
  });
}

/// Chat offline with the server's rules (open from the request on, masking until payment_verified, one
/// message per client id). The fake session plays both sides, so [meFor] says who "I" am in a booking
/// (by default the Renter). Fake data only.
class FakeChatRepository implements ChatRepository {
  FakeChatRepository({
    required this.store,
    String Function(Booking booking)? meFor,
    this.latency = Duration.zero,
  }) : meFor = meFor ?? ((b) => b.renterId);

  final FakeBookingStore store;

  /// The signed-in fake user's id in [Booking].
  final String Function(Booking booking) meFor;
  final Duration latency;

  final Map<String, List<ChatMessage>> _messages = {};
  final Map<String, String> _clientIds = {};
  final Set<String> reported = {};
  final StreamController<String> _changes =
      StreamController<String>.broadcast();
  int _counter = 0;

  Never _fail(String code) => throw AppException(code, code: code);

  Booking _party(String bookingId) {
    final b = store.byId(bookingId);
    final me = meFor(b);
    if (b.renterId != me && b.ownerId != me) _fail('NOT_ALLOWED');
    return b;
  }

  ChatThread _thread(Booking b) {
    final me = meFor(b);
    return ChatThread(
      bookingId: b.id,
      messages: [
        for (final m in _messages[b.id] ?? const <ChatMessage>[])
          ChatMessage(
            id: m.id,
            bookingId: m.bookingId,
            senderId: m.senderId,
            mine: m.senderId == me,
            body: m.body,
            masked: m.masked,
            hidden: m.hidden,
            createdAt: m.createdAt,
            readAt: m.readAt,
          ),
      ],
      canSend: !_closed.contains(b.status),
      masking: !_unlocked.contains(b.status),
    );
  }

  @override
  Future<ChatThread> thread(String bookingId) async {
    await Future<void>.delayed(latency);
    return _thread(_party(bookingId));
  }

  @override
  Stream<ChatThread> watchThread(String bookingId) async* {
    yield await thread(bookingId);
    await for (final id in _changes.stream) {
      if (id == bookingId) yield _thread(_party(bookingId));
    }
  }

  @override
  Future<ChatMessage> send(
    String bookingId,
    String body, {
    String? clientId,
  }) async {
    await Future<void>.delayed(latency);
    final b = _party(bookingId);
    if (clientId != null && _clientIds.containsKey(clientId)) {
      return (_messages[bookingId] ?? const <ChatMessage>[])
          .firstWhere((m) => m.id == _clientIds[clientId]);
    }
    if (_closed.contains(b.status)) _fail('INVALID_STATE');
    final text = body.trim();
    if (text.isEmpty || text.length > 1000) _fail('INVALID_VALUE');
    final shown =
        _unlocked.contains(b.status) ? text : maskContactDetails(text);
    final message = ChatMessage(
      id: 'fake-message-${++_counter}',
      bookingId: bookingId,
      senderId: meFor(b),
      mine: true,
      body: shown,
      masked: shown != text,
      createdAt: DateTime.now().toUtc(),
    );
    _messages.putIfAbsent(bookingId, () => []).add(message);
    if (clientId != null) _clientIds[clientId] = message.id;
    _changes.add(bookingId);
    return message;
  }

  @override
  Future<int> markRead(String bookingId) async {
    await Future<void>.delayed(latency);
    final me = meFor(_party(bookingId));
    final list = _messages[bookingId] ?? <ChatMessage>[];
    var n = 0;
    for (var i = 0; i < list.length; i++) {
      final m = list[i];
      if (m.senderId != me && m.readAt == null) {
        list[i] = ChatMessage(
          id: m.id,
          bookingId: m.bookingId,
          senderId: m.senderId,
          mine: false,
          body: m.body,
          masked: m.masked,
          hidden: m.hidden,
          createdAt: m.createdAt,
          readAt: DateTime.now().toUtc(),
        );
        n++;
      }
    }
    if (n > 0) _changes.add(bookingId);
    return n;
  }

  @override
  Future<({int total, Map<String, int> byBooking})> unread() async {
    await Future<void>.delayed(latency);
    final by = <String, int>{};
    _messages.forEach((bookingId, list) {
      final me = meFor(store.byId(bookingId));
      final n = list.where((m) => m.senderId != me && m.readAt == null).length;
      if (n > 0) by[bookingId] = n;
    });
    return (total: by.values.fold<int>(0, (a, b) => a + b), byBooking: by);
  }

  @override
  Future<void> report(String messageId, String reason) async {
    await Future<void>.delayed(latency);
    if (reason.trim().length < 3) _fail('REASON_REQUIRED');
    final theirs = _messages.entries.any(
      (e) => e.value.any(
        (m) => m.id == messageId && m.senderId != meFor(store.byId(e.key)),
      ),
    );
    if (!theirs) {
      _fail('NOT_ALLOWED');
    }
    if (!reported.add(messageId)) _fail('ALREADY_REPORTED');
  }

  /// For demos and tests: a message from the other party.
  void receive(String bookingId, String senderId, String body) {
    final b = store.byId(bookingId);
    final shown =
        _unlocked.contains(b.status) ? body : maskContactDetails(body);
    _messages.putIfAbsent(bookingId, () => []).add(
          ChatMessage(
            id: 'fake-message-${++_counter}',
            bookingId: bookingId,
            senderId: senderId,
            mine: false,
            body: shown,
            masked: shown != body,
            createdAt: DateTime.now().toUtc(),
          ),
        );
    _changes.add(bookingId);
  }
}

/// Trust offline: every fake user is ID-verified with a phone; ratings are not counted here.
class FakeTrustRepository implements TrustRepository {
  FakeTrustRepository({this.latency = Duration.zero});

  final Duration latency;
  String? myAvatarUrl;

  @override
  Future<UserTrust> trust(String userId) async {
    await Future<void>.delayed(latency);
    return UserTrust(
      userId: userId,
      firstName: 'User',
      idVerified: true,
      phoneAdded: true,
      completedRentals: 0,
      badges: const ['id_verified', 'phone_added'],
      avatarUrl: myAvatarUrl,
      memberSince: '2026-11',
    );
  }

  @override
  Future<String> uploadAvatar(ImageUpload photo) async {
    await Future<void>.delayed(latency);
    myAvatarUrl = 'https://picsum.photos/seed/avatar/200/200';
    return myAvatarUrl!;
  }

  @override
  Future<void> removeAvatar() async {
    await Future<void>.delayed(latency);
    myAvatarUrl = null;
  }
}

/// Admin moderation offline, with one demo review and no reports. Fake data only.
class FakeAdminModerationRepository implements AdminModerationRepository {
  FakeAdminModerationRepository({this.latency = Duration.zero});

  final Duration latency;
  final Map<String, String?> legalNames = {};
  final List<AdminReview> _reviews = [
    AdminReview(
      id: 'fake-review-1',
      bookingId: 'fake-booking-demo',
      rating: 2,
      reviewerRole: 'borrower',
      createdAt: DateTime.utc(2026, 12, 1, 9),
      reviewerName: 'Bikash Thapa',
      targetName: 'Aayush Shrestha',
      comment: 'Late and rude.',
      itemTitle: 'Canon EOS 200D',
    ),
  ];
  final List<MessageReport> _reports = [];

  Never _fail(String code) => throw AppException(code, code: code);

  @override
  Future<ListPage<AdminReview>> listReviews({
    bool hiddenOnly = false,
    String? after,
    int limit = ListPage.size,
  }) async {
    await Future<void>.delayed(latency);
    return ListPage.part(
      [
        for (final r in _reviews)
          if (!hiddenOnly || r.hidden) r,
      ],
      after,
      limit,
    );
  }

  @override
  Future<void> setReviewHidden(
    String reviewId, {
    required bool hidden,
    String? reason,
  }) async {
    await Future<void>.delayed(latency);
    final i = _reviews.indexWhere((r) => r.id == reviewId);
    if (i == -1) _fail('NOT_FOUND');
    final r = _reviews[i];
    if (hidden && (reason ?? '').trim().isEmpty) _fail('REASON_REQUIRED');
    if (hidden == r.hidden) _fail('INVALID_STATE');
    _reviews[i] = AdminReview(
      id: r.id,
      bookingId: r.bookingId,
      rating: r.rating,
      reviewerRole: r.reviewerRole,
      createdAt: r.createdAt,
      reviewerName: r.reviewerName,
      targetName: r.targetName,
      comment: r.comment,
      itemTitle: r.itemTitle,
      hiddenAt: hidden ? DateTime.now().toUtc() : null,
      hiddenReason: hidden ? reason!.trim() : null,
    );
  }

  @override
  Future<ListPage<MessageReport>> listMessageReports({
    String? status = 'open',
    String? after,
    int limit = ListPage.size,
  }) async {
    await Future<void>.delayed(latency);
    return ListPage.part(
      [
        for (final r in _reports)
          if (status == null || r.status == status) r,
      ],
      after,
      limit,
    );
  }

  @override
  Future<void> resolveMessageReport(
    String reportId, {
    required String outcome,
    required String note,
    bool hideMessage = false,
  }) async {
    await Future<void>.delayed(latency);
    if (outcome != 'dismissed' && outcome != 'actioned') {
      _fail('INVALID_VALUE');
    }
    if (note.trim().isEmpty) _fail('NOTE_REQUIRED');
    final i = _reports.indexWhere((r) => r.id == reportId);
    if (i == -1 || _reports[i].status != 'open') _fail('INVALID_STATE');
    final r = _reports[i];
    _reports[i] = MessageReport(
      id: r.id,
      messageId: r.messageId,
      bookingId: r.bookingId,
      conversationId: r.conversationId,
      reason: r.reason,
      status: outcome,
      body: r.body,
      originalBody: r.originalBody,
      hidden: r.hidden || hideMessage,
      senderName: r.senderName,
      reporterName: r.reporterName,
      resolutionNote: note.trim(),
      itemTitle: r.itemTitle,
      createdAt: r.createdAt,
    );
  }

  @override
  Future<void> setLegalName(String userId, String? legalName) async {
    await Future<void>.delayed(latency);
    final name = legalName?.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name != null && name.isNotEmpty && name.length < 2) {
      _fail('INVALID_VALUE');
    }
    legalNames[userId] = (name == null || name.isEmpty) ? null : name;
  }

  /// For demos and tests.
  void addReport(MessageReport report) => _reports.add(report);
}
