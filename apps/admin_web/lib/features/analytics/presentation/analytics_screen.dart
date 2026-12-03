import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_error_messages.dart';
import '../application/analytics_providers.dart';

const List<int> _periods = [7, 30, 90, 365];

String _statusLabel(String wire) {
  try {
    return BookingStatus.fromWire(wire).label;
  } on FormatException {
    return wire;
  }
}

String _areaLabel(String wire) => switch (wire) {
      'kathmandu' => 'Kathmandu',
      'lalitpur' => 'Lalitpur',
      'bhaktapur' => 'Bhaktapur',
      _ => 'Other or unknown',
    };

/// Analytics: requests, paid bookings, rental value and Sapati commission over a period, daily
/// activity, bookings by status, category and area. Every number comes from `admin_analytics` in the
/// database; nothing is estimated. Charts are plain Flutter widgets (no chart package needed).
/// Owner: Smaran (built by Mohan in Build 0.7).
class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  int _days = 30;

  @override
  Widget build(BuildContext context) {
    final report = ref.watch(adminAnalyticsProvider(_days));
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Analytics',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            IconButton(
              tooltip: 'Reload',
              icon: const Icon(Icons.refresh),
              onPressed: () => ref.invalidate(adminAnalyticsProvider(_days)),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final d in _periods)
              ChoiceChip(
                label: Text(d == 365 ? 'Last year' : 'Last $d days'),
                selected: _days == d,
                onSelected: (_) => setState(() => _days = d),
              ),
          ],
        ),
        const SizedBox(height: 16),
        report.when(
          loading: () => const SizedBox(
            height: 300,
            child: LoadingView(message: 'Loading analytics'),
          ),
          error: (e, _) => ErrorState(
            message: adminErrorText(e),
            onRetry: () => ref.invalidate(adminAnalyticsProvider(_days)),
          ),
          data: (r) => _Report(report: r),
        ),
      ],
    );
  }
}

class _Report extends StatelessWidget {
  const _Report({required this.report});

  final AnalyticsReport report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final title = Theme.of(context).textTheme.titleMedium;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${Formatters.date(r.from)} to ${Formatters.date(r.to)} (Kathmandu days)',
          style: const TextStyle(color: BrandColors.textMuted),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _Kpi('Requests', '${r.total('requests')}'),
            _Kpi('Paid bookings', '${r.total('paid_bookings')}'),
            _Kpi('Completed', '${r.total('completed')}'),
            _Kpi('Rental value paid', Formatters.npr(r.total('rental_value'))),
            _Kpi('Sapati commission', Formatters.npr(r.total('commission'))),
            _Kpi('Deposit deductions', Formatters.npr(r.total('deductions'))),
            _Kpi('Paid out (recorded)', Formatters.npr(r.total('paid_out'))),
            _Kpi(
              'Request to payment',
              r.conversionPercent == null
                  ? '-'
                  : '${r.conversionPercent!.toStringAsFixed(1)} %',
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Commission counts bookings settled in the period. '
          '${HonestyTexts.payoutsRecorded}',
          style: TextStyle(color: BrandColors.textMuted, fontSize: 13),
        ),
        const SizedBox(height: 20),
        Text('Daily activity', style: title),
        const SizedBox(height: 8),
        _DailyChart(points: r.daily),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 900;
            final blocks = <Widget>[
              _BarList(
                title: 'Bookings now, by status',
                rows: {
                  for (final e in r.statusCounts.entries)
                    _statusLabel(e.key): e.value,
                },
              ),
              _BarList(
                title: 'Bookings in the period, by category',
                rows: {for (final c in r.byCategory) c.category: c.bookings},
              ),
              _BarList(
                title: 'Bookings in the period, by area',
                rows: {
                  for (final e in r.byArea.entries) _areaLabel(e.key): e.value,
                },
              ),
              _People(report: r),
            ];
            if (!wide) {
              return Column(
                children: [
                  for (final b in blocks) ...[b, const SizedBox(height: 12)],
                ],
              );
            }
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final b in blocks)
                  SizedBox(width: (constraints.maxWidth - 12) / 2, child: b),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 200,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(color: BrandColors.textMuted)),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: BrandColors.navy,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Two bars per day: requests (navy) and paid bookings (pink). Labels are always shown in text
/// (legend and first/last day), never colour alone.
class _DailyChart extends StatelessWidget {
  const _DailyChart({required this.points});

  final List<DailyPoint> points;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) return const EmptyState(title: 'No data yet');
    final top = points.fold<int>(
      1,
      (m, p) => [m, p.requests, p.paid].reduce((a, b) => a > b ? a : b),
    );
    const height = 160.0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Wrap(
              spacing: 16,
              children: [
                _Legend(color: BrandColors.navy, label: 'Requests'),
                _Legend(color: BrandColors.hotPink, label: 'Paid bookings'),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: height,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final p in points)
                    Expanded(
                      child: Tooltip(
                        message: '${Formatters.date(p.day)}: ${p.requests} '
                            'request(s), ${p.paid} paid, '
                            '${Formatters.npr(p.rentalValue)}',
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Container(
                                height: height * p.requests / top,
                                margin: const EdgeInsets.only(left: 1),
                                color: BrandColors.navy,
                              ),
                            ),
                            Expanded(
                              child: Container(
                                height: height * p.paid / top,
                                margin: const EdgeInsets.only(right: 1),
                                color: BrandColors.hotPink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(Formatters.date(points.first.day)),
                const Spacer(),
                Text('Highest day: $top'),
                const Spacer(),
                Text(Formatters.date(points.last.day)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 12, height: 12, color: color),
        const SizedBox(width: 6),
        Text(label),
      ],
    );
  }
}

/// A titled list of horizontal bars with the number written next to each bar.
class _BarList extends StatelessWidget {
  const _BarList({required this.title, required this.rows});

  final String title;
  final Map<String, int> rows;

  @override
  Widget build(BuildContext context) {
    final sorted = rows.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top =
        sorted.isEmpty ? 1 : (sorted.first.value == 0 ? 1 : sorted.first.value);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            if (sorted.isEmpty)
              const Text(
                'No bookings in this period.',
                style: TextStyle(color: BrandColors.textMuted),
              )
            else
              for (final e in sorted)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 150,
                        child: Text(e.key, overflow: TextOverflow.ellipsis),
                      ),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, c) => Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              width: c.maxWidth * e.value / top,
                              height: 14,
                              color: BrandColors.navy.withValues(alpha: 0.8),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 40,
                        child: Text('${e.value}', textAlign: TextAlign.right),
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

class _People extends StatelessWidget {
  const _People({required this.report});

  final AnalyticsReport report;

  @override
  Widget build(BuildContext context) {
    final p = report.people;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'People and listings',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            Text('New sign-ups in the period: ${p['new_users'] ?? 0}'),
            Text('Users with a checked ID: ${p['verified_users'] ?? 0}'),
            Text('Active listings: ${p['active_listings'] ?? 0}'),
            Text(
              'Average rating: '
              '${report.averageRating == null ? 'no ratings yet' : '${report.averageRating!.toStringAsFixed(1)} of 5'}',
            ),
          ],
        ),
      ),
    );
  }
}
