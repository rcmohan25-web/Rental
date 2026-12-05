import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

/// Build 1.1. Owner: Mohan (shared). The item photos recorded at pickup and
/// at return, shown to both parties of a booking. The Borrower's face and ID
/// photos are never part of it (admins only).
final handoverPhotosRepositoryProvider = Provider<HandoverPhotosRepository>(
  (ref) => RentalBackend.handoverPhotos(),
);

final handoverPhotosProvider =
    FutureProvider.autoDispose.family<List<HandoverPhotoSet>, String>(
  (ref, bookingId) =>
      ref.watch(handoverPhotosRepositoryProvider).photos(bookingId),
);

/// Statuses that can have recorded handover photos.
bool hasHandoverPhotos(BookingStatus status) =>
    status == BookingStatus.handedOver ||
    status == BookingStatus.returned ||
    status == BookingStatus.disputed ||
    status == BookingStatus.completed;

/// Nothing while loading or when no photo was recorded; a quiet retry line on
/// error (the photos are extra evidence, never a blocker).
class HandoverPhotosSection extends ConsumerWidget {
  const HandoverPhotosSection({required this.bookingId, super.key});

  final String bookingId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photos = ref.watch(handoverPhotosProvider(bookingId));
    return photos.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => TextButton.icon(
        onPressed: () => ref.invalidate(handoverPhotosProvider(bookingId)),
        icon: const Icon(Icons.refresh),
        label: const Text('Could not load the handover photos. Retry'),
      ),
      data: (sets) {
        final withPhotos = [
          for (final s in sets)
            if (s.urls.isNotEmpty) s,
        ];
        if (withPhotos.isEmpty) return const SizedBox.shrink();
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Handover photos',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                const Text(
                  'The item as it was recorded. Both of you see the same '
                  'photos.',
                  style: TextStyle(color: BrandColors.textMuted),
                ),
                for (final set in withPhotos) ...[
                  const SizedBox(height: 12),
                  Text(
                    '${set.isPickup ? 'At pickup' : 'At return'}, '
                    '${Formatters.dateTime(set.recordedAt.toLocal())}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 88,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: set.urls.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (context, i) => _Thumb(
                        url: set.urls[i],
                        onTap: () => _open(context, set.urls[i]),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  void _open(BuildContext context, String url) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(12),
        child: InteractiveViewer(
          child: CachedNetworkImage(imageUrl: url, fit: BoxFit.contain),
        ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.url, required this.onTap});

  final String url;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Open handover photo',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: CachedNetworkImage(
            imageUrl: url,
            width: 88,
            height: 88,
            fit: BoxFit.cover,
            errorWidget: (_, __, ___) => const SizedBox(
              width: 88,
              height: 88,
              child: ColoredBox(
                color: BrandColors.border,
                child: Icon(Icons.image_not_supported_outlined),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
