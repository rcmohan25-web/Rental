import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../../../shared/app_status.dart';
import '../../../shared/back_to_explore.dart';
import '../../../shared/marketplace_mode.dart';
import '../../chat/presentation/widgets/message_composer.dart';
import '../../item_details/application/item_details_provider.dart';
import '../application/message_errors.dart';
import '../application/messages_providers.dart';
import 'widgets/peer_notice.dart';
import 'widgets/peer_terms_sheet.dart';

/// The Renter's first message about a listing. Nothing exists on the server until it is sent; then the
/// conversation takes this screen's place.
class ContactOwnerScreen extends ConsumerStatefulWidget {
  const ContactOwnerScreen({required this.itemId, super.key});

  final String itemId;

  @override
  ConsumerState<ContactOwnerScreen> createState() => _ContactOwnerScreenState();
}

class _ContactOwnerScreenState extends ConsumerState<ContactOwnerScreen> {
  bool _modeChanged = false;

  Future<bool> _send(String body, String clientId) async {
    final repo = ref.read(conversationRepositoryProvider);
    try {
      final terms = await repo.peerTerms();
      String? termsId;
      if (!terms.accepted) {
        if (!mounted) return false;
        termsId = await showPeerTermsSheet(context, terms);
        if (termsId == null) return false;
      }
      final started = await repo.start(
        itemId: widget.itemId,
        body: body,
        termsId: termsId,
        appVersion:
            termsId == null ? null : ref.read(currentAppVersionProvider),
        clientId: clientId,
      );
      if (mounted) {
        context.pushReplacement('/conversation/${started.conversationId}');
      }
      return true;
    } catch (e) {
      if (!mounted) return false;
      if (isModeNotActive(e)) {
        ref
          ..invalidate(marketplaceModeProvider)
          ..invalidate(listingModeProvider(widget.itemId));
        setState(() => _modeChanged = true);
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyMessageError(e))));
      }
      return false;
    }
  }

  void _toListing() => context.canPop()
      ? context.pop()
      : context.go('/item-details/${widget.itemId}');

  @override
  Widget build(BuildContext context) {
    final details = ref.watch(itemDetailsProvider(widget.itemId));
    return BackToExplore(
      child: Scaffold(
        appBar: AppBar(
          leading: backToExploreButton(context),
          title: const Text('Contact Owner'),
        ),
        body: _modeChanged
            ? EmptyState(
                title: 'Renting works through Sapati again',
                message: 'This changed while you were writing, so your message '
                    'was not sent. You can send a rental request from the '
                    'listing.',
                icon: Icons.sync_alt,
                action: SecondaryButton(
                  label: 'Back to the listing',
                  onPressed: _toListing,
                ),
              )
            : details.when(
                loading: () => const LoadingView(message: 'Loading item'),
                error: (_, __) => ErrorState(
                  onRetry: () =>
                      ref.invalidate(itemDetailsProvider(widget.itemId)),
                ),
                data: (data) {
                  final item = data.item;
                  if (item == null) {
                    return ErrorState(
                      message:
                          data.errorMessage ?? 'This item is not available.',
                      onRetry: () =>
                          ref.invalidate(itemDetailsProvider(widget.itemId)),
                    );
                  }
                  final owner = item.ownerFirstName ?? 'the Owner';
                  return SafeArea(
                    child: Column(
                      children: [
                        Expanded(
                          child: ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              Text(
                                item.title,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Asking price per day: '
                                '${Formatters.npr(item.dailyPrice)}',
                                style: const TextStyle(
                                  color: BrandColors.textMuted,
                                ),
                              ),
                              const SizedBox(height: 16),
                              const PeerNotice(),
                              const SizedBox(height: 16),
                              Text(
                                'Tell $owner when you need the item and where '
                                'you can meet.',
                              ),
                            ],
                          ),
                        ),
                        MessageComposer(
                          hintText: 'Write to $owner',
                          onSend: _send,
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}
