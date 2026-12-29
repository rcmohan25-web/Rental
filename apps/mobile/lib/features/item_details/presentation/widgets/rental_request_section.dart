import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../../shared/id_gate.dart';
import '../../../../shared/marketplace_mode.dart';
import '../../../explore/application/catalog_providers.dart';
import '../../application/booking_error_messages.dart';
import '../../application/idempotency.dart';
import 'cost_breakdown_card.dart';

/// Managed Rental: a date picker that refuses taken dates, the cost breakdown and "Send rental request".
/// A request is NOT a booking: the Owner must accept first.
class RentalRequestSection extends ConsumerStatefulWidget {
  const RentalRequestSection({
    required this.item,
    required this.blockedDates,
    required this.settings,
    required this.onModeChanged,
    super.key,
  });

  final Item item;
  final List<DateRange> blockedDates;
  final AppSettings settings;

  /// The server answered that Managed Rental is not active any more.
  final VoidCallback onModeChanged;

  @override
  ConsumerState<RentalRequestSection> createState() =>
      _RentalRequestSectionState();
}

class _RentalRequestSectionState extends ConsumerState<RentalRequestSection> {
  DateTimeRange? _range;
  String? _rangeError;
  String? _sendError;
  String? _idempotencyKey;
  bool _sending = false;
  Booking? _sent;

  Future<void> _pickDates() async {
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, now.day);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: first,
      lastDate: DateTime(first.year + 1, first.month, first.day),
      initialDateRange: _range,
      helpText: 'Select rental dates',
    );
    if (picked == null || !mounted) return;
    final clash = widget.blockedDates.any(
      (r) => r.overlaps(picked.start, picked.end),
    );
    setState(() {
      _range = clash ? null : picked;
      _rangeError = clash
          ? 'Some of those dates are already booked. Please choose other dates.'
          : null;
      // New dates mean a new request, so a new key.
      _idempotencyKey = null;
      _sent = null;
      _sendError = null;
    });
  }

  Future<void> _send() async {
    final range = _range;
    if (range == null || _sending) return;
    // The ID gate: an ID must be submitted before the first request.
    if (!await ensureIdSubmitted(context, ref)) return;
    if (!mounted) return;
    setState(() {
      _sending = true;
      _sendError = null;
    });
    // One key per request attempt; a retry reuses it, so it cannot double up.
    final key = _idempotencyKey ??= generateIdempotencyKey();
    try {
      final booking =
          await ref.read(bookingRepositoryProvider).createBookingRequest(
                itemId: widget.item.id,
                startDate: range.start,
                endDate: range.end,
                idempotencyKey: key,
              );
      if (!mounted) return;
      setState(() {
        _sent = booking;
        _sending = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sendError = friendlyBookingError(e);
        _sending = false;
      });
      if (isModeNotActive(e)) widget.onModeChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final range = _range;
    final item = widget.item;
    final settings = widget.settings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Choose your dates',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (widget.blockedDates.isNotEmpty) ...[
          Text(
            'Already booked: ${widget.blockedDates.map((r) => Formatters.dateRange(r.start, r.end)).join(', ')}',
            style: const TextStyle(color: BrandColors.textMuted, fontSize: 13),
          ),
          const SizedBox(height: 8),
        ],
        SecondaryButton(
          label: range == null
              ? 'Select rental dates'
              : Formatters.dateRange(range.start, range.end),
          icon: Icons.calendar_month,
          onPressed: _sent == null ? _pickDates : null,
        ),
        if (_rangeError != null) ...[
          const SizedBox(height: 8),
          Text(_rangeError!, style: const TextStyle(color: BrandColors.danger)),
        ],
        if (range != null) ...[
          const SizedBox(height: 16),
          CostBreakdownCard(
            breakdown: Money.breakdown(
              start: range.start,
              end: range.end,
              dailyPrice: item.dailyPrice,
              declaredValue: item.declaredValue,
              depositRateBps: settings.depositRateBps,
              commissionRateBps: settings.commissionRateBps,
              minDepositAmount: settings.minDepositAmount ?? 0,
              deliveryFee: item.deliveryFee,
            ),
            dailyPrice: item.dailyPrice,
          ),
          const SizedBox(height: 16),
          if (_sent == null)
            PrimaryButton(
              label: 'Send rental request',
              loading: _sending,
              onPressed: _send,
            ),
          if (_sendError != null) ...[
            const SizedBox(height: 8),
            Text(
              _sendError!,
              style: const TextStyle(color: BrandColors.danger),
            ),
          ],
        ],
        if (_sent != null) ...[
          const SizedBox(height: 16),
          _SentCard(booking: _sent!),
        ],
      ],
    );
  }
}

/// Shown after a request is created. Makes the key rule clear: a request is
/// not a confirmed booking.
class _SentCard extends StatelessWidget {
  const _SentCard({required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const StatusChip(label: 'Requested', tone: StatusTone.warning),
            const SizedBox(height: 8),
            Text(
              'Request sent',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              '${Formatters.dateRange(booking.startDate, booking.endDate)} '
              '(${booking.days} days). The Owner must accept before anything '
              'is confirmed. Nothing has been charged.',
            ),
            const SizedBox(height: 12),
            PrimaryButton(
              label: 'View my bookings',
              onPressed: () => context.push('/bookings'),
            ),
          ],
        ),
      ),
    );
  }
}
