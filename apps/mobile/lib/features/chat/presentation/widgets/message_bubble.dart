import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

/// The messages of a booking chat or a Peer-to-Peer conversation, newest at the bottom. Long-press a
/// message from the other person to report it.
class MessageBubbles extends StatelessWidget {
  const MessageBubbles({
    required this.messages,
    required this.onReport,
    super.key,
  });

  /// Oldest first.
  final List<ChatMessage> messages;
  final ValueChanged<ChatMessage> onReport;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.all(12),
      itemCount:
          messages.length + (messages.length >= chatMessageLimit ? 1 : 0),
      itemBuilder: (context, i) {
        if (i == messages.length) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'Only the newest $chatMessageLimit messages are shown.',
              textAlign: TextAlign.center,
              style: TextStyle(color: BrandColors.textMuted),
            ),
          );
        }
        final m = messages[messages.length - 1 - i];
        return _Bubble(
          message: m,
          onLongPress: m.mine || m.hidden ? null : () => onReport(m),
        );
      },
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
