import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../../shared/id_gate.dart';
import '../../../auth/application/auth_providers.dart';
import '../../../messages/application/messages_providers.dart';
import '../../../messages/presentation/widgets/peer_notice.dart';

/// Peer-to-Peer: the notice that Sapati does not handle money, and "Contact Owner".
class ContactOwnerSection extends ConsumerStatefulWidget {
  const ContactOwnerSection({required this.item, super.key});

  final Item item;

  @override
  ConsumerState<ContactOwnerSection> createState() =>
      _ContactOwnerSectionState();
}

class _ContactOwnerSectionState extends ConsumerState<ContactOwnerSection> {
  bool _opening = false;

  Future<void> _contact() async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final open = await _openConversation();
      if (!mounted) return;
      if (open != null) {
        await context.push('/conversation/$open');
        return;
      }
      if (!await ensureIdSubmitted(context, ref) || !mounted) return;
      await context.push('/messages/new/${widget.item.id}');
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  /// The conversation about this listing, when it is among the newest 100. An older one is no problem:
  /// the first message is then added to it by the server.
  Future<String?> _openConversation() async {
    try {
      final mine =
          await ref.read(conversationRepositoryProvider).list(limit: 100);
      return mine
          .where((c) => c.itemId == widget.item.id && !c.iAmOwner)
          .firstOrNull
          ?.id;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final own =
        ref.watch(authRepositoryProvider).currentUserId == widget.item.ownerId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PeerNotice(),
        const SizedBox(height: 16),
        if (own)
          const Text(
            'This is your listing. When somebody writes to you, it appears in '
            'Messages.',
          )
        else
          PrimaryButton(
            label: 'Contact Owner',
            icon: Icons.chat_bubble_outline,
            loading: _opening,
            onPressed: _contact,
          ),
      ],
    );
  }
}
