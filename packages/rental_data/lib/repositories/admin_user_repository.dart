import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:equatable/equatable.dart';

import '../models/json_helpers.dart';
import '../models/models.dart';
import 'ledger_kind.dart';

/// One account in the admin Users screen.
class AdminUserRow extends Equatable {
  const AdminUserRow({
    required this.id,
    required this.displayName,
    required this.role,
    required this.status,
    required this.kyc,
    required this.createdAt,
    this.phone,
    this.area,
    this.openBookings = 0,
  });

  /// Reads one element of `admin_list_users`.
  factory AdminUserRow.fromJson(Map<String, dynamic> json) {
    final areaWire = json['area'] as String?;
    Area? area;
    for (final a in Area.values) {
      if (a.wire == areaWire) area = a;
    }
    return AdminUserRow(
      id: json['id'] as String,
      displayName: (json['display_name'] as String?) ?? '',
      role: UserRole.fromWire((json['role'] as String?) ?? 'user'),
      status: AccountStatus.fromWire((json['status'] as String?) ?? 'active'),
      kyc: KycStatus.fromWire((json['kyc_status'] as String?) ?? 'none'),
      createdAt: parseTimestamp(json['created_at']),
      phone: json['phone'] as String?,
      area: area,
      openBookings: nprOrNull(json['open_bookings']) ?? 0,
    );
  }

  final String id;
  final String displayName;
  final UserRole role;
  final AccountStatus status;
  final KycStatus kyc;
  final DateTime createdAt;
  final String? phone;
  final Area? area;

  /// Bookings that are not finished yet (as Renter or Owner).
  final int openBookings;

  @override
  List<Object?> get props => [
        id,
        displayName,
        role,
        status,
        kyc,
        createdAt,
        phone,
        area,
        openBookings,
      ];
}

/// Users screen (RPCs `admin_list_users`, `admin_set_user_status`). Soft delete is account deletion
/// (`request_account_deletion`).
abstract class AdminUserRepository {
  /// Newest first. [search] matches the name or the phone number.
  Future<ListPage<AdminUserRow>> listUsers({
    String? search,
    String? after,
    int limit = ListPage.size,
  });

  /// Suspends or reactivates an account. A [reason] is required (REASON_REQUIRED);
  /// admins cannot be targeted (CANNOT_TARGET_ADMIN).
  Future<void> setStatus({
    required String userId,
    required AccountStatus status,
    required String reason,
  });
}
