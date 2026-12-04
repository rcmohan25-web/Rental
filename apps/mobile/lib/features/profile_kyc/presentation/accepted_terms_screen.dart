import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../shared/friendly_errors.dart';
import '../application/terms_history_providers.dart';

/// Every terms version the user ticked, newest first (Build 0.8). Opened from Profile (all bookings)
/// or from a booking (`?booking=<id>`). Each row opens the full text with "Save as PDF".
class AcceptedTermsScreen extends ConsumerWidget {
  const AcceptedTermsScreen({this.bookingId, super.key});

  final String? bookingId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(myAcceptedTermsProvider(bookingId));
    return Scaffold(
      appBar: AppBar(
        title: Text(
          bookingId == null ? 'Terms you accepted' : 'Terms of this booking',
        ),
      ),
      body: list.when(
        loading: () =>
            const LoadingView(message: 'Loading your accepted terms'),
        error: (e, _) => ErrorState(
          message: friendlyError(e),
          onRetry: () => ref.invalidate(myAcceptedTermsProvider(bookingId)),
        ),
        data: (rows) => rows.isEmpty
            ? const EmptyState(
                title: 'Nothing accepted yet',
                message:
                    'The Renter accepts the renter terms when accepting a request. '
                    'The Borrower accepts the borrower terms just before paying.',
                icon: Icons.description_outlined,
              )
            : RefreshIndicator(
                onRefresh: () async =>
                    ref.invalidate(myAcceptedTermsProvider(bookingId)),
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: Text(
                        HonestyTexts.tickIsAcceptance,
                        style: TextStyle(
                          fontSize: 12,
                          color: BrandColors.textMuted,
                        ),
                      ),
                    ),
                    for (final a in rows) _AcceptedTile(a),
                  ],
                ),
              ),
      ),
    );
  }
}

class _AcceptedTile extends StatelessWidget {
  const _AcceptedTile(this.a);

  final AcceptedTerms a;

  @override
  Widget build(BuildContext context) {
    final audience = a.terms.audience?.wire ?? 'general';
    return ListTile(
      leading: Icon(
        a.asRenter ? Icons.storefront_outlined : Icons.shopping_bag_outlined,
        color: BrandColors.navy,
      ),
      title: Text('${_capital(audience)} terms, version ${a.terms.version}'),
      subtitle: Text(
        '${a.itemTitle} (${Formatters.dateRange(a.startDate, a.endDate)})\n'
        'Accepted as ${a.asRenter ? 'Renter' : 'Borrower'} on '
        '${Formatters.dateTime(a.acceptedAt.toLocal())}'
        '${a.archived ? '\nA newer version exists; this booking keeps this one.' : ''}',
      ),
      isThreeLine: true,
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push('/profile/terms/view', extra: a),
    );
  }
}

String _capital(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
