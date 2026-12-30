import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../../../item_details/application/idempotency.dart';

/// The field and the send button under a chat.
class MessageComposer extends StatefulWidget {
  const MessageComposer({
    required this.onSend,
    this.hintText = 'Write a message',
    super.key,
  });

  /// Sends the text and answers whether it was sent. It shows its own error. The client id stays the same
  /// when the same text is sent again, so a retry after a lost answer arrives once.
  final Future<bool> Function(String body, String clientId) onSend;
  final String hintText;

  @override
  State<MessageComposer> createState() => _MessageComposerState();
}

class _MessageComposerState extends State<MessageComposer> {
  final _text = TextEditingController();
  bool _sending = false;
  String _clientId = '';
  String? _tried;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty || _sending) return;
    if (body != _tried) {
      _tried = body;
      _clientId = generateIdempotencyKey();
    }
    setState(() => _sending = true);
    final sent = await widget.onSend(body, _clientId);
    if (!mounted) return;
    if (sent) {
      _text.clear();
      _tried = null;
    }
    setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _text,
              // What is typed while a message is on its way would be lost.
              readOnly: _sending,
              minLines: 1,
              maxLines: 4,
              maxLength: 1000,
              textInputAction: TextInputAction.newline,
              decoration: InputDecoration(
                hintText: widget.hintText,
                counterText: '',
              ),
            ),
          ),
          IconButton(
            tooltip: 'Send',
            onPressed: _sending ? null : _send,
            icon: const Icon(Icons.send, color: BrandColors.pinkStrong),
          ),
        ],
      ),
    );
  }
}
