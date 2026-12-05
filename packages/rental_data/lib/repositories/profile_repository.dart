import '../models/models.dart';

/// The signed-in user's own profile. Role, account status and KYC status are
/// read-only for the user (changed only by admin RPCs).
abstract class ProfileRepository {
  /// `profiles` joined with the owner-only `profile_private` row.
  Future<Profile> getMyProfile();

  /// Writes the display name (profiles) and the area (profile_private). A
  /// non-empty [phone] is saved through [setMyPhone]; null or empty leaves the
  /// saved number unchanged (Build 1.1: the number is required, it cannot be
  /// cleared from the app).
  Future<Profile> updateMyProfile({
    required String fullName,
    String? phone,
    Area? area,
  });

  /// Saves the signed-in user's mobile number (RPC `set_my_phone`) and returns
  /// it in the ten-digit form. Errors: INVALID_PHONE, PHONE_TAKEN.
  Future<String> setMyPhone(String phone);
}
