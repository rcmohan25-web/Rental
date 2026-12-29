import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../shared/app_status.dart';
import '../../../shared/back_to_explore.dart';
import '../../../shared/report_dialog.dart';
import '../../chat/presentation/widgets/message_bubble.dart';
import '../../chat/presentation/widgets/message_composer.dart';
import '../../chat/presentation/widgets/report_message_dialog.dart';
import '../application/message_errors.dart';
import '../application/messages_providers.dart';
import 'widgets/block_dialog.dart';
import 'widgets/peer_notice.dart';
import 'widgets/peer_terms_sheet.dart';

/// One Peer-to-Peer conversation. It stays open when the marketplace goes back to Managed Rental.
class ConversationScreen extends ConsumerStatefulWidget {
  const ConversationScreen({required this.conversationId, super.key});

  final String conversationId;

  @override
  ConsumerState<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends ConsumerState<ConversationScreen> {
  String? _lastSeen;

  ConversationRepository get _repo => ref.read(conversationRepositoryProvider);

  void _reload() => ref.invalidate(conversationProvider(widget.conversationId));

  Future<bool> _send(String body, String clientId, bool termsNeeded) async {
    try {
      String? termsId;
      if (termsNeeded) {
        final terms = await _repo.peerTerms();
        if (!terms.accepted) {
          if (!mounted) return false;
          termsId = await showPeerTermsSheet(context, terms);
          if (termsId == null || !mounted) return false;
        }
      }
      await _repo.send(
        widget.conversationId,
        body,
        termsId: termsId,
        appVersion:
            termsId == null ? null : ref.read(currentAppVersionProvider),
        clientId: clientId,
      );
      return true;
    } catch (e) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(friendlyMessageError(e))));
      // New terms, a block or a closed account: show what is true now.
      const stale = {
        'TERMS_NOT_ACCEPTED',
        'TERMS_VERSION_MISMATCH',
        'USER_BLOCKED',
        'INVALID_STATE',
        'ACCOUNT_RESTRICTED',
      };
      if (e is AppException && stale.contains(e.code)) _reload();
      return false;
    }
  }

  void _markReadIfNew(ConversationThread t) {
    final last = t.messages.lastOrNull;
    if (last == null || last.id == _lastSeen) return;
    _lastSeen = last.id;
    if (t.messages.any((m) => !m.mine && m.readAt == null)) {
      unawaited(_markRead());
    }
  }

  Future<void> _markRead() async {
    try {
      await _repo.markRead(widget.conversationId);
      if (mounted) ref.invalidate(unreadConversationsProvider);
    } catch (_) {
      // Best effort; the next open tries again.
    }
  }

  Future<void> _block(ConversationThread t) async {
    final done = await setPersonBlocked(
      context,
      ref,
      userId: t.otherUserId!,
      name: t.otherFirstName,
      blocked: !t.blockedByMe,
    );
    if (done && mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final thread = ref.watch(conversationProvider(widget.conversationId));
    final t = thread.value;
    return BackToExplore(
      child: Scaffold(
        appBar: AppBar(
          leading: backToExploreButton(context),
          title: Text(
            t == null || t.otherFirstName.isEmpty
                ? 'Conversation'
                : t.otherFirstName,
          ),
          actions: [
            if (t != null && t.otherUserId != null && !t.closed)
              PopupMenuButton<String>(
                tooltip: 'More',
                onSelected: (choice) => choice == 'block'
                    ? _block(t)
                    : showReportDialog(
                        context,
                        ref,
                        userId: t.otherUserId,
                        targetName: t.otherFirstName,
                        peerToPeer: true,
                      ),
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'report',
                    child: Text('Report this person'),
                  ),
                  PopupMenuItem(
                    value: 'block',
                    child: Text(
                      t.blockedByMe
                          ? 'Unblock this person'
                          : 'Block this person',
                    ),
                  ),
                ],
              ),
          ],
        ),
        body: thread.when(
          loading: () => const LoadingView(message: 'Loading messages'),
          error: (e, _) => ErrorState(
            message: friendlyMessageError(e),
            onRetry: _reload,
          ),
          data: (t) {
            _markReadIfNew(t);
            return SafeArea(
              child: Column(
                children: [
                  ListTile(
                    dense: true,
                    title: Text(
                      t.itemTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      t.iAmOwner ? 'Your listing' : 'Open the listing',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/item-details/${t.itemId}'),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: PeerNotice(),
                  ),
                  Expanded(
                    child: MessageBubbles(
                      messages: t.messages,
                      onReport: (m) => reportMessage(
                        context,
                        (reason) => _repo.report(m.id, reason),
                        example: 'rude, or looks like a scam',
                      ),
                    ),
                  ),
                  if (t.canSend)
                    MessageComposer(
                      onSend: (body, clientId) =>
                          _send(body, clientId, t.termsNeeded),
                    )
                  else
                    _ReadOnly(thread: t, onUnblock: () => _block(t)),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Why there is no message field.
class _ReadOnly extends StatelessWidget {
  const _ReadOnly({required this.thread, required this.onUnblock});

  final ConversationThread thread;
  final VoidCallback onUnblock;

  @override
  Widget build(BuildContext context) {
    final blocked = thread.blockedByMe && !thread.closed;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            thread.closed
                ? 'This account was deleted, so the conversation is read-only.'
                : blocked
                    ? 'You blocked ${thread.otherFirstName}. Neither of you can '
                        'write here.'
                    : 'You cannot write in this conversation right now.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: BrandColors.textMuted),
          ),
          if (blocked)
            TextButton(onPressed: onUnblock, child: const Text('Unblock')),
        ],
      ),
    );
  }
}
