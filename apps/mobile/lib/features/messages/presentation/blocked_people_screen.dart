import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../application/message_errors.dart';
import '../application/messages_providers.dart';
import 'widgets/block_dialog.dart';

/// Everybody the signed-in person blocked, with "Unblock".
class BlockedPeopleScreen extends ConsumerWidget {
  const BlockedPeopleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Blocked people')),
      body: ref.watch(blockedPeopleProvider).when(
            loading: () => const LoadingView(message: 'Loading'),
            error: (e, _) => ErrorState(
              message: friendlyMessageError(e),
              onRetry: () => ref.invalidate(blockedPeopleProvider),
            ),
            data: (people) => people.isEmpty
                ? const EmptyState(
                    title: 'Nobody is blocked',
                    message: 'You can block a person from the menu of a '
                        'conversation.',
                    icon: Icons.block,
                  )
                : ListView(
                    children: [
                      for (final p in people)
                        ListTile(
                          leading: const Icon(Icons.person_off_outlined),
                          title: Text(p.firstName),
                          subtitle: Text(
                            'Blocked on '
                            '${Formatters.date(p.blockedAt.toLocal())}',
                          ),
                          trailing: TextButton(
                            onPressed: () => setPersonBlocked(
                              context,
                              ref,
                              userId: p.userId,
                              name: p.firstName,
                              blocked: false,
                            ),
                            child: const Text('Unblock'),
                          ),
                        ),
                    ],
                  ),
          ),
    );
  }
}
