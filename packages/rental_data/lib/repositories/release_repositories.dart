import 'package:equatable/equatable.dart';
import 'package:rental_core/rental_core.dart' show SettingKeys;

import '../models/json_helpers.dart';
import '../models/models.dart';

// App status, "My accepted terms" and the admin go-live checks.
// RPCs: get_app_status, get_my_terms_acceptances, admin_release_status, admin_record_terms_review,
// admin_update_setting (min_app_version, service_notice). Contract: docs/api-contract.md v2.0, section 15.

List<Map<String, dynamic>> _rows(Object? value) => [
      for (final row in (value is List ? value : const []))
        Map<String, dynamic>.from(row as Map),
    ];

String? _text(Object? value) {
  if (value is! String) return null;
  final t = value.trim();
  return t.isEmpty ? null : t;
}

/// Compares two "major.minor.patch" versions; a "+build" suffix is ignored. Returns a negative number
/// when [a] is older than [b]. Parts that are missing or not numbers count as 0.
int compareAppVersions(String a, String b) {
  List<int> parts(String v) {
    final core = v.split('+').first.trim();
    final raw = core.split('.');
    return [
      for (var i = 0; i < 3; i++)
        i < raw.length ? (int.tryParse(raw[i]) ?? 0) : 0,
    ];
  }

  final x = parts(a);
  final y = parts(b);
  for (var i = 0; i < 3; i++) {
    if (x[i] != y[i]) return x[i].compareTo(y[i]);
  }
  return 0;
}

/// `get_app_status`: the smallest app version still supported and an optional notice from Sapati.
/// Readable before sign-in.
class AppStatus extends Equatable {
  const AppStatus({this.minAppVersion, this.serviceNotice});

  factory AppStatus.fromJson(Map<String, dynamic> json) => AppStatus(
        minAppVersion: _text(json['min_app_version']),
        serviceNotice: _text(json['service_notice']),
      );

  static const AppStatus none = AppStatus();

  /// "1.0.0" or null (no version is too old).
  final String? minAppVersion;

  /// Shown as a banner when set. At most 280 characters.
  final String? serviceNotice;

  /// True when [currentVersion] (for example "1.0.0+3") is older than [minAppVersion].
  bool needsUpdate(String currentVersion) {
    final min = minAppVersion;
    return min != null && compareAppVersions(currentVersion, min) < 0;
  }

  @override
  List<Object?> get props => [minAppVersion, serviceNotice];
}

/// What Sapati publishes about itself. Every field is null until an admin fills
/// it in (Settings > Company details).
class CompanyDetails extends Equatable {
  const CompanyDetails({
    this.name,
    this.registrationNumber,
    this.pan,
    this.listingNumber,
    this.address,
    this.contactPerson,
    this.supportEmail,
    this.supportPhone,
  });

  factory CompanyDetails.fromJson(Map<String, dynamic> json) => CompanyDetails(
        name: _text(json[SettingKeys.companyName]),
        registrationNumber: _text(json[SettingKeys.companyRegistrationNumber]),
        pan: _text(json[SettingKeys.companyPan]),
        listingNumber: _text(json[SettingKeys.companyListingNumber]),
        address: _text(json[SettingKeys.companyAddress]),
        contactPerson: _text(json[SettingKeys.companyContactPerson]),
        supportEmail: _text(json[SettingKeys.supportEmail]),
        supportPhone: _text(json[SettingKeys.supportPhone]),
      );

  final String? name;
  final String? registrationNumber;
  final String? pan;
  final String? listingNumber;
  final String? address;
  final String? contactPerson;
  final String? supportEmail;
  final String? supportPhone;

  /// The app never hints at a registration that is not on file.
  bool get hasRegistration => name != null && registrationNumber != null;

  @override
  List<Object?> get props => [
        name,
        registrationNumber,
        pan,
        listingNumber,
        address,
        contactPerson,
        supportEmail,
        supportPhone,
      ];
}

