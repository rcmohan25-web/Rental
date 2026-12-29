import 'dart:async';

import 'package:rental_core/rental_core.dart' show AppException;

import '../../models/models.dart';
import '../chat_repository.dart';
import '../conversation_repository.dart';
import '../item_repository.dart';
import 'fake_admin_terms_repository.dart';
import 'fake_booking_store.dart';
import 'fake_data.dart';

class _Talk {
  _Talk(this.id, this.item, this.renterId);

  final String id;
  final Item item;
  final String renterId;
  final List<ChatMessage> messages = [];

  String other(String me) => me == item.ownerId ? renterId : item.ownerId;
}

/// Peer-to-Peer offline with the server's rules: mode, terms, blocks, limits. One object plays both
/// people: change [me] to act as the other one. Fake data only.
class FakeConversationRepository implements ConversationRepository {
  FakeConversationRepository({
    required this.items,
    required this.store,
    required this.terms,
    this.me = FakeData.renterId,
    this.kycStatus = KycStatus.verified,
    DateTime Function()? clock,
    this.latency = Duration.zero,
  }) : _clock = clock ?? DateTime.now;

  final ItemRepository items;
  final FakeBookingStore store;
  final FakeAdminTermsRepository terms;

  /// The signed-in fake person.
  String me;
  KycStatus kycStatus;
  final Duration latency;
  final DateTime Function() _clock;

  final List<_Talk> _talks = [];
  final Set<(String user, String terms)> _accepted = {};
  final Map<(String user, String client), (_Talk, ChatMessage)> _sent = {};
  final Set<String> reported = {};
  final StreamController<String> _changes =
      StreamController<String>.broadcast();
  int _counter = 0;

  Never _fail(String code) => throw AppException(code, code: code);

  TermsDocument get _active =>
      terms.active(TermsAudience.peerToPeer) ?? _fail('TERMS_UNAVAILABLE');

  bool get _termsNeeded => !_accepted.contains((me, _active.id));

  _Talk _party(String id) {
    final t = _talks.where((t) => t.id == id).firstOrNull;
    if (t == null || (t.item.ownerId != me && t.renterId != me)) {
      _fail('NOT_ALLOWED');
    }
    return t;
  }

  void _accept(String? termsId, String? appVersion) {
    if (!_termsNeeded) return;
    if (termsId == null) _fail('TERMS_NOT_ACCEPTED');
    if (termsId != _active.id) _fail('TERMS_VERSION_MISMATCH');
    if ((appVersion ?? '').trim().isEmpty) _fail('INVALID_VALUE');
    _accepted.add((me, termsId));
  }

  void _checkBody(String body) {
    final n = body.trim().length;
    if (n == 0 || n > 1000) _fail('INVALID_VALUE');
  }

  /// The mine flag depends on who looks.
  ChatMessage _seen(ChatMessage m, {DateTime? readAt}) => ChatMessage(
        id: m.id,
        conversationId: m.conversationId,
        senderId: m.senderId,
        mine: m.senderId == me,
        body: m.body,
        createdAt: m.createdAt,
        readAt: readAt ?? m.readAt,
      );

  ChatMessage _add(_Talk t, String body, String? clientId) {
    final now = _clock().toUtc();
    final lately = _talks.expand((t) => t.messages).where(
          (m) =>
              m.senderId == me &&
              now.difference(m.createdAt) < const Duration(minutes: 1),
        );
    if (lately.length >= 20) _fail('RATE_LIMITED');
    final message = ChatMessage(
      id: 'fake-peer-message-${++_counter}',
      conversationId: t.id,
      senderId: me,
      mine: true,
      body: body.trim(),
      createdAt: now,
    );
    t.messages.add(message);
    if (clientId != null) _sent[(me, clientId)] = (t, message);
    _changes.add(t.id);
    return message;
  }

  @override
  Future<PeerTerms> peerTerms() async {
    await Future<void>.delayed(latency);
    return PeerTerms(
      id: _active.id,
      version: _active.version,
      body: _active.body,
      accepted: !_termsNeeded,
    );
  }

  @override
  Future<({String conversationId, ChatMessage message})> start({
    required String itemId,
    required String body,
    String? termsId,
    String? appVersion,
    String? clientId,
  }) async {
    await Future<void>.delayed(latency);
    if (clientId != null) {
      if (_sent[(me, clientId)] case (final talk, final message)?) {
        if (talk.item.id != itemId || talk.renterId != me) {
          _fail('INVALID_VALUE');
        }
        return (conversationId: talk.id, message: _seen(message));
      }
    }
    final open = _talks
        .where((t) => t.item.id == itemId && t.renterId == me)
        .firstOrNull;
    if (open != null) {
      final message = await send(
        open.id,
        body,
        termsId: termsId,
        appVersion: appVersion,
        clientId: clientId,
      );
      return (conversationId: open.id, message: message);
    }
    if (store.marketplace.mode != MarketplaceMode.peerToPeer) {
      _fail('MODE_NOT_ACTIVE');
    }
    if (kycStatus != KycStatus.verified && kycStatus != KycStatus.pending) {
      _fail('KYC_REQUIRED');
    }
    final Item item;
    try {
      item = await items.getItem(itemId);
    } on AppException {
      _fail('ITEM_UNAVAILABLE');
    }
    if (item.ownerId == me) _fail('OWN_ITEM');
    if (store.isBlocked(me, item.ownerId)) _fail('USER_BLOCKED');
    _checkBody(body);
    final now = _clock().toUtc();
    final today = _talks.where(
      (t) =>
          t.renterId == me &&
          now.difference(t.messages.first.createdAt) < const Duration(days: 1),
    );
    if (today.length >= 10) _fail('RATE_LIMITED');
    _accept(termsId, appVersion);
    final talk = _Talk('fake-conversation-${_talks.length + 1}', item, me);
    final message = _add(talk, body, clientId);
    _talks.add(talk);
    return (conversationId: talk.id, message: message);
  }

