import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../application/handover_providers.dart';
import 'widgets/evidence_picker.dart';

/// Records the return with photos: "no issues", or an issue with a short note. After an issue
/// the Renter can file a damage claim. Owner: Srijan.
class ReturnScreen extends ConsumerStatefulWidget {
  const ReturnScreen({required this.bookingId, super.key});

  final String bookingId;

  @override
  ConsumerState<ReturnScreen> createState() => _ReturnScreenState();
}

class _ReturnScreenState extends ConsumerState<ReturnScreen> {
  final TextEditingController _note = TextEditingController();
  List<String> _photos = const [];
  bool? _noIssues;
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  bool get _ready =>
      _photos.isNotEmpty &&
      _noIssues != null &&
      (_noIssues! || _note.text.trim().isNotEmpty);

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      await ref.read(renterHandoverRepositoryProvider).recordReturn(
            bookingId: widget.bookingId,
            photoPaths: _photos,
            noIssues: _noIssues!,
            note: _note.text.trim(),
          );
      ref.invalidate(handoverBookingsProvider);
      if (!mounted) return;
      if (_noIssues!) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Return recorded. Sapati settles it and your earning becomes due.',
            ),
          ),
        );
        await Navigator.of(context).maybePop();
        return;
      }
      final claim = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Return recorded with an issue'),
          content: const Text(
            'Sapati will look at it. Do you want to claim an amount for the '
            'damage now? You add photos of the damage and the amount.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(false),
              child: const Text('Not now'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(true),
              child: const Text('Report damage'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (claim == true) {
        context.pushReplacement('/handover/${widget.bookingId}/damage');
      } else {
        await Navigator.of(context).maybePop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyHandoverError(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Record the return')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Check the item with the Borrower present if you can. The photos '
            'are compared with the ones from the handover.',
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: EvidencePicker(
                bookingId: widget.bookingId,
                kind: EvidenceKind.returned,
                label: 'The item as it came back (1 to 5 photos)',
                onChanged: (paths) => setState(() => _photos = paths),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'How did it come back?',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('No issues'),
                selected: _noIssues == true,
                onSelected: (_) => setState(() => _noIssues = true),
              ),
              ChoiceChip(
                label: const Text('There is an issue'),
                selected: _noIssues == false,
                onSelected: (_) => setState(() => _noIssues = false),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _noIssues == false
                ? 'Damage, missing parts, or very dirty: describe it below.'
                : 'No issues means complete and in the same condition.',
            style: const TextStyle(color: BrandColors.textMuted),
          ),
          if (_noIssues == false) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'What is wrong?',
                hintText: 'For example: the lens is scratched.',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'Record return',
            loading: _busy,
            onPressed: _ready ? _submit : null,
          ),
        ],
      ),
    );
  }
}
