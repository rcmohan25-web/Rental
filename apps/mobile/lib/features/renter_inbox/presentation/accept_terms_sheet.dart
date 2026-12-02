import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../application/inbox_providers.dart';

/// The renter terms with the tick, shown right after the Renter taps Accept. Returns the id of
/// the terms version that was ticked, or null when closed. The accept button stays disabled
/// until the box is ticked; the server checks the tick and the version again.
Future<String?> showAcceptTermsSheet(BuildContext context, String bookingId) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _AcceptTermsSheet(bookingId: bookingId),
  );
}

class _AcceptTermsSheet extends ConsumerStatefulWidget {
  const _AcceptTermsSheet({required this.bookingId});

  final String bookingId;

  @override
  ConsumerState<_AcceptTermsSheet> createState() => _AcceptTermsSheetState();
}

class _AcceptTermsSheetState extends ConsumerState<_AcceptTermsSheet> {
  bool _accepted = false;

  @override
  Widget build(BuildContext context) {
    final terms = ref.watch(renterTermsProvider(widget.bookingId));
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: terms.when(
          loading: () => const SizedBox(height: 160, child: LoadingView()),
          error: (e, _) => ErrorState(
            message: friendlyInboxError(e),
            onRetry: () =>
                ref.invalidate(renterTermsProvider(widget.bookingId)),
          ),
          data: (t) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Renter terms (version ${t.version})',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.4,
                ),
                child: SingleChildScrollView(child: Text(t.body)),
              ),
              const SizedBox(height: 8),
              TermsCheckbox(
                value: _accepted,
                onChanged: (v) => setState(() => _accepted = v),
                label: 'I have read and accept the renter terms',
              ),
              const SizedBox(height: 8),
              PrimaryButton(
                label: 'Accept request',
                onPressed:
                    _accepted ? () => Navigator.of(context).pop(t.id) : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
