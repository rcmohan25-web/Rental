import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import 'friendly_errors.dart';
import 'safety_providers.dart';

const String _paysOutside = 'Asked to pay outside Sapati';

const List<String> _reasons = [
  'Misleading photos or description',
  _paysOutside,
  'Unsafe or illegal item',
  'Rude or threatening behaviour',
  'Other',
];

/// "Report this listing" or "Report this person". Exactly one of [itemId] and [userId].
/// In [peerToPeer] paying each other directly is normal, so that reason becomes a scam.
/// Shows a snack bar with the result.
Future<void> showReportDialog(
  BuildContext context,
  WidgetRef ref, {
  String? itemId,
  String? userId,
  String? targetName,
  bool peerToPeer = false,
}) async {
  assert((itemId == null) != (userId == null), 'one target');
  final reason = await showDialog<String>(
    context: context,
    builder: (_) => _ReportDialog(
      reasons: [
        for (final r in _reasons)
          peerToPeer && r == _paysOutside ? 'Looks like a scam' : r,
      ],
      title: itemId != null
          ? 'Report this listing'
          : 'Report ${targetName ?? 'this person'}',
    ),
  );
  if (reason == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    final repo = ref.read(reportRepositoryProvider);
    if (itemId != null) {
      await repo.reportItem(itemId: itemId, reason: reason);
    } else {
      await repo.reportUser(userId: userId!, reason: reason);
    }
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Thank you. Sapati will review your report.'),
      ),
    );
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          friendlyError(
            e,
            overrides: const {
              'NOT_ALLOWED': 'You cannot report your own listing or yourself.',
              'INVALID_VALUE':
                  'Please describe the problem in 5 to 500 characters.',
            },
          ),
        ),
      ),
    );
  }
}

class _ReportDialog extends StatefulWidget {
  const _ReportDialog({required this.title, required this.reasons});

  final List<String> reasons;
  final String title;

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  final TextEditingController _details = TextEditingController();
  String _reason = _reasons.first;
  String? _error;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  void _send() {
    final details = _details.text.trim();
    final text = details.isEmpty ? _reason : '$_reason: $details';
    if (_reason == 'Other' && details.length < 5) {
      setState(() => _error = 'Please describe the problem.');
      return;
    }
    if (text.length > 500) {
      setState(() => _error = 'Please keep it under 500 characters.');
      return;
    }
    Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final r in widget.reasons)
                  ChoiceChip(
                    label: Text(r),
                    selected: _reason == r,
                    onSelected: (_) => setState(() => _reason = r),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _details,
              maxLines: 3,
              maxLength: 400,
              decoration: InputDecoration(
                hintText: 'What happened? (optional unless "Other")',
                errorText: _error,
              ),
            ),
            const Text(
              'Only Sapati admins see reports. The person is not told who '
              'reported them.',
              style: TextStyle(fontSize: 12, color: BrandColors.textMuted),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _send, child: const Text('Send report')),
      ],
    );
  }
}
