import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental/shared/push/push_controller.dart';
import 'package:rental_data/rental_data.dart';

import 'support/peer_world.dart';

/// Notifications never is a dead end: the arrow in the app bar and the back button of the phone lead back
/// to where it was opened, or to Explore.
Future<void> _phoneBack(WidgetTester tester) async {
  // What Android does: true means that the app handled it, so it does not close.
  expect(await tester.binding.handlePopRoute(), isTrue);
  await settle(tester);
}

Future<void> _arrow(WidgetTester tester) async {
  await tester.tap(find.byType(BackButtonIcon));
  await settle(tester);
}

const _push = RemoteMessage(
  data: {'notification_id': 'n1', 'event': 'report_reviewed'},
);

void main() {
  for (final (name, back) in [
    ('the arrow', _arrow),
    ('the phone button', _phoneBack),
  ]) {
    group('with $name', () {
      for (final tab in ['/explore', '/bookings', '/listings', '/profile']) {
        testWidgets('from the bell on $tab', (tester) async {
          final world = PeerWorld();
          await world.openFirst(tester, tab);
          await tester.tap(find.byIcon(Icons.notifications_none).first);
          await settle(tester);
          expect(world.location, '/notifications');
          await back(tester);
          expect(world.location, tab);
        });
      }

      testWidgets('from a push while another screen is open', (tester) async {
        final world = PeerWorld();
        await world.open(tester, '/item-details/item-1');
        world.container(tester).read(pushControllerProvider).open(_push);
        await settle(tester);
        expect(world.location, '/notifications');
        await back(tester);
        expect(world.location, '/item-details/item-1');
      });

      testWidgets('from a push that starts the app', (tester) async {
        final world = PeerWorld();
        await tester.pumpWidget(world.app());
        world.container(tester).read(pushControllerProvider).open(_push);
        await settle(tester);
        await world.attach(tester);
        expect(world.location, '/notifications');
        await back(tester);
        expect(world.location, '/explore');
      });

      testWidgets('as the first screen, also after its settings', (
        tester,
      ) async {
        final world = PeerWorld();
        await world.openFirst(tester, '/notifications');
        await tester.tap(find.byTooltip('Push and e-mail settings'));
        await settle(tester);
        await back(tester);
        expect(world.location, '/notifications');
        await back(tester);
        expect(world.location, '/explore');
      });

      testWidgets('a conversation opened by a push', (tester) async {
        final world = PeerWorld(me: FakeData.ownerPrasantaId);
        await world.write(tester, 'Hello');
        await world.start(tester);
        world.container(tester).read(pushControllerProvider).open(
              const RemoteMessage(
                data: {
                  'notification_id': 'n2',
                  'event': 'conversation_message',
                  'conversation_id': 'fake-conversation-1',
                },
              ),
            );
        await settle(tester);
        expect(find.text('Hello'), findsOneWidget);
        await back(tester);
        expect(world.location, '/explore');
        // The same screen reached by a link, with nothing below it.
        await world.openFirst(tester, '/conversation/fake-conversation-1');
        await back(tester);
        expect(world.location, '/explore');
      });
    });
  }
}
