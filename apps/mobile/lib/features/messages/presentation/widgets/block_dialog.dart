import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../../application/message_errors.dart';
import '../../application/messages_providers.dart';

/// Blocks (after a question) or unblocks a person and shows the result. Returns whether it was done.
Future<bool> setPersonBlocked(
  BuildContext context,
  WidgetRef ref, {
  required String userId,
  required String name,
  required bool blocked,
}) async {
  if (blocked) {
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Block $name?'),
        content: const Text(
          'You cannot write to each other here any more, and neither can send '
          'the other a rental request. A running booking and its chat go on. '
          'You can unblock at any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: const Text('Block'),
          ),
        ],
      ),
    );
    if (sure != true || !context.mounted) return false;
  }
  final messenger = ScaffoldMessenger.of(context);
  try {
    await ref
        .read(conversationRepositoryProvider)
        .setBlocked(userId, blocked: blocked);
    if (context.mounted) ref.invalidate(blockedPeopleProvider);
    messenger.showSnackBar(
      successMessage('$name is ${blocked ? 'blocked' : 'unblocked'}.'),
    );
    return true;
  } catch (e) {
    messenger.showSnackBar(failureMessage(friendlyMessageError(e)));
    return false;
  }
}