  @override
  Future<ChatMessage> send(
    String conversationId,
    String body, {
    String? termsId,
    String? appVersion,
    String? clientId,
  }) async {
    await Future<void>.delayed(latency);
    final talk = _party(conversationId);
    if (clientId != null) {
      if (_sent[(me, clientId)] case (final sentIn, final message)?) {
        if (sentIn != talk) _fail('INVALID_VALUE');
        return _seen(message);
      }
    }
    if (store.isBlocked(me, talk.other(me))) _fail('USER_BLOCKED');
    _checkBody(body);
    _accept(termsId, appVersion);
    return _add(talk, body, clientId);
  }

  int _unread(_Talk t) =>
      t.messages.where((m) => m.senderId != me && m.readAt == null).length;

  @override
  Future<List<ConversationSummary>> list({
    DateTime? before,
    int limit = 30,
  }) async {
    await Future<void>.delayed(latency);
    final mine = [
      for (final t in _talks)
        if ((t.item.ownerId == me || t.renterId == me) &&
            (before == null || t.messages.last.createdAt.isBefore(before)))
          t,
    ]..sort(
        (a, b) =>
            b.messages.last.createdAt.compareTo(a.messages.last.createdAt),
      );
    return [
      for (final t in mine.take(limit))
        ConversationSummary(
          id: t.id,
          itemId: t.item.id,
          itemTitle: t.item.title,
          itemPhotoUrl: t.item.photoUrls.firstOrNull,
          iAmOwner: t.item.ownerId == me,
          otherUserId: t.other(me),
          otherFirstName: _firstName(t, t.other(me)),
          lastMessage: _seen(t.messages.last),
          lastMessageAt: t.messages.last.createdAt,
          unread: _unread(t),
        ),
    ];
  }

  String _firstName(_Talk t, String user) =>
      user == t.item.ownerId ? t.item.ownerFirstName ?? 'Owner' : 'Bikash';

  ConversationThread _thread(_Talk t) => ConversationThread(
        id: t.id,
        itemId: t.item.id,
        itemTitle: t.item.title,
        iAmOwner: t.item.ownerId == me,
        otherUserId: t.other(me),
        otherFirstName: _firstName(t, t.other(me)),
        messages: [for (final m in t.messages) _seen(m)],
        canSend: !store.isBlocked(me, t.other(me)),
        termsNeeded: _termsNeeded,
        blockedByMe: store.blocks.contains((me, t.other(me))),
      );

  @override
  Future<ConversationThread> thread(String conversationId) async {
    await Future<void>.delayed(latency);
    return _thread(_party(conversationId));
  }

  @override
  Stream<ConversationThread> watchThread(String conversationId) async* {
    yield await thread(conversationId);
    await for (final id in _changes.stream) {
      if (id == conversationId) yield _thread(_party(conversationId));
    }
  }

  @override
  Future<int> markRead(String conversationId) async {
    await Future<void>.delayed(latency);
    final talk = _party(conversationId);
    final n = _unread(talk);
    final now = _clock().toUtc();
    for (final (i, m) in talk.messages.indexed) {
      if (m.senderId != me && m.readAt == null) {
        talk.messages[i] = _seen(m, readAt: now);
      }
    }
    if (n > 0) _changes.add(talk.id);
    return n;
  }

  @override
  Future<({int total, Map<String, int> byConversation})> unread() async {
    await Future<void>.delayed(latency);
    final by = {
      for (final t in _talks)
        if ((t.item.ownerId == me || t.renterId == me) && _unread(t) > 0)
          t.id: _unread(t),
    };
    return (total: by.values.fold<int>(0, (a, b) => a + b), byConversation: by);
  }

  @override
  Future<void> report(String messageId, String reason) async {
    await Future<void>.delayed(latency);
    if (reason.trim().length < 3) _fail('REASON_REQUIRED');
    final theirs = _talks.any(
      (t) =>
          (t.item.ownerId == me || t.renterId == me) &&
          t.messages.any((m) => m.id == messageId && m.senderId != me),
    );
    if (!theirs) _fail('NOT_ALLOWED');
    if (!reported.add(messageId)) _fail('ALREADY_REPORTED');
  }

  @override
  Future<void> setBlocked(String userId, {required bool blocked}) async {
    await Future<void>.delayed(latency);
    if (userId == me) _fail('INVALID_VALUE');
    if (!blocked) {
      store.blocks.remove((me, userId));
    } else {
      final known = _talks.any(
            (t) =>
                (t.item.ownerId == me || t.renterId == me) &&
                t.other(me) == userId,
          ) ||
          store.bookings.any(
            (b) =>
                (b.ownerId == me && b.renterId == userId) ||
                (b.renterId == me && b.ownerId == userId),
          );
      if (!known) _fail('NOT_ALLOWED');
      store.blocks.add((me, userId));
    }
    for (final t in _talks) {
      _changes.add(t.id);
    }
  }

  @override
  Future<List<BlockedPerson>> blocks() async {
    await Future<void>.delayed(latency);
    return [
      for (final (blocker, blocked) in store.blocks)
        if (blocker == me)
          BlockedPerson(
            userId: blocked,
            firstName: _talks
                    .where((t) => t.other(me) == blocked)
                    .map((t) => _firstName(t, blocked))
                    .firstOrNull ??
                'User',
            blockedAt: _clock().toUtc(),
          ),
    ];
  }
}
