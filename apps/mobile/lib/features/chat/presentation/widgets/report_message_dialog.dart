import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../../../item_details/application/booking_error_messages.dart';

/// Asks what is wrong with a message, sends it with [report] and shows the result.
Future<void> reportMessage(
  BuildContext context,
  Future<void> Function(String reason) report, {
  required String example,
}) async {
  final reason = await showDialog<String>(
    context: context,
    builder: (_) => _ReportMessageDialog(example),
  );
  if (reason == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await report(reason);
    messenger.showSnackBar(
      successMessage('Reported. Sapati will check it.'),
    );
  } catch (e) {
    messenger.showSnackBar(failureMessage(friendlyBookingError(e)));
  }
}

class _ReportMessageDialog extends StatefulWidget {
  const _ReportMessageDialog(this.example);

  final String example;

  @override
  State<_ReportMessageDialog> createState() => _ReportMessageDialogState();
}

class _ReportMessageDialogState extends State<_ReportMessageDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Report this message?'),
      content: TextField(
        controller: _reason,
        maxLength: 500,
        decoration: InputDecoration(
          labelText: 'What is wrong?',
          hintText: 'For example: ${widget.example}',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_reason.text),
          child: const Text('Report'),
        ),
      ],
    );
  }
}
