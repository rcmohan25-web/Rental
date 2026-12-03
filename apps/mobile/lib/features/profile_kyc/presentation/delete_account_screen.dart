import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../../../shared/friendly_errors.dart';
import '../application/profile_providers.dart';

/// Delete my account: explains what is erased and what Sapati keeps, asks the user to type DELETE,
/// then calls the delete-user Edge Function. Refused while a booking is in progress, a case is open or
/// a payout is still due. On success the user is signed out (the router goes to Welcome).
/// Owner: Mohan (Build 0.7).
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() =>
      _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final TextEditingController _confirm = TextEditingController();
  bool _deleting = false;
  String? _error;

  @override
  void dispose() {
    _confirm.dispose();
    super.dispose();
  }

  bool get _typed => _confirm.text.trim().toUpperCase() == 'DELETE';

  Future<void> _delete() async {
    if (!_typed || _deleting) return;
    setState(() {
      _deleting = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result =
          await ref.read(accountRepositoryProvider).deleteMyAccount();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            result.warnings.isEmpty
                ? 'Your account is deleted.'
                : 'Your account is deleted. Sapati finishes removing a few '
                    'files.',
          ),
        ),
      );
      // The auth repository reports the sign-out and the router leaves this screen.
    } catch (e) {
      if (mounted) {
        setState(() {
          _deleting = false;
          _error = friendlyError(
            e,
            overrides: const {
              'CANNOT_TARGET_ADMIN':
                  'Admin accounts are removed by the lead, not here.',
              'INVALID_STATE': 'This account is already deleted.',
            },
          );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Delete account')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            size: 48,
            color: BrandColors.danger,
          ),
          const SizedBox(height: 12),
          Text(
            'This cannot be undone',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          const Text(HonestyTexts.deletionKeepsRecords),
          const SizedBox(height: 12),
          const Text(
            'You can delete your account only when no booking is in progress, '
            'no case is open and Sapati owes you nothing. Pending requests are '
            'cancelled.',
            style: TextStyle(color: BrandColors.textMuted),
          ),
          const SizedBox(height: 20),
          AppTextField(
            label: 'Type DELETE to confirm',
            controller: _confirm,
            onChanged: (_) => setState(() {}),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: BrandColors.danger)),
          ],
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'Delete my account',
            icon: Icons.delete_forever,
            loading: _deleting,
            onPressed: _typed ? _delete : null,
          ),
        ],
      ),
    );
  }
}
