import 'package:go_router/go_router.dart';

import 'presentation/chat_screen.dart';

/// Routes of the chat feature (Build 1.5; owner: Smaran, built by Mohan).
/// Aggregated by the app router, do not add paths anywhere else.
final List<RouteBase> chatRoutes = [
  GoRoute(
    path: '/chat/:id',
    builder: (context, state) =>
        ChatScreen(bookingId: state.pathParameters['id']!),
  ),
];
