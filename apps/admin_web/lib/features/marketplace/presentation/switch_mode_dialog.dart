import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_error_messages.dart';
import '../../shell/application/admin_providers.dart';
import '../application/marketplace_providers.dart';

MarketplaceMode otherMode(MarketplaceMode mode) => switch (mode) {
      MarketplaceMode.managedRental => MarketplaceMode.peerToPeer,
      MarketplaceMode.peerToPeer => MarketplaceMode.managedRental,
    };

/// "3 rentals are still running."
String openRentals(int count) => switch (count) {
      0 => 'No rentals are running.',
      1 => '1 rental is still running.',
      _ => '$count rentals are still running.',
    };

/// How the dialog ended. In every case the page has to be read again.
class SwitchResult {
  const SwitchResult(this.message, {this.switched = false});
  final String message;

  /// False when nothing was changed and [message] says why.
  final bool switched;
}

/// Names the effect, asks for a reason and the typed name of the new mode, and switches. It stays open
/// when the connection fails, so that nothing is typed twice. Returns null when cancelled.
class SwitchModeDialog extends ConsumerStatefulWidget {
  const SwitchModeDialog({
    required this.current,
    required this.appsReady,
    super.key,
  });

  final MarketplaceAdminConfig current;
  final bool appsReady;

  @override
  ConsumerState<SwitchModeDialog> createState() => _SwitchModeDialogState();
}

class _SwitchModeDialogState extends ConsumerState<SwitchModeDialog> {
  /// After these the page behind the dialog is out of date, or a second try cannot help.
  static const _closing = {
    'STALE_VERSION',
    'INVALID_STATE',
    'TERMS_UNAVAILABLE',
    'PERMISSION_REQUIRED',
    'NOT_ADMIN',
  };
  static const _changed =
      'The mode was switched while this page was open. Look at the history '
      'before you try again.';

  final _reason = TextEditingController();
  final _name = TextEditingController();
  bool _saving = false;
  String? _error;

  MarketplaceMode get _target => otherMode(widget.current.config.mode);

  bool get _ready =>
      _reason.text.trim().isNotEmpty &&
      _name.text.trim().toLowerCase() == _target.label.toLowerCase();

  @override
  void dispose() {
    _reason.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(adminMarketplaceRepositoryProvider).setMode(
            mode: _target,
            expectedVersion: widget.current.config.version,
            reason: _reason.text.trim(),
          );
      if (mounted) {
        Navigator.of(context).pop(
          SwitchResult(
            '${_target.label} is active now.',
            switched: true,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      final text = adminErrorText(
        e,
        overrides: const {
          'STALE_VERSION': _changed,
          'INVALID_STATE': _changed,
          'TERMS_UNAVAILABLE': 'Publish the Peer-to-Peer terms first.',
          'INVALID_VALUE': 'The reason may have at most 500 characters.',
        },
      );
      if (e is AppException && _closing.contains(e.code)) {
        Navigator.of(context).pop(SwitchResult(text));
      } else {
        setState(() {
          _saving = false;
          _error = text;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final toPeer = _target == MarketplaceMode.peerToPeer;
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        title: Text('Switch to ${_target.label}?'),
        scrollable: true,
        content: SizedBox(
          width: 480,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('This changes the app for everyone at once.'),
              const SizedBox(height: 8),
              Text(switchEffect(_target)),
              const SizedBox(height: 8),
              Text(
                '${openRentals(widget.current.openManagedBookings)} Rentals '
                'and conversations that exist keep the rules they began with.',
              ),
              if (toPeer && !widget.appsReady) ...[
                const SizedBox(height: 8),
                const Text(
                  'Warning: apps older than $firstPeerToPeerVersion cannot '
                  'show Peer-to-Peer and are still allowed.',
                  style: TextStyle(
                    color: BrandColors.danger,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              TextField(
                controller: _reason,
                enabled: !_saving,
                autofocus: true,
                maxLines: 3,
                maxLength: 500,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Reason',
                  helperText: 'Kept in the history.',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _name,
                enabled: !_saving,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Type ${_target.label} to confirm',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: FormError(_error!),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          PrimaryButton(
            label: 'Switch the mode',
            loading: _saving,
            onPressed: _ready ? _save : null,
          ),
        ],
      ),
    );
  }
}
