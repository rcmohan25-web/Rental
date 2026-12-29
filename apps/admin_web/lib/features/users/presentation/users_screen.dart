import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_error_messages.dart';
import '../../shell/application/admin_providers.dart';
import '../../shell/presentation/ask_reason_dialog.dart';
import '../application/users_providers.dart';

StatusTone _kycTone(KycStatus s) => switch (s) {
      KycStatus.verified => StatusTone.success,
      KycStatus.pending => StatusTone.warning,
      KycStatus.none || KycStatus.rejected => StatusTone.danger,
    };

String _kycLabel(KycStatus s) => switch (s) {
      KycStatus.verified => 'ID checked',
      KycStatus.pending => 'ID waiting',
      KycStatus.none => 'No ID',
      KycStatus.rejected => 'ID rejected',
    };

/// Users: search by name or phone, see ID and account status, suspend or reactivate with a
/// reason (audited). A suspended user cannot request, accept, pay or list. Soft delete comes
/// with account deletion.
class UsersScreen extends ConsumerStatefulWidget {
  const UsersScreen({super.key});

  @override
  ConsumerState<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends ConsumerState<UsersScreen> {
  final TextEditingController _search = TextEditingController();
  String _query = '';
  final Set<String> _busy = {};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _setStatus(AdminUserRow user, AccountStatus status) async {
    final suspend = status == AccountStatus.suspended;
    final reason = await askReason(
      context,
      title: suspend
          ? 'Suspend ${user.displayName}?'
          : 'Reactivate ${user.displayName}?',
      hint: suspend
          ? 'Why? Kept in the audit log. Open bookings continue.'
          : 'Why? Kept in the audit log.',
      confirmLabel: suspend ? 'Suspend' : 'Reactivate',
    );
    if (reason == null || !mounted) return;
    setState(() => _busy.add(user.id));
    try {
      await ref.read(adminUserRepositoryProvider).setStatus(
            userId: user.id,
            status: status,
            reason: reason,
          );
      ref.invalidate(adminUsersProvider(_query));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              suspend ? 'Account suspended.' : 'Account reactivated.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(adminErrorText(e))));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(user.id));
    }
  }

  /// Records the name on the user's checked ID (audited). Shown to the other party of a
  /// booking from payment_verified and printed on the rental agreement.
  Future<void> _setLegalName(AdminUserRow u) async {
    final name = await askReason(
      context,
      title: 'Name on the checked ID of ${u.displayName}',
      hint: 'Full legal name exactly as on the ID',
      confirmLabel: 'Save',
    );
    if (name == null || !mounted) return;
    try {
      await ref
          .read(adminModerationRepositoryProvider)
          .setLegalName(u.id, name.trim().isEmpty ? null : name);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Legal name saved.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(adminErrorText(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final users = ref.watch(adminUsersProvider(_query));
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Users',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Reload',
                icon: const Icon(Icons.refresh),
                onPressed: () => ref.invalidate(adminUsersProvider(_query)),
              ),
            ],
          ),
          const Text(
            'Suspend an account that breaks the terms. Suspended users cannot '
            'send or accept requests, pay or publish listings; bookings already '
            'in progress continue. Every change needs a reason and is audited.',
            style: TextStyle(color: BrandColors.textMuted),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 420,
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Search by name or phone',
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear',
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _search.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
              onSubmitted: (text) => setState(() => _query = text.trim()),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: users.when(
              loading: () => const LoadingView(message: 'Loading users'),
              error: (e, _) => ErrorState(
                onRetry: () => ref.invalidate(adminUsersProvider(_query)),
              ),
              data: (list) => AdminDataTable(
                more: list.hasMore
                    ? MoreRows(
                        page: list,
                        onMore: () => ref
                            .read(adminUsersProvider(_query).notifier)
                            .loadMore(),
                      )
                    : null,
                emptyTitle: _query.isEmpty ? 'No users yet' : 'No match',
                columns: const [
                  'Name',
                  'Phone',
                  'Area',
                  'ID',
                  'Account',
                  'Open bookings',
                  'Joined',
                  '',
                ],
                rows: [
                  for (final u in list.items)
                    [
                      Text(
                        u.role == UserRole.admin
                            ? '${u.displayName} (admin)'
                            : u.displayName,
                      ),
                      Text(u.phone ?? '-'),
                      Text(u.area?.label ?? '-'),
                      StatusChip(
                        label: _kycLabel(u.kyc),
                        tone: _kycTone(u.kyc),
                      ),
                      StatusChip(
                        label: u.status == AccountStatus.active
                            ? 'Active'
                            : u.status == AccountStatus.suspended
                                ? 'Suspended'
                                : 'Deleted',
                        tone: u.status == AccountStatus.active
                            ? StatusTone.success
                            : StatusTone.danger,
                      ),
                      Text('${u.openBookings}'),
                      Text(Formatters.date(u.createdAt.toLocal())),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (u.role == UserRole.admin ||
                              u.status == AccountStatus.deleted)
                            const SizedBox.shrink()
                          else if (_busy.contains(u.id))
                            const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          else if (u.status == AccountStatus.active)
                            TextButton(
                              onPressed: () =>
                                  _setStatus(u, AccountStatus.suspended),
                              child: const Text('Suspend'),
                            )
                          else
                            TextButton(
                              onPressed: () =>
                                  _setStatus(u, AccountStatus.active),
                              child: const Text('Reactivate'),
                            ),
                          // The name on the checked ID.
                          if (u.status != AccountStatus.deleted)
                            TextButton(
                              onPressed: () => _setLegalName(u),
                              child: const Text('Legal name'),
                            ),
                        ],
                      ),
                    ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