/// The published privacy policy.
class PrivacyPolicy extends Equatable {
  const PrivacyPolicy({
    required this.version,
    required this.body,
    required this.publishedAt,
    required this.reviewed,
  });

  factory PrivacyPolicy.fromJson(Map<String, dynamic> json) => PrivacyPolicy(
        version: '${json['version']}',
        body: json['content'] as String,
        publishedAt: parseTimestamp(json['published_at']),
        reviewed: json['reviewed'] == true,
      );

  final String version;
  final String body;
  final DateTime publishedAt;

  /// True once an admin recorded the legal review. Until then the app labels
  /// the text as a draft.
  final bool reviewed;

  @override
  List<Object?> get props => [version, body, publishedAt, reviewed];
}

/// `get_legal_info`: company details and privacy policy. Readable before
/// sign-in.
class LegalInfo extends Equatable {
  const LegalInfo({this.company = const CompanyDetails(), this.privacy});

  factory LegalInfo.fromJson(Map<String, dynamic> json) => LegalInfo(
        company: json['company'] is Map
            ? CompanyDetails.fromJson(
                Map<String, dynamic>.from(json['company'] as Map),
              )
            : const CompanyDetails(),
        privacy: json['privacy'] is Map
            ? PrivacyPolicy.fromJson(
                Map<String, dynamic>.from(json['privacy'] as Map),
              )
            : null,
      );

  final CompanyDetails company;

  /// Null while no policy is published.
  final PrivacyPolicy? privacy;

  @override
  List<Object?> get props => [company, privacy];
}

/// One recorded tick of the terms box, with the exact text that was accepted
/// (`get_my_terms_acceptances`). A recorded acceptance, not a certified e-signature.
class AcceptedTerms extends Equatable {
  const AcceptedTerms({
    required this.acceptanceId,
    required this.bookingId,
    required this.itemTitle,
    required this.startDate,
    required this.endDate,
    required this.role,
    required this.acceptedAt,
    required this.appVersion,
    required this.terms,
    required this.archived,
  });

  factory AcceptedTerms.fromJson(Map<String, dynamic> json) => AcceptedTerms(
        acceptanceId: json['acceptance_id'] as String,
        bookingId: json['booking_id'] as String,
        itemTitle: (json['item_title'] as String?) ?? 'Item',
        startDate: parseDate(json['start_date']),
        endDate: parseDate(json['end_date']),
        role: (json['role'] as String?) ?? 'borrower',
        acceptedAt: parseTimestamp(json['accepted_at']),
        appVersion: (json['app_version'] as String?) ?? '',
        terms: TermsDocument.fromJson(
          Map<String, dynamic>.from(json['terms'] as Map),
        ),
        archived: (json['terms'] as Map)['archived'] == true,
      );

  final String acceptanceId;
  final String bookingId;
  final String itemTitle;
  final DateTime startDate;
  final DateTime endDate;

  /// 'borrower' or 'renter': the side the user ticked as.
  final String role;

  /// Server time of the tick.
  final DateTime acceptedAt;
  final String appVersion;

  /// The accepted version, including its full text.
  final TermsDocument terms;

  /// True when a newer version has replaced it since (the accepted text still applies to this booking).
  final bool archived;

  bool get asOwner => role == 'renter';

  @override
  List<Object?> get props => [
        acceptanceId,
        bookingId,
        itemTitle,
        startDate,
        endDate,
        role,
        acceptedAt,
        appVersion,
        terms,
        archived,
      ];
}

enum ReleaseLevel {
  ok('ok'),
  warn('warn'),
  fail('fail');

  const ReleaseLevel(this.wire);
  final String wire;

  static ReleaseLevel fromWire(String? value) => switch (value) {
        'ok' => ReleaseLevel.ok,
        'fail' => ReleaseLevel.fail,
        _ => ReleaseLevel.warn,
      };
}

/// One line of the go-live checklist.
class ReleaseCheck extends Equatable {
  const ReleaseCheck({
    required this.key,
    required this.label,
    required this.level,
    required this.detail,
  });

