import 'package:go_router/go_router.dart';

import 'presentation/blocked_people_screen.dart';
import 'presentation/contact_owner_screen.dart';
import 'presentation/conversation_screen.dart';
import 'presentation/messages_screen.dart';

/// Routes of the messages feature (Peer-to-Peer).
/// Aggregated by the app router, do not add paths anywhere else.
final List<RouteBase> messagesRoutes = [
  GoRoute(
    path: '/messages',
    builder: (context, state) => const MessagesScreen(),
  ),
  GoRoute(
    path: '/messages/blocked',
    builder: (context, state) => const BlockedPeopleScreen(),
  ),
  GoRoute(
    path: '/messages/new/:itemId',
    builder: (context, state) =>
        ContactOwnerScreen(itemId: state.pathParameters['itemId']!),
  ),
  GoRoute(
    path: '/conversation/:id',
    builder: (context, state) =>
        ConversationScreen(conversationId: state.pathParameters['id']!),
  ),
];
