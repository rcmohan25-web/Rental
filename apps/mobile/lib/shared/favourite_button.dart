import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import 'friendly_errors.dart';
import 'safety_providers.dart';

/// Heart button that saves or removes one listing. Owner: Mohan (Build 0.7).
class FavouriteButton extends ConsumerStatefulWidget {
  const FavouriteButton({required this.itemId, super.key});

  final String itemId;

  @override
  ConsumerState<FavouriteButton> createState() => _FavouriteButtonState();
}

class _FavouriteButtonState extends ConsumerState<FavouriteButton> {
  bool _busy = false;

  Future<void> _toggle() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final saved =
          await ref.read(favouriteRepositoryProvider).toggle(widget.itemId);
      ref
        ..invalidate(favouriteIdsProvider)
        ..invalidate(favouriteItemsProvider);
      messenger.showSnackBar(
        SnackBar(
          content: Text(saved ? 'Saved to your list.' : 'Removed from saved.'),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final saved = ref.watch(favouriteIdsProvider).maybeWhen(
          data: (ids) => ids.contains(widget.itemId),
          orElse: () => false,
        );
    return IconButton(
      tooltip: saved ? 'Remove from saved' : 'Save',
      onPressed: _busy ? null : _toggle,
      icon: Icon(
        saved ? Icons.favorite : Icons.favorite_border,
        color: saved ? BrandColors.hotPink : null,
      ),
    );
  }
}
