import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import 'support/peer_world.dart';

/// The listing page and the conversations in both marketplace modes, through the real router.
void main() {
  testWidgets('Managed Rental: a rental request and the deposit, no contact', (
    tester,
  ) async {
    final world = PeerWorld(mode: MarketplaceMode.managedRental);
    await world.open(tester, '/item-details/item-1');
    expect(find.text('Select rental dates'), findsOneWidget);
    expect(find.textContaining('Refundable deposit'), findsOneWidget);
    expect(find.text('Contact Owner'), findsNothing);
    expect(find.text(HonestyTexts.peerToPeer), findsNothing);
  });

  testWidgets('Peer-to-Peer: asking price, the notice and Contact Owner', (
    tester,
  ) async {
    final world = PeerWorld();
    await world.open(tester, '/item-details/item-1');
    expect(find.text('Asking price per day'), findsOneWidget);
    expect(find.text('NPR 3,500'), findsOneWidget);
    expect(find.text(HonestyTexts.peerToPeer), findsOneWidget);
    expect(find.text('Contact Owner'), findsOneWidget);
    // Everything that belongs to a booking is gone.
    expect(find.text('Select rental dates'), findsNothing);
    expect(find.textContaining('deposit:'), findsNothing);
    expect(find.textContaining('delivery'), findsOneWidget); // the notice
    expect(find.text(HonestyTexts.deliveryByOwner), findsNothing);
  });

  testWidgets('no button while the mode is loading or unknown', (tester) async {
    final world = PeerWorld();
    world.marketplace.wait = const Duration(seconds: 5);
    await world.open(tester, '/item-details/item-1');
    expect(find.text('Checking how renting works'), findsOneWidget);
    expect(find.text('Contact Owner'), findsNothing);
    expect(find.text('Select rental dates'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    expect(find.text('Contact Owner'), findsOneWidget);

    world.marketplace
      ..wait = Duration.zero
      ..broken = true;
    await world.open(tester, '/item-details/item-2');
    expect(find.textContaining('could not check how renting'), findsOneWidget);
    expect(find.text('Contact Owner'), findsNothing);
    expect(find.text('Select rental dates'), findsNothing);
    world.marketplace.broken = false;
    await tester.tap(find.text('Retry'));
    await settle(tester);
    expect(find.text('Contact Owner'), findsOneWidget);
  });

  testWidgets('the Owner of the listing gets no contact button', (
    tester,
  ) async {
    final world = PeerWorld(me: FakeData.ownerPrasantaId);
    await world.open(tester, '/item-details/item-1');
    expect(find.textContaining('This is your listing'), findsOneWidget);
    expect(find.text('Contact Owner'), findsNothing);
  });

  testWidgets('first message: terms once, then the conversation', (
    tester,
  ) async {
    final world = PeerWorld();
    await world.open(tester, '/item-details/item-1');
    await tester.tap(find.text('Contact Owner'));
    await settle(tester);
    expect(find.textContaining('Asking price per day:'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Is it free on Friday?');
    await tester.tap(find.byTooltip('Send'));
    await settle(tester);

    // Closing the terms sends nothing and keeps the text.
    expect(find.textContaining('Peer-to-Peer terms'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await settle(tester);
    expect(find.text('Is it free on Friday?'), findsOneWidget);
    expect(await world.count(tester), 0);

    await tester.tap(find.byTooltip('Send'));
    await settle(tester);
    // Nothing happens before the tick.
    await tester.tap(find.text('Accept and send message'));
    await settle(tester);
    expect(await world.count(tester), 0);
    await tester.tap(find.text('I have read and accept these terms'));
    await tester.pump();
    await tester.tap(find.text('Accept and send message'));
    await settle(tester);
    expect(await world.count(tester), 1);
    expect(world.location, startsWith('/conversation/'));

    // The second message needs no terms.
    await tester.enterText(find.byType(TextField), 'Or Saturday?');
    await tester.tap(find.byTooltip('Send'));
    await settle(tester);
    expect(find.text('Or Saturday?'), findsOneWidget);

    // Contact Owner now opens the same conversation.
    await world.open(tester, '/item-details/item-1');
    await tester.tap(find.text('Contact Owner'));
    await settle(tester);
    expect(world.location, startsWith('/conversation/'));
  });

  testWidgets('the mode changes while a listing is open: request refused', (
    tester,
  ) async {
    final world = PeerWorld(mode: MarketplaceMode.managedRental);
    await world.open(tester, '/item-details/item-1');
    await tester.tap(find.text('Select rental dates'));
    await tester.pumpAndSettle();
    // Two days next month, far from the seeded bookings.
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    final start = DateTime.now().add(const Duration(days: 120));
    String us(DateTime d) => '${d.month}/${d.day}/${d.year}';
    await tester.enterText(find.byType(TextField).at(0), us(start));
    await tester.enterText(
      find.byType(TextField).at(1),
      us(start.add(const Duration(days: 1))),
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    world.mode = MarketplaceMode.peerToPeer;
    await tester.tap(find.text('Send rental request'));
    await settle(tester);
    expect(
      find.textContaining('changed how renting works while this page'),
      findsOneWidget,
    );
    expect(find.text('Contact Owner'), findsOneWidget);
    expect(find.text('Send rental request'), findsNothing);
  });

  testWidgets('the mode changes while writing the first message', (
    tester,
  ) async {
    final world = PeerWorld();
    await world.accept(tester);
    await world.open(tester, '/item-details/item-1');
    await tester.tap(find.text('Contact Owner'));
    await settle(tester);
    world.mode = MarketplaceMode.managedRental;
    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.tap(find.byTooltip('Send'));
    await settle(tester);
    expect(find.textContaining('your message was not sent'), findsOneWidget);
    await tester.tap(find.text('Back to the listing'));
    await settle(tester);
    expect(find.text('Select rental dates'), findsOneWidget);
    expect(find.text('Contact Owner'), findsNothing);
  });

  testWidgets('messages: empty, a new one, read, report, block, unblock', (
    tester,
  ) async {
    final world = PeerWorld(me: FakeData.ownerPrasantaId);
    await world.open(tester, '/messages');
    expect(find.text('No conversations yet'), findsOneWidget);

    await world.write(tester, 'Is the camera free?');
    await world.open(tester, '/messages');
    expect(find.text('Is the camera free?'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    await tester.tap(find.text('Is the camera free?'));
    await settle(tester);
    expect(find.text('Your listing'), findsOneWidget);
    expect(find.text(HonestyTexts.peerToPeer), findsOneWidget);
    expect(
      (await tester.runAsync(world.conversations.unread))!.total,
      0,
    );

    await tester.longPress(find.text('Is the camera free?'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).last, 'Looks like a scam');
    await tester.tap(find.text('Report'));
    await settle(tester);
    expect(world.conversations.reported, hasLength(1));

    Future<void> menu(String item) async {
      await tester.tap(find.byTooltip('More'));
      await settle(tester);
      await tester.tap(find.text(item));
      await settle(tester);
    }

    await menu('Report this person');
    expect(find.text('Looks like a scam'), findsOneWidget);
    expect(find.text('Asked to pay outside Sapati'), findsNothing);
    await tester.tap(find.text('Cancel'));
    await settle(tester);

    await menu('Block this person');
    await tester.tap(find.widgetWithText(TextButton, 'Block'));
    await settle(tester);
    expect(find.textContaining('You blocked Bikash'), findsOneWidget);
    expect(find.byTooltip('Send'), findsNothing);

    await world.open(tester, '/messages/blocked');
    expect(find.text('Bikash'), findsOneWidget);
    await tester.tap(find.text('Unblock'));
    await settle(tester);
    expect(find.text('Nobody is blocked'), findsOneWidget);
  });

  testWidgets('blocked by the other person while the conversation is open', (
    tester,
  ) async {
    final world = PeerWorld();
    await world.write(tester, 'Hello');
    await world.open(tester, '/conversation/fake-conversation-1');
    world.store.blocks.add((FakeData.ownerPrasantaId, FakeData.renterId));
    await tester.enterText(find.byType(TextField), 'Still there?');
    await tester.tap(find.byTooltip('Send'));
    await settle(tester);
    expect(find.textContaining('cannot send each other'), findsOneWidget);
    expect(find.textContaining('cannot write in this'), findsOneWidget);
    expect(find.byTooltip('Send'), findsNothing);
  });

  testWidgets('a conversation of somebody else is refused with a message', (
    tester,
  ) async {
    final world = PeerWorld();
    await world.open(tester, '/conversation/nope');
    expect(find.text('You cannot open this conversation.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('older conversations load 30 at a time', (tester) async {
    final repo = _ManyConversations(45);
    final world = PeerWorld(conversations: repo);
    await world.open(tester, '/messages');
    expect(repo.asked, 1);
    await tester.drag(find.byType(ListView), const Offset(0, -4000));
    await settle(tester);
    expect(repo.asked, 2);
    await tester.drag(find.byType(ListView), const Offset(0, -9000));
    await settle(tester);
    expect(find.text('message 44'), findsOneWidget);
    expect(repo.asked, 2);
  });

  testWidgets('a list that cannot be loaded offers a retry', (tester) async {
    final repo = _ManyConversations(1)..broken = true;
    await PeerWorld(conversations: repo).open(tester, '/messages');
    expect(find.textContaining('No internet connection'), findsOneWidget);
    repo.broken = false;
    await tester.tap(find.text('Retry'));
    await settle(tester);
    expect(find.text('message 0'), findsOneWidget);
  });

  testWidgets('the Messages button shows in Peer-to-Peer or when unread', (
    tester,
  ) async {
    final managed = PeerWorld(mode: MarketplaceMode.managedRental);
    await managed.open(tester, '/explore');
    expect(find.byTooltip('Messages'), findsNothing);
    await managed.close(tester);

    final peer = PeerWorld(me: FakeData.ownerPrasantaId);
    await peer.open(tester, '/explore');
    expect(find.byTooltip('Messages'), findsOneWidget);
    await peer.close(tester);

    final later = PeerWorld(me: FakeData.ownerPrasantaId);
    await later.write(tester, 'Hello');
    later.mode = MarketplaceMode.managedRental;
    await later.open(tester, '/explore');
    await tester.tap(find.byTooltip('Messages, 1 new'));
    await settle(tester);
    expect(later.location, '/messages');
  });
}

class _ManyConversations extends Fake implements ConversationRepository {
  _ManyConversations(this.count);

  final int count;
  bool broken = false;
  int asked = 0;

  @override
  Future<({int total, Map<String, int> byConversation})> unread() async =>
      (total: 0, byConversation: const <String, int>{});

  @override
  Future<List<ConversationSummary>> list({
    DateTime? before,
    int limit = 30,
  }) async {
    asked++;
    if (broken) throw const AppException('offline', code: 'NETWORK');
    final start = DateTime.utc(2026, 12, 29);
    return [
      for (var i = 0; i < count; i++)
        if (before == null ||
            start.subtract(Duration(minutes: i)).isBefore(before))
          ConversationSummary(
            id: 'c$i',
            itemId: 'item-1',
            itemTitle: 'Tent',
            iAmOwner: false,
            otherUserId: 'u$i',
            otherFirstName: 'Asha',
            lastMessage: ChatMessage(
              id: 'm$i',
              senderId: 'u$i',
              mine: false,
              body: 'message $i',
              createdAt: start.subtract(Duration(minutes: i)),
            ),
            lastMessageAt: start.subtract(Duration(minutes: i)),
          ),
    ].take(limit).toList();
  }
}
