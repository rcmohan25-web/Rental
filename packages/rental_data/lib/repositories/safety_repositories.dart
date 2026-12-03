import '../models/models.dart';

/// "Report this listing" and "Report this person" (RPC `submit_report`). The reason must be 5 to 500
/// characters. Errors: REASON_REQUIRED, INVALID_VALUE, ALREADY_REPORTED, NOT_ALLOWED (own listing or
/// yourself), CANNOT_TARGET_ADMIN, ITEM_UNAVAILABLE. Owner: Mohan (Build 0.7).
abstract class ReportRepository {
  Future<void> reportItem({required String itemId, required String reason});

  Future<void> reportUser({required String userId, required String reason});
}

/// Saved listings (table `favourites`, own rows only; RPC `toggle_favourite`). Owner: Mohan (Build 0.7).
abstract class FavouriteRepository {
  /// Ids of the listings the user saved.
  Future<Set<String>> myFavouriteIds();

  /// Saves or removes [itemId]; returns true when it is saved now. ITEM_UNAVAILABLE when saving a
  /// listing that is paused or deleted.
  Future<bool> toggle(String itemId);

  /// The saved listings that are still public, newest saved first.
  Future<List<Item>> myFavourites();
}

/// What happened when the account was deleted. [warnings] are clean-up steps that failed after the
/// profile was already anonymised (an admin finishes them).
class AccountDeletionResult {
  const AccountDeletionResult({this.warnings = const []});

  final List<String> warnings;
}

/// Deletes the signed-in user's own account through the `delete-user` Edge Function, which calls
/// `request_account_deletion` as the user. Errors: ACTIVE_BOOKINGS_EXIST, OPEN_CASE_EXISTS,
/// PAYOUT_PENDING, CANNOT_TARGET_ADMIN, INVALID_STATE. Owner: Mohan (Build 0.7).
abstract class AccountRepository {
  Future<AccountDeletionResult> deleteMyAccount();
}
