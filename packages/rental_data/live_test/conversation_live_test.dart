@Timeout(Duration(minutes: 1))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:rental_data/rental_data.dart';
import 'package:rental_data/repositories/supabase/supabase_repositories.dart';

import 'support/local_stack.dart';
import 'support/modes.dart';
import 'support/people.dart';

/// Peer-to-Peer against a real Supabase: a first message, a live answer, a switch back, a report and a
/// block, through the repositories the app uses.
void main() {
  const appVersion = '2.0.0+1';

  test('two people talk about a listing', () async {
    final [owner, renter, stranger, admin] = await Future.wait([
      Person.signUp('Olga Owner'),
      Person.signUp('Ravi Renter'),
      Person.signUp('Sunil Stranger'),
      Person.newAdmin('Asha Admin'),
    ]);
    for (final person in [owner, renter]) {
      await SupabaseKycRepository(person.client)
          .submitKyc(idPhoto: testPhoto, facePhoto: testPhoto);
    }
    Future<Item> list(String title) =>
        SupabaseListingRepository(owner.client).createListing(
          ListingInput(
            title: title,
            description: 'For the live test.',
            category: 'Electronics',
            condition: 'Good',
            declaredValue: 20000,
            dailyPrice: 1500,
            pickupArea: 'Lalitpur',
            exactAddress: 'Jhamsikhel 3, Lalitpur',
            photos: [ListingPhoto.upload(testPhoto)],
          ),
        );
    final item = await list('Tent for the live test');
    final second = await list('Second tent for the live test');

    final mine = SupabaseConversationRepository(renter.client);
    final theirs = SupabaseConversationRepository(owner.client);
    final desk = await switchToPeerToPeer(admin);

    // The first message, with the tick of the terms.
    final terms = await mine.peerTerms();
    expect(terms.accepted, isFalse);
    expect(
      await errorCode(() => mine.start(itemId: item.id, body: 'Hello')),
      'TERMS_NOT_ACCEPTED',
    );
    final (:conversationId, :message) = await mine.start(
      itemId: item.id,
      body: 'Free on Saturday? Call 9812345678',
      termsId: terms.id,
      appVersion: appVersion,
      clientId: LocalStack.newUuid(),
    );
    expect(message.body, contains('9812345678'));

    // The Owner sees it and answers; the Renter's open screen shows the answer by itself.
    final row = (await theirs.list()).single;
    expect((row.id, row.iAmOwner, row.unread), (conversationId, true, 1));
    expect(row.otherFirstName, 'Ravi');
    expect(await LocalStack.download(row.itemPhotoUrl!), testPhoto.bytes);
    final bell = await SupabaseNotificationRepository(owner.client).list();
    expect(
      bell.singleWhere((n) => n.event == 'conversation_message').conversationId,
      conversationId,
    );
    final answered = mine
        .watchThread(conversationId)
        .firstWhere((t) => t.messages.length == 2)
        .timeout(const Duration(seconds: 20));
    // The live subscription needs a moment before a change reaches it.
    await Future<void>.delayed(const Duration(seconds: 2));
    await theirs.send(
      conversationId,
      'Yes, come at 10.',
      termsId: terms.id,
      appVersion: appVersion,
    );
    expect((await answered).messages.last.body, 'Yes, come at 10.');
    expect(await theirs.markRead(conversationId), 1);
    expect((await mine.unread()).byConversation, {conversationId: 1});

    // Nobody else reads it.
    final other = SupabaseConversationRepository(stranger.client);
    expect(await errorCode(() => other.thread(conversationId)), 'NOT_ALLOWED');
    expect(await stranger.client.from('booking_messages').select(), isEmpty);

    // Back to Managed Rental: this conversation continues, a new one cannot begin.
    await switchMode(desk, MarketplaceMode.managedRental);
    final late = await mine.send(conversationId, 'See you.');
    expect(
      await errorCode(() => mine.start(itemId: second.id, body: 'Hello')),
      'MODE_NOT_ACTIVE',
    );

    // A report reaches the admin, a block stops both.
    await theirs.report(late.id, 'Only a test');
    final report = (await SupabaseAdminModerationRepository(admin.client)
            .listMessageReports())
        .singleWhere((r) => r.messageId == late.id);
    expect(report.conversationId, conversationId);
    await theirs.setBlocked(renter.id, blocked: true);
    for (final side in [mine, theirs]) {
      expect(
        await errorCode(() => side.send(conversationId, 'Hello?')),
        'USER_BLOCKED',
      );
    }
    expect((await theirs.blocks()).single.firstName, 'Ravi');
    expect(await mine.blocks(), isEmpty);
  });
}
