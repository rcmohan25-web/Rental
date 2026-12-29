import 'package:rental_core/rental_core.dart' show AppException, ListPage;

import '../../models/models.dart';
import '../admin_user_repository.dart';
import 'fake_data.dart';
import 'fake_identity_store.dart';

/// In-memory Users screen: the accounts of the shared [FakeIdentityStore] (sign-ups in this
/// session) plus four demo people.
class FakeAdminUserRepository implements AdminUserRepository {
  FakeAdminUserRepository({
    FakeIdentityStore? identity,
    this.latency = Duration.zero,
  }) : identity = identity ?? FakeIdentityStore();

  final FakeIdentityStore identity;
  final Duration latency;

  /// Status changes made here (the identity fakes have no account status).
  final Map<String, AccountStatus> _status = {};

  static final DateTime _demoCreated = DateTime.utc(2026, 11, 20);

  static final List<AdminUserRow> _demo = [
    AdminUserRow(
      id: FakeData.ownerPrasantaId,
      displayName: 'Prasanta Shrestha',
      role: UserRole.user,
      status: AccountStatus.active,
      kyc: KycStatus.verified,
      createdAt: _demoCreated,
      phone: '9800000001',
      area: Area.lalitpur,
      openBookings: 3,
    ),
    AdminUserRow(
      id: FakeData.ownerSitaId,
      displayName: 'Sita Maharjan',
      role: UserRole.user,
      status: AccountStatus.active,
      kyc: KycStatus.verified,
      createdAt: _demoCreated,
      phone: '9800000003',
      area: Area.bhaktapur,
      openBookings: 2,
    ),
    AdminUserRow(
      id: FakeData.ownerAayushId,
      displayName: 'Aayush Karki',
      role: UserRole.user,
      status: AccountStatus.active,
      kyc: KycStatus.pending,
      createdAt: _demoCreated,
      phone: '9800000004',
      area: Area.kathmandu,
      openBookings: 2,
    ),
    AdminUserRow(
      id: FakeData.otherRenterId,
      displayName: 'Bikash Thapa',
      role: UserRole.user,
      status: AccountStatus.active,
      kyc: KycStatus.verified,
      createdAt: _demoCreated,
      phone: '9800000002',
      area: Area.kathmandu,
      openBookings: 4,
    ),
  ];

  AdminUserRow _withStatus(AdminUserRow row) {
    final status = _status[row.id];
    if (status == null) return row;
    return AdminUserRow(
      id: row.id,
      displayName: row.displayName,
      role: row.role,
      status: status,
      kyc: row.kyc,
      createdAt: row.createdAt,
      phone: row.phone,
      area: row.area,
      openBookings: row.openBookings,
    );
  }

  List<AdminUserRow> _all() => [
        for (final a in identity.accounts)
          AdminUserRow(
            id: a.id,
            displayName: a.fullName,
            role: a.role,
            status: AccountStatus.active,
            kyc: a.kyc,
            createdAt: a.createdAt,
            phone: a.phone,
            area: a.area,
          ),
        ..._demo,
      ].map(_withStatus).toList();

  @override
  Future<ListPage<AdminUserRow>> listUsers({
    String? search,
    String? after,
    int limit = ListPage.size,
  }) async {
    await Future<void>.delayed(latency);
    final q = search?.trim().toLowerCase() ?? '';
    final rows = _all()
        .where(
          (u) =>
              q.isEmpty ||
              u.displayName.toLowerCase().contains(q) ||
              (u.phone ?? '').contains(q),
        )
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return ListPage.part(rows, after, limit);
  }

  @override
  Future<void> setStatus({
    required String userId,
    required AccountStatus status,
    required String reason,
  }) async {
    await Future<void>.delayed(latency);
    if (status == AccountStatus.deleted) {
      throw const AppException('Not allowed.', code: 'INVALID_VALUE');
    }
    if (reason.trim().isEmpty) {
      throw const AppException('Reason needed.', code: 'REASON_REQUIRED');
    }
    final matches = _all().where((u) => u.id == userId);
    if (matches.isEmpty) {
      throw const AppException('Unknown user.', code: 'INVALID_VALUE');
    }
    if (matches.first.role == UserRole.admin) {
      throw const AppException('Admin.', code: 'CANNOT_TARGET_ADMIN');
    }
    _status[userId] = status;
  }
}
