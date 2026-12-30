import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../shared/notification_bell.dart';
import '../../../shared/push/push_controller.dart';
import '../../auth/application/auth_error_messages.dart';
import '../../auth/application/auth_providers.dart';
import '../../messages/application/messages_providers.dart';
import '../application/profile_providers.dart';
import 'widgets/kyc_status_banner.dart';
import 'widgets/profile_photo_card.dart';

/// Profile tab: edit name, phone and area, see the ID status, sign out.
class ProfileKycScreen extends ConsumerWidget {
  const ProfileKycScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(myProfileProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: const [NotificationBell()],
      ),
      body: profile.when(
        loading: () => const LoadingView(message: 'Loading profile'),
        error: (e, _) =>
            ErrorState(onRetry: () => ref.invalidate(myProfileProvider)),
        data: (p) => _ProfileBody(profile: p),
      ),
    );
  }
}

class _ProfileBody extends ConsumerStatefulWidget {
  const _ProfileBody({required this.profile});

  final Profile profile;

  @override
  ConsumerState<_ProfileBody> createState() => _ProfileBodyState();
}

class _ProfileBodyState extends ConsumerState<_ProfileBody> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(
    text: widget.profile.fullName,
  );
  late final TextEditingController _phone = TextEditingController(
    text: widget.profile.phone ?? '',
  );
  late Area? _area = widget.profile.area;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(profileRepositoryProvider).updateMyProfile(
            fullName: _name.text,
            phone: _phone.text,
            area: _area,
          );
      ref.invalidate(myProfileProvider);
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(successMessage('Profile saved.'));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = friendlyAuthError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final kyc = ref.watch(myKycStatusProvider);
    final unread = ref.watch(unreadConversationsProvider).value?.total ?? 0;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Profile photo and own trust badges.
        ProfilePhotoCard(profile: widget.profile),
        const SizedBox(height: 12),
        kyc.when(
          loading: () => const InlineLoading(),
          error: (e, _) => ErrorState(
            message: 'Could not load your ID status.',
            onRetry: () => ref.invalidate(myKycStatusProvider),
          ),
          data: (info) => KycStatusBanner(
            info: info,
            onAction: () => context.push('/profile/verify-id'),
          ),
        ),
        const SizedBox(height: 20),
        Text('Your details', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        Form(
          key: _formKey,
          child: Column(
            children: [
              AppTextField(
                label: 'Full name',
                controller: _name,
                textInputAction: TextInputAction.next,
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Enter your name.' : null,
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Mobile number',
                controller: _phone,
                keyboardType: TextInputType.phone,
                helperText: 'Needed before you borrow or lend. Shared with the '
                    'other person of a booking only after payment is verified.',
                autofillHints: const [AutofillHints.telephoneNumber],
                // Nobody has to add it here, but a saved number cannot be emptied.
                validator: (v) =>
                    (v ?? '').trim().isEmpty && widget.profile.phone == null
                        ? null
                        : NepaliPhone.validate(v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<Area>(
                isExpanded: true,
                initialValue: _area,
                decoration: const InputDecoration(labelText: 'Area'),
                items: [
                  for (final area in Area.values)
                    DropdownMenuItem(value: area, child: Text(area.label)),
                ],
                onChanged: (value) => setState(() => _area = value),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                FormError(_error!),
              ],
              const SizedBox(height: 16),
              PrimaryButton(label: 'Save', loading: _saving, onPressed: _save),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Card(
          child: Column(
            children: [
              // Where Owners deliver.
              ListTile(
                leading: const Icon(Icons.location_on_outlined),
                title: const Text('Delivery address'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/delivery/address'),
              ),
              ListTile(
                leading: const Icon(Icons.favorite_border),
                title: const Text('Saved listings'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/profile/saved'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.chat_bubble_outline),
                title: const Text('Messages'),
                subtitle: unread == 0 ? null : Text('$unread new'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/messages'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.notifications_none),
                title: const Text('Notifications'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/notifications'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.tune),
                title: const Text('Push and e-mail settings'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/notifications/settings'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.lock_outline),
                title: const Text('Change password'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/profile/change-password'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.alternate_email),
                title: const Text('Change e-mail'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/profile/change-email'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: const Text('Terms you accepted'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/profile/terms'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.privacy_tip_outlined),
                title: const Text('Privacy policy'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/privacy'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.support_agent),
                title: const Text('Help and contact'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/help'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.info_outline),
                title: const Text('About ${AppConstants.appName}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/profile/about'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SecondaryButton(
          label: 'Sign out',
          icon: Icons.logout,
          onPressed: () async {
            // This phone stops receiving pushes for this account.
            await ref.read(pushControllerProvider).beforeSignOut();
            await ref.read(authRepositoryProvider).signOut();
          },
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => context.push('/profile/delete-account'),
          style: TextButton.styleFrom(foregroundColor: BrandColors.danger),
          child: const Text('Delete my account'),
        ),
        const SizedBox(height: 8),
        const Text(
          '${AppConstants.appName} is run by ${AppConstants.companyName}.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: BrandColors.textMuted),
        ),
      ],
    );
  }
}
