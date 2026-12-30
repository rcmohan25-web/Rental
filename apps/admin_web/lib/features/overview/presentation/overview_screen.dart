import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_error_messages.dart';
import '../../shell/application/admin_providers.dart';
import '../application/overview_providers.dart';

/// One tile: a count that needs work, and the screen where the work is done.
class _Tile {
  const _Tile(this.key, this.label, this.path, this.icon, {this.urgent = true});
  final String key;
  final String label;
  final String path;
  final IconData icon;

  /// Shown in the warning colour when above zero.
  final bool urgent;
}

const List<_Tile> _work = [
  _Tile('kyc_pending', 'IDs to check', '/kyc', Icons.badge_outlined),
  _Tile(
    'orders_to_approve',
    'Orders to approve',
    '/orders',
    Icons.receipt_long_outlined,
  ),
  _Tile(
    'payments_to_verify',
    'Payments to verify',
    '/payments',
    Icons.payments_outlined,
  ),
  _Tile(
    'codes_locked',
    'Handover codes locked',
    '/disputes',
    Icons.lock_outline,
  ),
  _Tile(
    'returned_to_settle',
    'Returns to settle',
    '/settlement',
    Icons.assignment_turned_in_outlined,
  ),
  _Tile('open_disputes', 'Open disputes', '/disputes', Icons.gavel_outlined),
  _Tile('overdue', 'Overdue items', '/disputes', Icons.schedule),
  _Tile(
    'escalation_due',
    'Escalation due',
    '/disputes',
    Icons.report_gmailerrorred_outlined,
  ),
  _Tile(
    'payouts_due',
    'Payouts and refunds due',
    '/settlement',
    Icons.account_balance_wallet_outlined,
  ),
  _Tile('open_reports', 'Reports to review', '/reports', Icons.flag_outlined),
];

const List<_Tile> _platform = [
  _Tile('users_total', 'Users', '/users', Icons.people_outline, urgent: false),
  _Tile('users_suspended', 'Suspended', '/users', Icons.block, urgent: false),
  _Tile(
    'listings_active',
    'Active listings',
    '/analytics',
    Icons.inventory_2_outlined,
    urgent: false,
  ),
  _Tile(
    'handovers_waiting',
    'Waiting for handover',
    '/disputes',
    Icons.handshake_outlined,
    urgent: false,
  ),
];

const Map<String, String> _jobLabels = {
  'expire_requests': 'Expire unanswered requests',
  'flag_overdue': 'Flag overdue items',
  'send_reminders': 'Reminders',
  'escalation_due': 'Escalation notices',
  'purge_identity_photos': 'Delete old handover ID photos',
};

/// Admin home: what needs work now, platform size, and the scheduled jobs (with "Run checks now").
class OverviewScreen extends ConsumerStatefulWidget {
  const OverviewScreen({super.key});

  @override
  ConsumerState<OverviewScreen> createState() => _OverviewScreenState();
}

class _OverviewScreenState extends ConsumerState<OverviewScreen> {
  bool _running = false;

  Future<void> _runNow() async {
    setState(() => _running = true);
    try {
      final result =
          await ref.read(adminOverviewRepositoryProvider).runJobsNow();
      ref.invalidate(adminOverviewProvider);
      final failed = result.values.where((v) => v < 0).length;
      final changed =
          result.values.where((v) => v > 0).fold<int>(0, (a, b) => a + b);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          failed > 0
              ? failureMessage(
                  '$failed check(s) failed. See the job list below.',
                )
              : successMessage('Checks done. $changed change(s) or notice(s).'),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(failureMessage(adminErrorText(e)));
      }
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final overview = ref.watch(adminOverviewProvider);
    return overview.when(
      loading: () => const LoadingView(message: 'Loading overview'),
      error: (e, _) => ErrorState(
        message: adminErrorText(e),
        onRetry: () => ref.invalidate(adminOverviewProvider),
      ),
      data: (o) => RefreshIndicator(
        onRefresh: () => ref.refresh(adminOverviewProvider.future),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Overview',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                Text(
                  'Updated ${Formatters.dateTime(o.generatedAt.toLocal())}',
                  style: const TextStyle(color: BrandColors.textMuted),
                ),
                IconButton(
                  tooltip: 'Reload',
                  icon: const Icon(Icons.refresh),
                  onPressed: () => ref.invalidate(adminOverviewProvider),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Needs work', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            _TileGrid(tiles: _work, overview: o),
            if (o.count('payouts_due') > 0) ...[
              const SizedBox(height: 4),
              Text(
                'Total due outside the app: '
                '${Formatters.npr(o.count('payouts_due_amount'))}. '
                '${HonestyTexts.payoutsRecorded}',
                style: const TextStyle(color: BrandColors.textMuted),
              ),
            ],
            const SizedBox(height: 20),
            Text('Platform', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            _TileGrid(tiles: _platform, overview: o),
            const SizedBox(height: 20),
            _JobsCard(overview: o, running: _running, onRunNow: _runNow),
            const SizedBox(height: 20),
            const _DeliveryCard(),
          ],
        ),
      ),
    );
  }
}

