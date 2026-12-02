import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

/// What the admin typed in [askCaseDecision].
typedef CaseDecisionInput = ({String note, int? amount});

/// Asks for the note of a case decision and, when [maxAmount] is given, an amount from 1 to
/// [maxAmount] (whole NPR). Returns null when cancelled. Owner: Mohan.
Future<CaseDecisionInput?> askCaseDecision(
  BuildContext context, {
  required String title,
  required String explanation,
  required String confirmLabel,
  int? maxAmount,
}) {
  return showDialog<CaseDecisionInput>(
    context: context,
    builder: (_) => _CaseDecisionDialog(
      title: title,
      explanation: explanation,
      confirmLabel: confirmLabel,
      maxAmount: maxAmount,
    ),
  );
}

class _CaseDecisionDialog extends StatefulWidget {
  const _CaseDecisionDialog({
    required this.title,
    required this.explanation,
    required this.confirmLabel,
    this.maxAmount,
  });

  final String title;
  final String explanation;
  final String confirmLabel;
  final int? maxAmount;

  @override
  State<_CaseDecisionDialog> createState() => _CaseDecisionDialogState();
}

class _CaseDecisionDialogState extends State<_CaseDecisionDialog> {
  final TextEditingController _note = TextEditingController();
  final TextEditingController _amount = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    _amount.dispose();
    super.dispose();
  }

  void _submit() {
    final note = _note.text.trim();
    if (note.isEmpty) {
      setState(() => _error = 'Write a note. It is kept in the audit log.');
      return;
    }
    final max = widget.maxAmount;
    int? amount;
    if (max != null) {
      amount = int.tryParse(_amount.text.replaceAll(',', '').trim());
      if (amount == null || amount < 1 || amount > max) {
        setState(
          () =>
              _error = 'Enter a whole amount from 1 to ${Formatters.npr(max)}.',
        );
        return;
      }
    }
    Navigator.of(context).pop((note: note, amount: amount));
  }

  @override
  Widget build(BuildContext context) {
    final max = widget.maxAmount;
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.explanation),
            const SizedBox(height: 12),
            if (max != null) ...[
              TextField(
                controller: _amount,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Amount from the deposit (NPR)',
                  helperText: 'At most ${Formatters.npr(max)} (the deposit).',
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _note,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Note (admins only, kept in the audit log)',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: BrandColors.danger)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _submit, child: Text(widget.confirmLabel)),
      ],
    );
  }
}