  factory ReleaseCheck.fromJson(Map<String, dynamic> json) => ReleaseCheck(
        key: json['key'] as String,
        label: (json['label'] as String?) ?? json['key'] as String,
        level: ReleaseLevel.fromWire(json['level'] as String?),
        detail: roleWordsFromDb((json['detail'] as String?) ?? ''),
      );

  final String key;
  final String label;
  final ReleaseLevel level;
  final String detail;

  @override
  List<Object?> get props => [key, label, level, detail];
}

/// An active terms version and its legal review state.
class ReleaseTerms extends Equatable {
  const ReleaseTerms({
    required this.id,
    required this.audience,
    required this.version,
    this.publishedAt,
    this.reviewedAt,
    this.reviewNote,
    this.reviewedByName,
  });

  factory ReleaseTerms.fromJson(Map<String, dynamic> json) => ReleaseTerms(
        id: json['id'] as String,
        audience: TermsAudience.fromWire(json['audience'] as String),
        version: '${json['version']}',
        publishedAt: parseTimestampOrNull(json['published_at']),
        reviewedAt: parseTimestampOrNull(json['reviewed_at']),
        reviewNote: json['review_note'] as String?,
        reviewedByName: json['reviewed_by_name'] as String?,
      );

  final String id;
  final TermsAudience audience;
  final String version;
  final DateTime? publishedAt;
  final DateTime? reviewedAt;
  final String? reviewNote;
  final String? reviewedByName;

  bool get reviewed => reviewedAt != null;

  @override
  List<Object?> get props => [
        id,
        audience,
        version,
        publishedAt,
        reviewedAt,
        reviewNote,
        reviewedByName,
      ];
}

/// `admin_release_status`.
class ReleaseStatus extends Equatable {
  const ReleaseStatus({
    required this.generatedAt,
    required this.checks,
    required this.terms,
    required this.app,
  });

  factory ReleaseStatus.fromJson(Map<String, dynamic> json) => ReleaseStatus(
        generatedAt: parseTimestamp(json['generated_at']),
        checks: [
          for (final r in _rows(json['checks'])) ReleaseCheck.fromJson(r),
        ],
        terms: [for (final r in _rows(json['terms'])) ReleaseTerms.fromJson(r)],
        app: json['app'] is Map
            ? AppStatus.fromJson(Map<String, dynamic>.from(json['app'] as Map))
            : AppStatus.none,
      );

  final DateTime generatedAt;
  final List<ReleaseCheck> checks;
  final List<ReleaseTerms> terms;
  final AppStatus app;

  int count(ReleaseLevel level) => checks.where((c) => c.level == level).length;

  /// No failing check. Warnings are allowed for the prototype.
  bool get readyForDemo => count(ReleaseLevel.fail) == 0;

  @override
  List<Object?> get props => [generatedAt, checks, terms, app];
}

/// App-wide status, read before and after sign-in.
abstract class AppStatusRepository {
  Future<AppStatus> status();
}

/// Company details and privacy policy, read before and after sign-in.
abstract class LegalInfoRepository {
  Future<LegalInfo> info();
}

/// The terms versions the signed-in user accepted, newest first.
abstract class TermsHistoryRepository {
  /// All of them, or only those of [bookingId] (NOT_ALLOWED when the user is not a party).
  Future<List<AcceptedTerms>> myAcceptedTerms({String? bookingId});
}

/// Admin go-live checklist and the two release settings.
abstract class AdminReleaseRepository {
  Future<ReleaseStatus> status();

  /// Records the legal sign-off of an active terms version. NOTE_REQUIRED without a note,
  /// INVALID_STATE when the version is not the active one.
  Future<void> recordTermsReview({
    required String termsId,
    required String note,
  });

  /// "1.2.3"; INVALID_VALUE otherwise.
  Future<void> setMinAppVersion(String version);

  /// At most 280 characters; an empty text removes the notice.
  Future<void> setServiceNotice(String notice);
}
