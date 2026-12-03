import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../../shared/image_selector.dart';
import '../../application/handover_providers.dart';

class _Slot {
  _Slot(this.bytes);

  final Uint8List bytes;
  String? path;
  bool failed = false;
}

/// Takes evidence photos and uploads each one at once to the private bucket, so a wrong
/// handover code never needs new uploads. Reports the uploaded paths through [onChanged].
/// Owner: Srijan.
class EvidencePicker extends ConsumerStatefulWidget {
  const EvidencePicker({
    required this.bookingId,
    required this.kind,
    required this.label,
    required this.onChanged,
    this.max = 5,
    this.frontCamera = false,
    this.allowGallery = true,
    super.key,
  });

  final String bookingId;
  final EvidenceKind kind;
  final String label;
  final ValueChanged<List<String>> onChanged;
  final int max;
  final bool frontCamera;

  /// False for the Borrower's face and ID: those must be taken now, with the camera.
  final bool allowGallery;

  @override
  ConsumerState<EvidencePicker> createState() => _EvidencePickerState();
}

class _EvidencePickerState extends ConsumerState<EvidencePicker> {
  final List<_Slot> _slots = [];
  bool _picking = false;

  void _report() => widget.onChanged([
        for (final s in _slots)
          if (s.path != null) s.path!,
      ]);

  Future<void> _upload(_Slot slot) async {
    setState(() => slot.failed = false);
    try {
      slot.path =
          await ref.read(renterHandoverRepositoryProvider).uploadEvidence(
                widget.bookingId,
                ImageUpload(bytes: slot.bytes),
                widget.kind,
              );
    } catch (e) {
      slot.failed = true;
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyHandoverError(e))));
      }
    }
    if (mounted) setState(() {});
    _report();
  }

  Future<void> _pick(PhotoSource source) async {
    setState(() => _picking = true);
    try {
      final photo = await ref
          .read(imageSelectorProvider)
          .pick(source, frontCamera: widget.frontCamera);
      if (photo == null || !mounted) return;
      final slot = _Slot(photo.bytes);
      setState(() => _slots.add(slot));
      await _upload(slot);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyHandoverError(e))));
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final full = _slots.length >= widget.max;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final slot in _slots)
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(
                      slot.bytes,
                      width: 88,
                      height: 88,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox(
                        width: 88,
                        height: 88,
                        child: ColoredBox(
                          color: BrandColors.border,
                          child: Icon(Icons.image_outlined),
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: Center(
                      child: slot.path != null
                          ? const Icon(
                              Icons.cloud_done,
                              color: BrandColors.success,
                            )
                          : slot.failed
                              ? IconButton(
                                  tooltip: 'Upload again',
                                  icon: const Icon(
                                    Icons.refresh,
                                    color: BrandColors.danger,
                                  ),
                                  onPressed: () => _upload(slot),
                                )
                              : const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    right: 0,
                    child: IconButton(
                      tooltip: 'Remove',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        setState(() => _slots.remove(slot));
                        _report();
                      },
                    ),
                  ),
                ],
              ),
          ],
        ),
        if (!full) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _picking ? null : () => _pick(PhotoSource.camera),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Take photo'),
              ),
              if (widget.allowGallery)
                OutlinedButton.icon(
                  onPressed: _picking ? null : () => _pick(PhotoSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Gallery'),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
