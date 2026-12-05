import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../item_details/application/booking_error_messages.dart';
import '../../item_details/application/idempotency.dart';
import '../application/chat_providers.dart';

/// Build 1.5: the chat of one booking, open from the request on. Until the payment is verified the
/// server hides phone numbers, e-mail addresses and links. Long-press a message from the other person to
/// report it. Owner: Smaran (built by Mohan).
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({required this.bookingId, super.key});

  final String bookingId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _text = TextEditingController();
  bool _sending = false;
  int _seen = -1;

  // One client id per message: a retry after a lost answer sends once.
  String _clientId = generateIdempotencyKey();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(chatRepositoryProvider)
          .send(widget.bookingId, body, clientId: _clientId);
      _text.clear();
      _clientId = generateIdempotencyKey();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(friendlyBookingError(e))));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _report(ChatMessage m) async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Report this message?'),
        content: TextField(
          controller: reason,
          maxLength: 500,
          decoration: const InputDecoration(
            labelText: 'What is wrong?',
            hintText: 'For example: asks me to pay outside the app',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: const Text('Report'),
          ),
        ],
      ),
    );
    final text = reason.text;
    reason.dispose();
    if (ok != true || !mounted) return;
    try {
      await ref.read(chatRepositoryProvider).report(m.id, text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Reported. Sapati will check it.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(friendlyBookingError(e))));
    }
  }

  void _markReadIfNew(ChatThread t) {
    final count = t.messages.length;
    if (count == _seen || t.unreadFromOther == 0) {
      _seen = count;
      return;
    }
    _seen = count;
    unawaited(_markRead());
  }

  Future<void> _markRead() async {
    try {
      await ref.read(chatRepositoryProvider).markRead(widget.bookingId);
      if (mounted) ref.invalidate(unreadMessagesProvider);
    } catch (_) {
      // Read receipts are best effort; the next open tries again.
    }
  }

  @override
  Widget build(BuildContext context) {
    final thread = ref.watch(chatThreadProvider(widget.bookingId));
    return Scaffold(
      appBar: AppBar(title: const Text('Chat')),
      body: thread.when(
        loading: () => const LoadingView(message: 'Loading messages'),
        error: (e, _) => ErrorState(
          message: friendlyBookingError(e),
          onRetry: () => ref.invalidate(chatThreadProvider(widget.bookingId)),
        ),
        data: (t) {
          _markReadIfNew(t);
          return SafeArea(
            child: Column(
              children: [
                if (t.masking)
                  Container(
                    width: double.infinity,
                    color: BrandColors.background,
                    padding: const EdgeInsets.all(12),
                    child: const Text(
                      HonestyTexts.chatMasking,
                      style: TextStyle(color: BrandColors.textMuted),
                    ),
                  ),
                Expanded(
                  child: t.messages.isEmpty
                      ? const EmptyState(
                          title: 'No messages yet',
                          message: 'Ask about the item, the dates or the '
                              'delivery time.',
                          icon: Icons.chat_bubble_outline,
                        )
                      : ListView.builder(
                          reverse: true,
                          padding: const EdgeInsets.all(12),
                          itemCount: t.messages.length,
                          itemBuilder: (context, i) {
                            final m = t.messages[t.messages.length - 1 - i];
                            return _Bubble(
                              message: m,
                              onLongPress:
                                  m.mine || m.hidden ? null : () => _report(m),
                            );
                          },
                        ),
                ),
                if (t.canSend)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _text,
                            minLines: 1,
                            maxLines: 4,
                            maxLength: 1000,
                            textInputAction: TextInputAction.newline,
                            decoration: const InputDecoration(
                              hintText: 'Write a message',
                              counterText: '',
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Send',
                          onPressed: _sending ? null : _send,
                          icon: const Icon(
                            Icons.send,
                            color: BrandColors.hotPink,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'This request is closed, so the chat is read-only.',
                      style: TextStyle(color: BrandColors.textMuted),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, this.onLongPress});

  final ChatMessage message;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final mine = message.mine;
    final local = message.createdAt.toLocal();
    final time = TimeOfDay.fromDateTime(local).format(context);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.78,
          ),
          decoration: BoxDecoration(
            color: mine ? BrandColors.navy : BrandColors.surface,
            border: Border.all(color: BrandColors.border),
            borderRadius: BorderRadius.circular(AppTheme.radius),
          ),
          child: Column(
            crossAxisAlignment:
                mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              Text(
                message.body,
                style: TextStyle(
                  color: mine ? BrandColors.surface : BrandColors.textPrimary,
                  fontStyle:
                      message.hidden ? FontStyle.italic : FontStyle.normal,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                [
                  time,
                  if (message.masked) 'details hidden',
                  if (mine && message.readAt != null) 'read',
                ].join(' · '),
                style: TextStyle(
                  fontSize: 11,
                  color: mine ? BrandColors.border : BrandColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
