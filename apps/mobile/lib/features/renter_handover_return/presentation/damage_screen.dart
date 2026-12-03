import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../application/handover_providers.dart';
import 'widgets/evidence_picker.dart';

/// Damage claim after the return: what happened, photos and the amount. Sapati compares the
/// pickup and return photos and decides; only the deposit can be used. Owner: Srijan.
class DamageScreen extends ConsumerStatefulWidget {
  const DamageScreen({required this.bookingId, super.key});

  final String bookingId;

  @override
  ConsumerState<DamageScreen> createState() => _DamageScreenState();
}

class _DamageScreenState extends ConsumerState<DamageScreen> {
  final TextEditingController _description = TextEditingController();
  final TextEditingController _amount = TextEditingController();
  List<String> _photos = const [];
  bool _busy = false;

  @override
  void dispose() {
    _description.dispose();
    _amount.dispose();
    super.dispose();
  }

  int? get _claim => int.tryParse(_amount.text.trim());

  bool get _ready =>
      _photos.isNotEmpty &&
      _description.text.trim().isNotEmpty &&
      _claim != null &&
      _claim! >= 0;

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      await ref.read(renterHandoverRepositoryProvider).reportDamage(
            bookingId: widget.bookingId,
            description: _description.text.trim(),
            photoPaths: _photos,
            claimedAmount: _claim!,
          );
      ref.invalidate(handoverBookingsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Damage reported. Sapati will decide and tell you.'),
        ),
      );
      await Navigator.of(context).maybePop();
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
    final booking = ref.watch(handoverBookingProvider(widget.bookingId));
    final deposit = booking.maybeWhen(
      data: (r) => r?.booking.deposit,
      orElse: () => null,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Report damage')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            deposit == null
                ? 'Sapati compares the pickup and return photos and decides.'
                : 'Sapati compares the pickup and return photos and decides. '
                    'Sapati holds a deposit of ${Formatters.npr(deposit)} for '
                    'this booking.',
          ),
          const SizedBox(height: 8),
          const Text(
            'Deductions come only from the deposit. Anything above it is '
            'recorded as a claim to recover offline; the app charges nothing.',
            style: TextStyle(color: BrandColors.textMuted),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _description,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'What is damaged?',
              hintText: 'For example: the front glass is cracked.',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Amount you claim (NPR)',
              helperText: 'A fair repair or replacement cost.',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: EvidencePicker(
                bookingId: widget.bookingId,
                kind: EvidenceKind.damage,
                label: 'Photos of the damage (1 to 5)',
                onChanged: (paths) => setState(() => _photos = paths),
              ),
            ),
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'Send damage report',
            loading: _busy,
            onPressed: _ready ? _submit : null,
          ),
        ],
      ),
    );
  }
}
