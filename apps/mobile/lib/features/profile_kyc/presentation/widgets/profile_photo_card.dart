import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../../shared/image_selector.dart';
import '../../../../shared/trust_summary.dart';
import '../../../item_details/application/booking_error_messages.dart';

/// Build 1.5: the user's profile photo (public: other users see it on listings and bookings) and their own
/// trust badges. Owner: Mohan.
class ProfilePhotoCard extends ConsumerStatefulWidget {
  const ProfilePhotoCard({required this.profile, super.key});

  final Profile profile;

  @override
  ConsumerState<ProfilePhotoCard> createState() => _ProfilePhotoCardState();
}

class _ProfilePhotoCardState extends ConsumerState<ProfilePhotoCard> {
  bool _busy = false;

  Future<void> _change() async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final photo =
          await ref.read(imageSelectorProvider).pick(PhotoSource.gallery);
      if (photo == null || !mounted) return;
      setState(() => _busy = true);
      await ref.read(trustRepositoryProvider).uploadAvatar(photo);
      ref.invalidate(userTrustProvider(widget.profile.id));
      messenger.showSnackBar(
        const SnackBar(content: Text('Profile photo saved.')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyBookingError(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(trustRepositoryProvider).removeAvatar();
      ref.invalidate(userTrustProvider(widget.profile.id));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyBookingError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final trust = ref.watch(userTrustProvider(widget.profile.id)).value;
    final legal = trust?.legalName;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            UserAvatar(
              name: widget.profile.fullName,
              url: trust?.avatarUrl,
              radius: 32,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.profile.fullName,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (legal != null)
                    Text(
                      'Name on your checked ID: $legal',
                      style: const TextStyle(color: BrandColors.textMuted),
                    ),
                  if (trust != null && trust.badges.isNotEmpty)
                    Text(
                      trust.badges.map(badgeLabel).join(' · '),
                      style: const TextStyle(color: BrandColors.success),
                    ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton.icon(
                        onPressed: _busy ? null : _change,
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: Text(_busy ? 'Uploading' : 'Change photo'),
                      ),
                      if (trust?.avatarUrl != null)
                        TextButton(
                          onPressed: _remove,
                          child: const Text('Remove'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
