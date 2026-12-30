import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_error_messages.dart';
import '../application/marketplace_providers.dart';
import 'switch_mode_dialog.dart';

/// Marketplace Settings: the active mode, what each mode means, who switched it and when, and the switch
/// itself. The server decides everything; this page only shows and asks.
class MarketplaceScreen extends ConsumerWidget {
  const MarketplaceScreen({super.key});

  Future<void> _switch(
    BuildContext context,
    WidgetRef ref,
    MarketplaceAdminConfig data,
    bool appsReady,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await showDialog<SwitchResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => SwitchModeDialog(current: data, appsReady: appsReady),
    );
    if (result == null) return;
    messenger.showSnackBar(
      result.switched
          ? successMessage(result.message)
          : failureMessage(result.message),
    );
    if (context.mounted) ref.invalidate(marketplaceAdminProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(marketplaceAdminProvider);
    final appsReady = ref.watch(appsShowPeerToPeerProvider);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Marketplace Settings',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Reload',
                icon: const Icon(Icons.refresh),
                onPressed: () {
                  ref.invalidate(marketplaceAdminProvider);
                  ref.invalidate(appsShowPeerToPeerProvider);
                },
              ),
            ],
          ),
          const Text(
            'One mode is active for everyone. It decides how new rentals begin.',
            style: TextStyle(color: BrandColors.textMuted),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: config.when(
              // After a switch the old mode must not stay on the screen.
              skipLoadingOnRefresh: false,
              loading: () => const LoadingView(message: 'Loading the mode'),
              error: (e, _) => ErrorState(
                message: adminErrorText(e),
                onRetry: () => ref.invalidate(marketplaceAdminProvider),
              ),
              data: (data) => _Content(
                data: data,
                appsReady: appsReady.value ?? true,
                onSwitch: appsReady.isLoading
                    ? null
                    : () => _switch(
                          context,
                          ref,
                          data,
                          appsReady.value ?? false,
                        ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({
    required this.data,
    required this.appsReady,
    required this.onSwitch,
  });

  final MarketplaceAdminConfig data;
  final bool appsReady;
  final VoidCallback? onSwitch;

  @override
  Widget build(BuildContext context) {
    final mode = data.config.mode;
    final toPeer = mode == MarketplaceMode.managedRental;
    final termsMissing = toPeer && !data.peerTermsPublished;
    return ListView(
      children: [
        _CurrentMode(
          data: data,
          onSwitch: data.canChange && !termsMissing ? onSwitch : null,
        ),
        if (!data.canChange)
          const _Note(
            icon: Icons.lock_outline,
            title: 'You can look, but not switch',
            text: 'Your admin account does not have the permission. The owner '
                'of the platform gives it.',
          ),
        if (termsMissing)
          _Note(
            icon: Icons.description_outlined,
            title: 'Peer-to-Peer terms are missing',
            text: 'Publish them first. Without them the mode cannot be '
                'switched to Peer-to-Peer.',
            action: TextButton(
              onPressed: () => context.go('/terms'),
              child: const Text('Open Terms manager'),
            ),
          ),
        if (!appsReady)
          _Note(
            icon: Icons.system_update,
            title: 'Older apps cannot show Peer-to-Peer',
            text: toPeer
                ? 'People with an app older than $firstPeerToPeerVersion would '
                    'only see an error when they send a request. Publish that '
                    'version, then set it as the minimum app version.'
                : 'People with an app older than $firstPeerToPeerVersion only '
                    'see an error when they send a request. Set that version '
                    'as the minimum app version.',
            action: TextButton(
              onPressed: () => context.go('/release'),
              child: const Text('Open Release checks'),
            ),
          ),
        const SizedBox(height: 20),
        Text(
          'What each mode means',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        for (final m in MarketplaceMode.values)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              title: Text(m.label),
              subtitle: Text(modeMeaning(m)),
              trailing: m == mode
                  ? const StatusChip(
                      label: 'Active',
                      tone: StatusTone.success,
                    )
                  : null,
            ),
          ),
        const SizedBox(height: 12),
        Text('History', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (data.history.isEmpty)
          const Card(
            child: ListTile(title: Text('Nobody has switched the mode yet.')),
          )
        else
          Card(
            child: Column(
              children: [
                for (final s in data.history)
                  ListTile(
                    leading: const Icon(Icons.swap_horiz),
                    title: Text('${s.from.label} to ${s.to.label}'),
                    subtitle: Text(
                      '${Formatters.dateTime(s.at.toLocal())} by '
                      '${s.byName ?? 'a former admin'}, version ${s.version}\n'
                      '${s.reason}',
                    ),
                  ),
              ],
            ),
          ),
        if (data.history.length >= 50)
          const Text(
            'The last 50 switches. The Audit log has all of them.',
            style: TextStyle(color: BrandColors.textMuted),
          ),
      ],
    );
  }
}

class _CurrentMode extends StatelessWidget {
  const _CurrentMode({required this.data, required this.onSwitch});

  final MarketplaceAdminConfig data;
  final VoidCallback? onSwitch;

  @override
  Widget build(BuildContext context) {
    final mode = data.config.mode;
    final target = otherMode(mode);
    final by = data.updatedByName;
    final open = data.openManagedBookings;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Active mode',
              style: TextStyle(color: BrandColors.textMuted),
            ),
            Text(
              mode.label,
              key: const Key('active-mode'),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 4),
            Text(
              by == null && data.history.isEmpty
                  ? 'Version ${data.config.version}. Never switched.'
                  : 'Version ${data.config.version}. Switched '
                      '${Formatters.dateTime(data.updatedAt.toLocal())} by '
                      '${by ?? 'a former admin'}.',
            ),
            const SizedBox(height: 4),
            Text(
              '${openRentals(open)} Managed Rental finishes them, whatever '
              'the mode is.',
            ),
            if (data.canChange) ...[
              const SizedBox(height: 16),
              // Not the pink button: nobody should press this by habit.
              SizedBox(
                width: 280,
                child: SecondaryButton(
                  label: 'Switch to ${target.label}',
                  icon: Icons.swap_horiz,
                  onPressed: onSwitch,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({
    required this.icon,
    required this.title,
    required this.text,
    this.action,
  });

  final IconData icon;
  final String title;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: ListTile(
        leading: Icon(icon, color: BrandColors.warning),
        title: Text(title),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [Text(text), if (action != null) action!],
        ),
      ),
    );
  }
}