class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.tiles, required this.overview});

  final List<_Tile> tiles;
  final AdminOverview overview;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (final t in tiles)
          _CountTile(tile: t, value: overview.count(t.key)),
      ],
    );
  }
}

class _CountTile extends StatelessWidget {
  const _CountTile({required this.tile, required this.value});

  final _Tile tile;
  final int value;

  @override
  Widget build(BuildContext context) {
    final hot = tile.urgent && value > 0;
    final color = hot ? BrandColors.warning : BrandColors.navy;
    return SizedBox(
      width: 210,
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => context.go(tile.path),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(tile.icon, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$value',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: color,
                        ),
                      ),
                      Text(tile.label),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _JobsCard extends StatelessWidget {
  const _JobsCard({
    required this.overview,
    required this.running,
    required this.onRunNow,
  });

  final AdminOverview overview;
  final bool running;
  final VoidCallback onRunNow;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Scheduled checks',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                StatusChip(
                  label: overview.scheduled
                      ? 'Runs automatically (pg_cron)'
                      : 'Not scheduled: run by hand',
                  tone: overview.scheduled
                      ? StatusTone.success
                      : StatusTone.warning,
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              HonestyTexts.jobsAutomatic,
              style: TextStyle(color: BrandColors.textMuted),
            ),
            const SizedBox(height: 8),
            if (overview.jobs.isEmpty)
              const Text('No check has run yet.')
            else
              for (final job in overview.jobs)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    job.failed
                        ? Icons.error_outline
                        : Icons.check_circle_outline,
                    color:
                        job.failed ? BrandColors.danger : BrandColors.success,
                  ),
                  title: Text(_jobLabels[job.job] ?? job.job),
                  subtitle: Text(
                    job.failed
                        ? 'Failed ${Formatters.dateTime(job.startedAt.toLocal())}: '
                            '${job.error}'
                        : 'Last run ${Formatters.dateTime(job.startedAt.toLocal())}'
                            '${job.changed == null ? '' : ', ${job.changed} change(s)'}',
                  ),
                ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: running ? null : onRunNow,
                icon: running
                    ? const InlineLoading(label: 'Checks are running')
                    : const Icon(Icons.play_arrow),
                label: const Text('Run checks now'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Push and e-mail sending. Read only; set-up steps are in
/// docs/operations/push-and-email.md.
class _DeliveryCard extends ConsumerWidget {
  const _DeliveryCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(adminDeliveryStatusProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: status.when(
          loading: () => const InlineLoading(),
          error: (e, _) => InlineError(
            message: adminErrorText(e),
            onRetry: () => ref.invalidate(adminDeliveryStatusProvider),
          ),
          data: (s) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Push and e-mail',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  StatusChip(
                    label: !s.ready
                        ? 'Not set up'
                        : s.stuck > 0
                            ? 'Not sending'
                            : 'Set up',
                    tone: s.ready && s.stuck == 0
                        ? StatusTone.success
                        : StatusTone.warning,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Registered phones: ${s.devices}. Last 24 hours: '
                'push sent ${s.count('push', 'sent')}, failed '
                '${s.count('push', 'failed')}; e-mail sent '
                '${s.count('email', 'sent')}, failed '
                '${s.count('email', 'failed')}.',
              ),
              if (s.stuck > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: FormError(
                    '${s.stuck} message(s) could not be sent for more than an '
                    'hour. Check the address and the cron secret in Vault '
                    '(docs/operations/push-and-email.md, part 7).',
                  ),
                ),
              if (!s.ready) ...[
                const SizedBox(height: 8),
                Text(
                  s.pgNet
                      ? 'Add the Vault secrets rental_functions_url and '
                          'rental_cron_secret to start sending.'
                      : 'pg_net is not enabled on this project, so nothing '
                          'is sent. The in-app bell still works.',
                  style: const TextStyle(color: BrandColors.textMuted),
                ),
              ],
              for (final error in s.lastErrors.take(3))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: FormError(error),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
