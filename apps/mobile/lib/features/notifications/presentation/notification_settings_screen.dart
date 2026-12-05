import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../shared/friendly_errors.dart';
import '../../../shared/push/push_controller.dart';
import '../application/notification_providers.dart';

/// Push and e-mail settings (Build 1.2). The bell in the app always lists
/// everything; these switches only decide what reaches the phone and the
/// inbox. Owner: Smaran (built by Mohan).
class NotificationSettingsScreen extends ConsumerStatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  ConsumerState<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends ConsumerState<NotificationSettingsScreen> {
  NotificationPreferences? _saved;
  bool _saving = false;

  Future<void> _save({
    bool? push,
    bool? email,
    Set<String>? muted,
  }) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final next = await ref.read(pushRepositoryProvider).setPreferences(
            pushEnabled: push,
            emailEnabled: email,
            mutedEvents: muted,
          );
      if (mounted) setState(() => _saved = next);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final loaded = ref.watch(notificationPreferencesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Push and e-mail')),
      body: loaded.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _Error(
          message: friendlyError(e),
          onRetry: () => ref.invalidate(notificationPreferencesProvider),
        ),
        data: (fromServer) {
          final prefs = _saved ?? fromServer;
          return _Body(
            prefs: prefs,
            availability: ref.read(pushControllerProvider).availability,
            saving: _saving,
            onPush: (v) => unawaited(_save(push: v)),
            onEmail: (v) => unawaited(_save(email: v)),
            onEvent: (event, on) {
              final muted = {...prefs.mutedEvents};
              if (on) {
                muted.remove(event);
              } else {
                muted.add(event);
              }
              unawaited(_save(muted: muted));
            },
          );
        },
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.prefs,
    required this.availability,
    required this.saving,
    required this.onPush,
    required this.onEmail,
    required this.onEvent,
  });

  final NotificationPreferences prefs;
  final PushAvailability availability;
  final bool saving;
  final ValueChanged<bool> onPush;
  final ValueChanged<bool> onEmail;
  final void Function(String event, bool on) onEvent;

  @override
  Widget build(BuildContext context) {
    final note = switch (availability) {
      PushAvailability.on => null,
      PushAvailability.notAllowed =>
        'Notifications are blocked for Rental on this phone. Allow them in '
            'the phone settings to get pushes.',
      PushAvailability.notSetUp =>
        'Push is not set up in this version of the app. You still see '
            'everything in the bell.',
    };
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'The bell in the app always shows every update. Here you choose what '
          'also reaches your phone and your e-mail.',
          style: TextStyle(color: BrandColors.textMuted),
        ),
        if (note != null) ...[
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  const Icon(Icons.info_outline),
                  const SizedBox(width: 12),
                  Expanded(child: Text(note)),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              SwitchListTile(
                title: const Text('Push notifications'),
                subtitle: const Text('On this phone'),
                value: prefs.pushEnabled,
                onChanged: saving ? null : onPush,
              ),
              const Divider(height: 1),
              SwitchListTile(
                title: const Text('E-mails'),
                subtitle: const Text(
                  'Request accepted, payment verified and booking completed',
                ),
                value: prefs.emailEnabled,
                onChanged: saving ? null : onEmail,
              ),
            ],
          ),
        ),
        for (final (title, events) in notificationEventGroups) ...[
          const SizedBox(height: 16),
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Card(
            child: Column(
              children: [
                for (final event in events)
                  SwitchListTile(
                    dense: true,
                    title: Text(notificationEventLabel(event)),
                    value: !prefs.isMuted(event),
                    onChanged: saving ? null : (on) => onEvent(event, on),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 24),
      ],
    );
  }
}

class _Error extends StatelessWidget {
  const _Error({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            SecondaryButton(label: 'Try again', onPressed: onRetry),
          ],
        ),
      ),
    );
  }
}
