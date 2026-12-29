import 'package:flutter_test/flutter_test.dart';
import 'package:rental_core/rental_core.dart' show AppException;
import 'package:rental_data/rental_data.dart';

/// Peer-to-Peer conversations: reading the server's answers, and the rules on in-memory data.
void main() {
  Future<String?> codeOf(Future<Object?> Function() action) async {
    try {
      await action();
      return null;
    } on AppException catch (e) {
      return e.code;
    }
  }

  const message = {
    'id': 'm1',
    'booking_id': null,
    'conversation_id': 'c1',
    'sender_id': 'u1',
    'mine': true,
    'body': 'Free on Saturday?',
    'masked': false,
    'hidden': false,
    'created_at': '2027-01-10T10:00:00Z',
    'read_at': null,
  };

  test('reads the list, a conversation, the terms and a report', () {
    final row = ConversationSummary.fromJson(const {
      'id': 'c1',
      'item_id': 'i1',
      'item_title': 'Tent',
      'item_photo_path': 'u2/a.jpg',
      'i_am_owner': false,
      'other_user_id': 'u2',
      'other_first_name': 'Olga',
      'last_message_at': '2027-01-10T10:00:00Z',
      'last_message': message,
      'unread': 2,
      'closed': false,
    });
    expect(row.lastMessage.conversationId, 'c1');
    expect(row.lastMessage.bookingId, isNull);
    expect(row.unread, 2);

    final thread = ConversationThread.fromJson(const {
      'conversation_id': 'c1',
      'item_id': 'i1',
      'item_title': 'Tent',
      'i_am_owner': true,
      'other_user_id': 'u1',
      'other_first_name': 'Ravi',
      'messages': [message],
      'masking': false,
      'closed': false,
      'blocked_by_me': true,
      'terms_needed': true,
      'can_send': false,
    });
    expect(thread.blockedByMe && thread.termsNeeded && !thread.canSend, isTrue);
    expect(thread.messages.single.body, 'Free on Saturday?');

    final terms = PeerTerms.fromJson(const {
      'terms': {'id': 't1', 'version': '1', 'content': 'Text'},
      'accepted': false,
    });
    expect(terms.accepted, isFalse);

    final report = MessageReport.fromJson(const {
      'id': 'r1',
      'message_id': 'm1',
      'booking_id': null,
      'conversation_id': 'c1',
      'created_at': '2027-01-10T10:00:00Z',
    });
    expect(report.bookingId, isNull);
    expect(report.conversationId, 'c1');
  });

  group('on in-memory data', () {
    late FakeBookingStore store;
    late FakeAdminTermsRepository terms;
    late FakeConversationRepository talk;
    var now = DateTime.utc(2027, 1, 10);

    // item-1 belongs to Prasanta.
    const owner = FakeData.ownerPrasantaId;
    const renter = FakeData.renterId;

    void mode(MarketplaceMode m) =>
        store.marketplace = MarketplaceConfig(mode: m, version: 2);

    setUp(() {
      now = DateTime.utc(2027, 1, 10);
      store = FakeBookingStore();
      terms = FakeAdminTermsRepository();
      talk = FakeConversationRepository(
        items: FakeItemRepository(),
        store: store,
        terms: terms,
        clock: () => now = now.add(const Duration(seconds: 4)),
      );
      mode(MarketplaceMode.peerToPeer);
    });

    Future<String> begin(String itemId) async => (await talk.start(
          itemId: itemId,
          body: 'Hello, call 9812345678',
          termsId: (await talk.peerTerms()).id,
          appVersion: '2.0.0',
        ))
            .conversationId;

    test('first message, answer, unread count', () async {
      expect(
        await codeOf(() => talk.start(itemId: 'item-1', body: 'Hello')),
        'TERMS_NOT_ACCEPTED',
      );
      final id = await begin('item-1');
      expect(await begin('item-1'), id);
      expect((await talk.peerTerms()).accepted, isTrue);

      talk.me = owner;
      final row = (await talk.list()).single;
      expect((row.iAmOwner, row.unread), (true, 2));
      expect(row.lastMessage.body, contains('9812345678'));
      expect((await talk.thread(id)).termsNeeded, isTrue);
      expect(
        await codeOf(() => talk.send(id, 'Yes')),
        'TERMS_NOT_ACCEPTED',
      );
      await talk.send(
        id,
        'Yes',
        termsId: (await talk.peerTerms()).id,
        appVersion: '2.0.0',
      );
      expect(await talk.markRead(id), 2);
      expect((await talk.unread()).total, 0);
      talk.me = renter;
      expect((await talk.unread()).byConversation, {id: 1});
      talk.me = 'a-stranger';
      expect(await codeOf(() => talk.thread(id)), 'NOT_ALLOWED');
    });

    test('a retry sends once', () async {
      Future<String> send() async => (await talk.start(
            itemId: 'item-1',
            body: 'Hello',
            termsId: (await talk.peerTerms()).id,
            appVersion: '2.0.0',
            clientId: 'client-1',
          ))
              .message
              .id;
      expect(await send(), await send());
      expect((await talk.list()).single.lastMessage.id, await send());
    });

    test('a switch back stops new conversations, not open ones', () async {
      final id = await begin('item-1');
      mode(MarketplaceMode.managedRental);
      expect(await codeOf(() => begin('item-2')), 'MODE_NOT_ACTIVE');
      expect(await codeOf(() => talk.send(id, 'Still there?')), isNull);
    });

    test('a block works both ways and for booking requests', () async {
      final id = await begin('item-1');
      expect(
        await codeOf(() => talk.setBlocked('a-stranger', blocked: true)),
        'NOT_ALLOWED',
      );
      await talk.setBlocked(owner, blocked: true);
      expect((await talk.blocks()).single.userId, owner);
      expect(await codeOf(() => talk.send(id, 'Hi')), 'USER_BLOCKED');
      talk.me = owner;
      expect((await talk.thread(id)).canSend, isFalse);
      expect((await talk.thread(id)).blockedByMe, isFalse);
      expect(await codeOf(() => talk.send(id, 'Hi')), 'USER_BLOCKED');

      mode(MarketplaceMode.managedRental);
      final bookings = FakeBookingRepository(
        items: FakeItemRepository(),
        settings: FakeSettingsRepository(),
        clock: () => DateTime(2027, 9),
        store: store,
      );
      Future<String?> request() => codeOf(
            () => bookings.createBookingRequest(
              itemId: 'item-1',
              startDate: DateTime(2027, 10, 10),
              endDate: DateTime(2027, 10, 11),
              idempotencyKey: 'key-1',
            ),
          );
      expect(await request(), 'ITEM_UNAVAILABLE');
      talk.me = renter;
      await talk.setBlocked(owner, blocked: false);
      expect(await request(), isNull);
    });

    test('twenty messages a minute, reports only about the other', () async {
      final id = await begin('item-1');
      final frozen = now;
      final fast = FakeConversationRepository(
        items: FakeItemRepository(),
        store: store,
        terms: terms,
        clock: () => frozen,
      );
      final terms1 = (await fast.peerTerms()).id;
      Future<Object?> quick() => fast.start(
            itemId: 'item-1',
            body: 'Hello',
            termsId: terms1,
            appVersion: '2.0.0',
          );
      for (var i = 0; i < 20; i++) {
        await quick();
      }
      expect(await codeOf(quick), 'RATE_LIMITED');

      final mine = (await talk.thread(id)).messages.first.id;
      expect(await codeOf(() => talk.report(mine, 'spam')), 'NOT_ALLOWED');
      talk.me = owner;
      expect(await codeOf(() => talk.report(mine, 'spam')), isNull);
      expect(await codeOf(() => talk.report(mine, 'spam')), 'ALREADY_REPORTED');
    });
  });
}
