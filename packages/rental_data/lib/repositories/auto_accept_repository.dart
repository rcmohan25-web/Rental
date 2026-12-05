import 'package:equatable/equatable.dart';

/// One listing with its auto-accept switch.
class AutoAcceptListing extends Equatable {
  const AutoAcceptListing({
    required this.itemId,
    required this.title,
    required this.autoAccept,
    required this.status,
  });

  factory AutoAcceptListing.fromJson(Map<String, dynamic> json) =>
      AutoAcceptListing(
        itemId: json['id'] as String,
        title: (json['title'] as String?) ?? 'Listing',
        autoAccept: (json['auto_accept'] as bool?) ?? false,
        status: (json['status'] as String?) ?? 'draft',
      );

  final String itemId;
  final String title;
  final bool autoAccept;

  /// draft, active or paused.
  final String status;

  @override
  List<Object?> get props => [itemId, title, autoAccept, status];
}

/// Everything the auto-accept screen needs (`get_auto_accept_status`).
class AutoAcceptStatus extends Equatable {
  const AutoAcceptStatus({
    required this.termsAccepted,
    required this.kycVerified,
    required this.gatewayOn,
    required this.listings,
    this.termsId,
    this.termsVersion,
    this.termsBody,
    this.holdMinutes,
  });

  factory AutoAcceptStatus.fromJson(Map<String, dynamic> json) =>
      AutoAcceptStatus(
        termsId: json['terms_id'] as String?,
        termsVersion: json['terms_version'] as String?,
        termsBody: json['terms_content'] as String?,
        termsAccepted: (json['terms_accepted'] as bool?) ?? false,
        kycVerified: (json['kyc_verified'] as bool?) ?? false,
        gatewayOn: (json['gateway_on'] as bool?) ?? false,
        holdMinutes: (json['hold_minutes'] as num?)?.toInt(),
        listings: [
          for (final e in (json['items'] as List? ?? const []))
            AutoAcceptListing.fromJson(Map<String, dynamic>.from(e as Map)),
        ],
      );

  /// The active renter terms version (the standing tick covers exactly this version).
  final String? termsId;
  final String? termsVersion;

  /// The text of that version, shown before the standing tick.
  final String? termsBody;
  final bool termsAccepted;
  final bool kycVerified;

  /// Instant bookings are paid with eSewa only, so eSewa must be on.
  final bool gatewayOn;
  final int? holdMinutes;
  final List<AutoAcceptListing> listings;

  /// What still blocks turning auto-accept on, or null when nothing does.
  String? get blocker {
    if (!kycVerified) return 'KYC_NOT_VERIFIED';
    if (!gatewayOn) return 'GATEWAY_DISABLED';
    if (!termsAccepted) return 'TERMS_NOT_ACCEPTED';
    return null;
  }

  @override
  List<Object?> get props => [
        termsId,
        termsVersion,
        termsBody,
        termsAccepted,
        kycVerified,
        gatewayOn,
        holdMinutes,
        listings,
      ];
}

/// Renter auto-accept (Build 1.4): RPCs `get_auto_accept_status`, `accept_standing_renter_terms`,
/// `set_auto_accept`. Owner: Srijan (built by Mohan).
abstract class AutoAcceptRepository {
  Future<AutoAcceptStatus> status();

  /// One tick for the current renter terms version. TERMS_VERSION_MISMATCH when [termsId] is not active.
  Future<AutoAcceptStatus> acceptStandingTerms({
    required String termsId,
    required String appVersion,
  });

  /// [itemId] null = every own listing ("apply to all"). Turning on needs a verified ID
  /// (KYC_NOT_VERIFIED), the standing tick (TERMS_NOT_ACCEPTED) and eSewa on (GATEWAY_DISABLED).
  /// Returns how many listings changed.
  Future<int> setAutoAccept({String? itemId, required bool enabled});
}
