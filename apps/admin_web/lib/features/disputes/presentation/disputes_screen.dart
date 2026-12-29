import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../application/case_providers.dart';
import 'widgets/case_card.dart';

/// The two queues an admin watches after payment: bookings that need a decision (damage,
/// return issue, Renter concern, late or overdue, in dispute) and bookings around the
/// handover (codes, locked codes). Open a card to decide.
class DisputesScreen extends ConsumerStatefulWidget {
  const DisputesScreen({super.key});

  @override
  ConsumerState<DisputesScreen> createState() => _DisputesScreenState();
}

class _DisputesScreenState extends ConsumerState<DisputesScreen> {
  CaseQueue _queue = CaseQueue.disputes;

  static const Map<CaseQueue, String> _labels = {
    CaseQueue.disputes: 'Needs a decision',
    CaseQueue.handover: 'Handover and codes',
  };

  @override
  Widget build(BuildContext context) {
    final cases = ref.watch(adminCasesProvider(_queue));
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Disputes',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Reload',
                icon: const Icon(Icons.refresh),
                onPressed: () => ref.invalidate(adminCasesProvider(_queue)),
              ),
            ],
          ),
          const Text(
            'Compare the pickup and return photos, read the Renter concern and '
            'the damage claim, then decide. Every decision needs a note and is '
            'audited. ${HonestyTexts.legalOffline}',
            style: TextStyle(color: BrandColors.textMuted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final entry in _labels.entries)
                ChoiceChip(
                  label: Text(entry.value),
                  selected: entry.key == _queue,
                  onSelected: (_) => setState(() => _queue = entry.key),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: cases.when(
              loading: () => const LoadingView(message: 'Loading cases'),
              error: (e, _) => ErrorState(
                onRetry: () => ref.invalidate(adminCasesProvider(_queue)),
              ),
              data: (list) => list.isEmpty
                  ? EmptyState(
                      title: _queue == CaseQueue.disputes
                          ? 'No open cases'
                          : 'No handovers waiting',
                      message: _queue == CaseQueue.disputes
                          ? 'Returns with an issue, late or overdue items and '
                              'disputes appear here.'
                          : 'Bookings with a verified payment appear here until '
                              'the item comes back.',
                      icon: Icons.gavel_outlined,
                    )
                  : PagedListView(
                      page: list,
                      onMore: () => ref
                          .read(adminCasesProvider(_queue).notifier)
                          .loadMore(),
                      itemBuilder: (context, item) => CaseCard(
                        item: item,
                        onOpen: () =>
                            context.go('/disputes/${item.booking.id}'),
                        trailing: Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () =>
                                context.go('/disputes/${item.booking.id}'),
                            icon: const Icon(Icons.open_in_new),
                            label: const Text('Open case'),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
