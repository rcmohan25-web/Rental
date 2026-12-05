import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../features/auth/application/auth_error_messages.dart';
import '../features/profile_kyc/application/profile_providers.dart';

/// The ID gate (plan section 4.1), plus the phone gate from Build 1.1. Call it
/// before sending a request, publishing a listing or accepting a request.
/// Returns true when an ID has been submitted (pending or verified) and a
/// mobile number is saved. Otherwise it explains why, offers to fix it, and
/// returns false (or true once the number is saved in the dialog). The
/// database enforces the same rules (KYC_REQUIRED, PHONE_REQUIRED), this only
/// gives a friendly message first.
Future<bool> ensureIdSubmitted(BuildContext context, WidgetRef ref) async {
  final Profile profile;
  try {
    profile = await ref.refresh(myProfileProvider.future);
  } catch (_) {
    // Could not check: let the server decide.
    return true;
  }
  final status = profile.kycStatus;
  if (status == KycStatus.pending || status == KycStatus.verified) {
    if (profile.phone != null && profile.phone!.isNotEmpty) return true;
    if (!context.mounted) return false;
    return ensurePhoneSaved(context, ref);
  }
  if (!context.mounted) return false;

  final rejected = status == KycStatus.rejected;
  final goToId = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(rejected ? 'Send your ID again' : 'Submit your ID first'),
      content: Text(
        rejected
            ? 'Your last ID was not accepted. Please submit it again before '
                'you borrow or lend.'
            : 'Everyone submits an ID before borrowing or renting out an '
                'item. An admin checks it.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Not now'),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Submit ID'),
        ),
      ],
    ),
  );
  if (goToId == true && context.mounted) {
    await context.push('/profile/verify-id');
  }
  return false;
}

/// Asks for the mobile number in a dialog and saves it (`set_my_phone`).
/// Returns true when a number is saved. Accounts made before Build 1.1, or
/// whose number was already taken at sign-up, see this once.
Future<bool> ensurePhoneSaved(BuildContext context, WidgetRef ref) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => const _PhoneDialog(),
  );
  if (saved == true) ref.invalidate(myProfileProvider);
  return saved == true;
}

class _PhoneDialog extends ConsumerStatefulWidget {
  const _PhoneDialog();

  @override
  ConsumerState<_PhoneDialog> createState() => _PhoneDialogState();
}

class _PhoneDialogState extends ConsumerState<_PhoneDialog> {
  final _formKey = GlobalKey<FormState>();
  final _phone = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(profileRepositoryProvider).setMyPhone(_phone.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = friendlyAuthError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add your mobile number'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'A mobile number is needed before you borrow or lend. The other '
              'person sees it only after the payment is verified.',
            ),
            const SizedBox(height: 12),
            AppTextField(
              label: 'Mobile number',
              controller: _phone,
              keyboardType: TextInputType.phone,
              hintText: '98XXXXXXXX',
              validator: NepaliPhone.validate,
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: BrandColors.danger)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Not now'),
        ),
        TextButton(
          onPressed: _busy ? null : _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
