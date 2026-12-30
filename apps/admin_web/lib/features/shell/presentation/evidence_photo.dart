import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

/// One private evidence photo (signed URL). Tap to open it large. Used by the case screens.
class EvidencePhoto extends StatelessWidget {
  const EvidencePhoto({
    required this.url,
    required this.label,
    this.size = 140,
    super.key,
  });

  final String url;
  final String label;
  final double size;

  Widget _broken() => const ColoredBox(
        color: BrandColors.border,
        child: Center(child: Icon(Icons.broken_image_outlined)),
      );

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            button: true,
            label: 'Open photo: $label',
            child: InkWell(
              onTap: url.isEmpty
                  ? null
                  : () => showDialog<void>(
                        context: context,
                        builder: (_) => Dialog(
                          child: InteractiveViewer(
                            child: Image.network(
                              url,
                              errorBuilder: (_, __, ___) => const Padding(
                                padding: EdgeInsets.all(48),
                                child: Text('Link expired. Reload the case.'),
                              ),
                            ),
                          ),
                        ),
                      ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: size,
                  height: size,
                  child: url.isEmpty
                      ? _broken()
                      : Image.network(
                          url,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => _broken(),
                        ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: BrandColors.textMuted),
          ),
        ],
      ),
    );
  }
}

/// A row of evidence photos that wraps on narrow screens.
class EvidenceStrip extends StatelessWidget {
  const EvidenceStrip({required this.photos, super.key});

  /// Label and URL of each photo.
  final List<({String label, String url})> photos;

  @override
  Widget build(BuildContext context) {
    if (photos.isEmpty) {
      return const Text(
        'No photos.',
        style: TextStyle(color: BrandColors.textMuted),
      );
    }
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (final p in photos) EvidencePhoto(url: p.url, label: p.label),
      ],
    );
  }
}
