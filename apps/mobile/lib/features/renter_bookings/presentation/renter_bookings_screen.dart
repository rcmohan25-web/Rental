import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../shared/messages_button.dart';
import '../../../shared/notification_bell.dart';
import '../application/booking_providers.dart';
import '../application/next_step.dart';

/// My bookings: every request with its status and the next step. Updates live.
class RenterBookingsScreen extends ConsumerWidget {
  const RenterBookingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookings = ref.watch(myBookingsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('My bookings'),
        actions: const [MessagesButton(), NotificationBell()],
      ),
      body: bookings.when(
        // Keep the list on the screen while a longer one loads.
        skipLoadingOnReload: true,
        loading: () => const LoadingView(message: 'Loading your bookings'),
        error: (e, _) => ErrorState(
          onRetry: () => ref.invalidate(myBookingsProvider),
        ),
        data: (list) => list.isEmpty
            ? EmptyState(
                title: 'No bookings yet',
                message: 'Find an item in Explore and send a request.',
                icon: Icons.receipt_long_outlined,
                action: SecondaryButton(
                  label: 'Go to Explore',
                  onPressed: () => context.go('/explore'),
                ),
              )
            : PagedListView(
                page: bookings.isLoading ? list.waiting() : list,
                onMore: () => ref.read(myBookingsLimitProvider.notifier).more(),
                padding: const EdgeInsets.all(16),
                itemBuilder: (context, item) => _BookingCard(booking: item),
              ),
      ),
    );
  }
}

class _BookingCard extends ConsumerWidget {
  const _BookingCard({required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = ref
        .watch(itemTitleProvider(booking.itemId))
        .maybeWhen(data: (t) => t, orElse: () => 'Item');
    final step = nextStepFor(booking);
    return Card(
      child: InkWell(
        onTap: () => context.push('/bookings/${booking.id}'),
        borderRadius: BorderRadius.circular(AppTheme.radius),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 2),
              Text(Formatters.dateRange(booking.startDate, booking.endDate)),
              const SizedBox(height: 8),
              Row(
                children: [
                  StatusChip(
                    label: booking.status.label,
                    tone: booking.status.tone,
                  ),
                  const Spacer(),
                  Text(
                    Formatters.npr(booking.renterPays),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              if (step.action == NextAction.pay) ...[
                const SizedBox(height: 8),
                Text(
                  step.title,
                  style: const TextStyle(
                    color: BrandColors.hotPink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
