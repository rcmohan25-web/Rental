import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../application/handover_providers.dart';
import 'widgets/evidence_picker.dart';

/// Handover of one booking (payment verified). The Renter checks the Borrower's original ID
/// against the verified name, photographs the item, the Borrower's face and the ID, ticks the
/// checklist and types the Borrower's six-digit code. Delivery cannot be recorded without all
/// of it. Owner: Srijan.
class HandoverScreen extends ConsumerStatefulWidget {
  const HandoverScreen({required this.bookingId, super.key});

  final String bookingId;

  @override
  ConsumerState<HandoverScreen> createState() => _HandoverScreenState();
}

class _HandoverScreenState extends ConsumerState<HandoverScreen> {
  final TextEditingController _code = TextEditingController();
  List<String> _itemPhotos = const [];
  List<String> _face = const [];
  List<String> _idPhoto = const [];
  final Map<String, bool> _checklist = {
    for (final key in HandoverChecklist.items.keys) key: false,
  };
  bool _busy = false;
  String? _codeError;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  bool get _ready =>
      _itemPhotos.isNotEmpty &&
      _face.length == 1 &&
      _idPhoto.length == 1 &&
      _checklist.values.every((v) => v) &&
      RegExp(r'^\d{6}$').hasMatch(_code.text.trim());

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _codeError = null;
    });
    try {
      await ref.read(renterHandoverRepositoryProvider).recordHandover(
            bookingId: widget.bookingId,
            code: _code.text.trim(),
            itemPhotoPaths: _itemPhotos,
            checklist: Map.of(_checklist),
            borrowerFacePath: _face.single,
            borrowerIdPhotoPath: _idPhoto.single,
          );
      ref
        ..invalidate(handoverBookingsProvider)
        ..invalidate(handoverCheckProvider(widget.bookingId));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('Handed over. Record the return when the item is back.'),
        ),
      );
      await Navigator.of(context).maybePop();
    } on HandoverCodeRejected catch (e) {
      ref.invalidate(handoverCheckProvider(widget.bookingId));
      if (!mounted) return;
      setState(
        () => _codeError = e.locked
            ? 'Locked after five wrong tries. Ask Sapati support to reset the '
                'code; the Borrower then sees a new one.'
            : 'Wrong code. ${e.attemptsLeft} '
                '${e.attemptsLeft == 1 ? 'try' : 'tries'} left.',
      );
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
    final check = ref.watch(handoverCheckProvider(widget.bookingId));
    return Scaffold(
      appBar: AppBar(title: const Text('Hand over the item')),
      body: check.when(
        loading: () => const LoadingView(message: 'Loading handover'),
        error: (e, _) => ErrorState(
          message: friendlyHandoverError(e),
          onRetry: () =>
              ref.invalidate(handoverCheckProvider(widget.bookingId)),
        ),
        data: (c) {
          if (c.used) {
            return const EmptyState(
              title: 'Already handed over',
              message: 'Record the return when the item is back.',
              icon: Icons.check_circle_outline,
            );
          }
          if (c.locked) {
            return const EmptyState(
              title: 'Handover code locked',
              message: 'Five wrong codes were typed. Ask Sapati support to '
                  'reset it; the Borrower then sees a new code in the app.',
              icon: Icons.lock_outline,
            );
          }
          return _form(context, c);
        },
      ),
    );
  }

  Widget _form(BuildContext context, HandoverCheck c) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(c.itemTitle, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '1. Check the Borrower',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                const Text('Verified name'),
                Text(
                  c.borrowerName.isEmpty ? 'Unknown' : c.borrowerName,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: BrandColors.navy,
                  ),
                ),
                const SizedBox(height: 4),
                StatusChip(
                  label: c.borrowerVerified
                      ? 'ID checked by Sapati'
                      : 'ID not verified: do not hand over',
                  tone: c.borrowerVerified
                      ? StatusTone.success
                      : StatusTone.danger,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Ask for the original ID. The name must match the name above. '
                  'If it does not, do not hand the item over and contact Sapati.',
                ),
                const SizedBox(height: 8),
                const Text(
                  HonestyTexts.idMisuseWarning,
                  style: TextStyle(color: BrandColors.textMuted),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '2. Photos (private, only Sapati admins see them)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                EvidencePicker(
                  bookingId: widget.bookingId,
                  kind: EvidenceKind.item,
                  label: 'The item now (1 to 5 photos)',
                  onChanged: (paths) => setState(() => _itemPhotos = paths),
                ),
                const SizedBox(height: 16),
                EvidencePicker(
                  bookingId: widget.bookingId,
                  kind: EvidenceKind.face,
                  label: "The Borrower's face",
                  max: 1,
                  allowGallery: false,
                  onChanged: (paths) => setState(() => _face = paths),
                ),
                const SizedBox(height: 16),
                EvidencePicker(
                  bookingId: widget.bookingId,
                  kind: EvidenceKind.idPhoto,
                  label: "The Borrower's original ID",
                  max: 1,
                  allowGallery: false,
                  onChanged: (paths) => setState(() => _idPhoto = paths),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '3. Checklist',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final entry in HandoverChecklist.items.entries)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _checklist[entry.key],
                    title: Text(entry.value),
                    onChanged: (v) =>
                        setState(() => _checklist[entry.key] = v ?? false),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '4. Handover code',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                const Text(
                  'The Borrower reads the six-digit code from their app when '
                  'they receive the item. Never accept it by message.',
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _code,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  style: const TextStyle(fontSize: 24, letterSpacing: 6),
                  decoration: InputDecoration(
                    labelText: 'Code from the Borrower',
                    helperText: '${c.attemptsLeft} '
                        '${c.attemptsLeft == 1 ? 'try' : 'tries'} left. It '
                        'locks after five wrong codes.',
                    errorText: _codeError,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: 'Record handover',
          icon: Icons.handshake_outlined,
          loading: _busy,
          onPressed: _ready && c.borrowerVerified ? _submit : null,
        ),
        if (!_ready) ...[
          const SizedBox(height: 8),
          const Text(
            'Add the item photos, the face and ID photos, tick every line and '
            'type the six-digit code.',
            textAlign: TextAlign.center,
            style: TextStyle(color: BrandColors.textMuted),
          ),
        ],
      ],
    );
  }
}
