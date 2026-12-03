import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_error_messages.dart';
import '../application/payout_proof_picker.dart';

/// What the admin entered for one payout or refund.
class PayoutInput {
  const PayoutInput(this.reference, this.proof);
  final String reference;
  final ImageUpload? proof;
}

/// Asks for the transfer reference (required) and an optional screenshot of the transfer.
/// Returns null when cancelled. Owner: Mohan (Build 0.7).
Future<PayoutInput?> askPayout(
  BuildContext context, {
  required String title,
}) {
  return showDialog<PayoutInput>(
    context: context,
    builder: (_) => _PayoutDialog(title: title),
  );
}

class _PayoutDialog extends ConsumerStatefulWidget {
  const _PayoutDialog({required this.title});

  final String title;

  @override
  ConsumerState<_PayoutDialog> createState() => _PayoutDialogState();
}

class _PayoutDialogState extends ConsumerState<_PayoutDialog> {
  final TextEditingController _reference = TextEditingController();
  ImageUpload? _proof;
  String? _error;
  bool _picking = false;

  @override
  void dispose() {
    _reference.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final proof = await ref.read(payoutProofPickerProvider).pick();
      if (proof != null && mounted) setState(() => _proof = proof);
    } catch (e) {
      if (mounted) setState(() => _error = adminErrorText(e));
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _reference,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Transfer reference',
                hintText: 'eSewa, Khalti or bank reference of the transfer',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _picking ? null : _pick,
                  icon: const Icon(Icons.attach_file),
                  label: Text(
                    _proof == null ? 'Attach screenshot' : 'Change screenshot',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _proof == null
                        ? 'Optional. Stored privately for admins.'
                        : _proof!.fileName,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: BrandColors.textMuted),
                  ),
                ),
                if (_proof != null)
                  IconButton(
                    tooltip: 'Remove screenshot',
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => _proof = null),
                  ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: BrandColors.danger)),
            ],
            const SizedBox(height: 8),
            const Text(
              HonestyTexts.payoutsRecorded,
              style: TextStyle(color: BrandColors.textMuted, fontSize: 13),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () {
            final text = _reference.text.trim();
            if (text.isEmpty) {
              setState(() => _error = 'Enter the transfer reference.');
              return;
            }
            Navigator.of(context).pop(PayoutInput(text, _proof));
          },
          child: const Text('Record as paid'),
        ),
      ],
    );
  }
}
