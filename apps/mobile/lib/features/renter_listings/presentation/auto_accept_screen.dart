import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../config/app_env.dart';
import '../../item_details/application/booking_error_messages.dart';
import '../application/listing_providers.dart';

/// Build 1.4: Renter auto-accept (instant booking). Owner: Srijan (built by Mohan).
final autoAcceptRepositoryProvider = Provider<AutoAcceptRepository>(
  (ref) => RentalBackend.autoAccept(),
);

final autoAcceptStatusProvider = FutureProvider.autoDispose<AutoAcceptStatus>(
  (ref) => ref.watch(autoAcceptRepositoryProvider).status(),
);

const Map<String, String> _blockerText = {
  'KYC_NOT_VERIFIED':
      'Your ID must be checked by Sapati before requests can be accepted '
          'automatically.',
  'GATEWAY_DISABLED':
      'Instant bookings are paid online with eSewa, which is switched off '
          'right now.',
  'TERMS_NOT_ACCEPTED':
      'Tick the renter terms once below. The tick covers every automatic '
          'acceptance under this version.',
};

/// One switch per listing plus "Apply to all". A request for an auto-accept listing goes straight to
/// payment when both IDs are verified; the Borrower then has a short time to pay with eSewa.
class AutoAcceptScreen extends ConsumerStatefulWidget {
  const AutoAcceptScreen({super.key});

  @override
  ConsumerState<AutoAcceptScreen> createState() => _AutoAcceptScreenState();
}

class _AutoAcceptScreenState extends ConsumerState<AutoAcceptScreen> {
  bool _ticked = false;
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(autoAcceptStatusProvider);
      ref.invalidate(myItemsProvider);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(friendlyBookingError(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(autoAcceptStatusProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Auto-accept requests')),
      body: status.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorState(
          message: friendlyBookingError(e),
          onRetry: () => ref.invalidate(autoAcceptStatusProvider),
        ),
        data: (s) => _body(context, s),
      ),
    );
  }

  Widget _body(BuildContext context, AutoAcceptStatus s) {
    final repo = ref.read(autoAcceptRepositoryProvider);
    final blocker = s.blocker;
    final anyOff = s.listings.any((l) => !l.autoAccept);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'With auto-accept, a request for a listing is accepted for you and '
          'goes straight to payment when both IDs are verified. The Borrower '
          'pays online with eSewa within ${s.holdMinutes ?? 30} minutes, or '
          'the dates are released. You still deliver and collect the item.',
        ),
        const SizedBox(height: 8),
        const StatusChip(
          label: HonestyTexts.gatewayTestMode,
          tone: StatusTone.warning,
        ),
        if (blocker != null) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_blockerText[blocker] ?? blocker),
            ),
          ),
        ],
        if (!s.termsAccepted && s.termsId != null) ...[
          const SizedBox(height: 12),
          Text(
            'Renter terms (version ${s.termsVersion ?? ''})',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Container(
            constraints: const BoxConstraints(maxHeight: 200),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(color: BrandColors.border),
              borderRadius: BorderRadius.circular(AppTheme.radius),
            ),
            child: SingleChildScrollView(child: Text(s.termsBody ?? '')),
          ),
          TermsCheckbox(
            value: _ticked,
            onChanged: (v) => setState(() => _ticked = v),
            label: 'I accept these renter terms for every request my '
                'listings accept automatically',
          ),
          PrimaryButton(
            label: 'Save my acceptance',
            loading: _busy,
            onPressed: _ticked
                ? () => _run(
                      () => repo.acceptStandingTerms(
                        termsId: s.termsId!,
                        appVersion: AppEnv.appVersion,
                      ),
                    )
                : null,
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text(
                'Your listings',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (s.listings.isNotEmpty)
              TextButton(
                onPressed: _busy || (anyOff && blocker != null)
                    ? null
                    : () => _run(
                          () => repo.setAutoAccept(enabled: anyOff),
                        ),
                child: Text(anyOff ? 'Apply to all' : 'Turn all off'),
              ),
          ],
        ),
        if (s.listings.isEmpty)
          const EmptyState(
            title: 'No listings yet',
            icon: Icons.inventory_2_outlined,
          )
        else
          for (final l in s.listings)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.title),
              subtitle: Text(l.status == 'active' ? 'Active' : l.status),
              value: l.autoAccept,
              onChanged: _busy || (!l.autoAccept && blocker != null)
                  ? null
                  : (v) => _run(
                        () => repo.setAutoAccept(itemId: l.itemId, enabled: v),
                      ),
            ),
      ],
    );
  }
}
