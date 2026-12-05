import 'package:equatable/equatable.dart';

import 'image_upload.dart';

/// What one user may see about another (`get_user_trust`, Build 1.5).
class UserTrust extends Equatable {
  const UserTrust({
    required this.userId,
    required this.firstName,
    required this.idVerified,
    required this.phoneAdded,
    required this.completedRentals,
    required this.badges,
    this.avatarUrl,
    this.rating,
    this.ratingCount = 0,
    this.memberSince,
    this.legalName,
    this.deleted = false,
  });

  /// [avatarUrl] is the public URL the repository built from `avatar_path`.
  factory UserTrust.fromJson(Map<String, dynamic> json, {String? avatarUrl}) =>
      UserTrust(
        userId: json['user_id'] as String,
        firstName: (json['first_name'] as String?) ?? 'User',
        idVerified: (json['id_verified'] as bool?) ?? false,
        phoneAdded: (json['phone_added'] as bool?) ?? false,
        completedRentals: (json['completed_rentals'] as num?)?.toInt() ?? 0,
        badges: [
          for (final b in (json['badges'] as List? ?? const [])) '$b',
        ],
        avatarUrl: avatarUrl,
        rating: (json['rating'] as num?)?.toDouble(),
        ratingCount: (json['rating_count'] as num?)?.toInt() ?? 0,
        memberSince: json['member_since'] as String?,
        legalName: json['legal_name'] as String?,
        deleted: (json['deleted'] as bool?) ?? false,
      );

  final String userId;
  final String firstName;

  /// Checked by an admin (no automatic face matching).
  final bool idVerified;
  final bool phoneAdded;
  final int completedRentals;

  /// id_verified, phone_added, experienced (5+ completed), top_rated (4.5+ from 3+ reviews).
  final List<String> badges;
  final String? avatarUrl;
  final double? rating;
  final int ratingCount;

  /// "YYYY-MM".
  final String? memberSince;

  /// Only for the user themself and admins.
  final String? legalName;
  final bool deleted;

  @override
  List<Object?> get props => [
        userId,
        firstName,
        idVerified,
        phoneAdded,
        completedRentals,
        badges,
        avatarUrl,
        rating,
        ratingCount,
        memberSince,
        legalName,
        deleted,
      ];
}

/// Trust summary and the profile photo (Build 1.5): `get_user_trust`, `set_my_avatar`, bucket `avatars`.
abstract class TrustRepository {
  Future<UserTrust> trust(String userId);

  /// Uploads to `avatars/<own id>/` and makes it the profile photo. Returns the public URL.
  Future<String> uploadAvatar(ImageUpload photo);

  Future<void> removeAvatar();
}
