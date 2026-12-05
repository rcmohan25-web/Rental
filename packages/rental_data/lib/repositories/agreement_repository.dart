import 'package:equatable/equatable.dart';

int _int(Object? v) => v == null ? 0 : (v as num).round();
int? _intOrNull(Object? v) => v == null ? null : (v as num).round();

/// One party on the agreement (Borrower or Renter).
class AgreementParty extends Equatable {
  const AgreementParty({
    required this.name,
    this.legalName,
    this.phone,
    this.idVerified = false,
  });

  factory AgreementParty.fromJson(Map<String, dynamic>? json) {
    final j = json ?? const <String, dynamic>{};
    return AgreementParty(
      name: (j['name'] as String?) ?? '',
      legalName: j['legal_name'] as String?,
      phone: j['phone'] as String?,
      idVerified: (j['id_verified'] as bool?) ?? false,
    );
  }

  final String name;

  /// The name on the checked ID, set by an admin (Build 1.5). Null when not recorded yet.
  final String? legalName;
  final String? phone;
  final bool idVerified;

  /// The name printed on the agreement: the verified legal name when there is one.
  String get printedName =>
      (legalName != null && legalName!.trim().isNotEmpty) ? legalName! : name;

  @override
  List<Object?> get props => [name, legalName, phone, idVerified];
}

/// One accepted terms version listed on the agreement.
class AgreementTerms extends Equatable {
  const AgreementTerms({
    required this.role,
    required this.title,
    required this.version,
    required this.acceptedAt,
  });

  factory AgreementTerms.fromJson(Map<String, dynamic> json) => AgreementTerms(
        role: (json['role'] as String?) ?? '',
        title: (json['title'] as String?) ?? '',
        version: '${json['version'] ?? ''}',
        acceptedAt: DateTime.parse(json['accepted_at'] as String),
      );

  /// borrower or renter.
  final String role;
  final String title;
  final String version;
  final DateTime acceptedAt;

  @override
  List<Object?> get props => [role, title, version, acceptedAt];
}

/// The frozen rental agreement of a booking (`get_rental_agreement`, Build 1.7). Amounts are whole NPR.
class RentalAgreement extends Equatable {
  const RentalAgreement({
    required this.agreementNumber,
    required this.bookingId,
    required this.itemTitle,
    required this.startDate,
    required this.endDate,
    required this.rentalDays,
    required this.dailyRate,
    required this.rentalFee,
    required this.deposit,
    required this.deliveryFee,
    required this.commission,
    required this.renterEarning,
    required this.borrowerTotal,
    required this.borrower,
    required this.renter,
    required this.terms,
    required this.notes,
    required this.fingerprint,
    required this.issuedAt,
    required this.viewer,
    this.itemCategory,
    this.declaredValue,
    this.lateFeeMultiplierX100,
    this.deliveryAddress,
  });

  factory RentalAgreement.fromJson(Map<String, dynamic> json) {
    final item = (json['item'] as Map?)?.cast<String, dynamic>() ?? const {};
    final money = (json['money'] as Map?)?.cast<String, dynamic>() ?? const {};
    final delivery = (json['delivery'] as Map?)?.cast<String, dynamic>();
    final lateFactor = money['late_fee_multiplier'] as num?;
    return RentalAgreement(
      agreementNumber: (json['agreement_number'] as String?) ?? '',
      bookingId: json['booking_id'] as String,
      itemTitle: (item['title'] as String?) ?? '',
      itemCategory: item['category'] as String?,
      declaredValue: _intOrNull(item['declared_value']),
      startDate: DateTime.parse(json['start_date'] as String),
      endDate: DateTime.parse(json['end_date'] as String),
      rentalDays: _int(json['rental_days']),
      dailyRate: _int(money['daily_rate']),
      rentalFee: _int(money['rental_fee']),
      deposit: _int(money['deposit_amount']),
      deliveryFee: _int(money['delivery_fee']),
      commission: _int(money['commission_amount']),
      renterEarning: _int(money['lender_earning']),
      borrowerTotal: _int(money['borrower_total']),
      lateFeeMultiplierX100:
          lateFactor == null ? null : (lateFactor * 100).round(),
      borrower: AgreementParty.fromJson(
        (json['borrower'] as Map?)?.cast<String, dynamic>(),
      ),
      renter: AgreementParty.fromJson(
        (json['renter'] as Map?)?.cast<String, dynamic>(),
      ),
      deliveryAddress: delivery?['address'] as String?,
      terms: [
        for (final t in (json['terms'] as List? ?? const []))
          AgreementTerms.fromJson((t as Map).cast<String, dynamic>()),
      ],
      notes: [for (final n in (json['notes'] as List? ?? const [])) '$n'],
      fingerprint: (json['fingerprint'] as String?) ?? '',
      issuedAt: DateTime.parse(json['issued_at'] as String),
      viewer: (json['viewer'] as String?) ?? 'borrower',
    );
  }

  /// For example "RA-1A2B3C4D5E".
  final String agreementNumber;
  final String bookingId;
  final String itemTitle;
  final String? itemCategory;
  final int? declaredValue;
  final DateTime startDate;
  final DateTime endDate;
  final int rentalDays;
  final int dailyRate;
  final int rentalFee;
  final int deposit;
  final int deliveryFee;
  final int commission;
  final int renterEarning;
  final int borrowerTotal;

  /// 150 = 1.5x.
  final int? lateFeeMultiplierX100;
  final AgreementParty borrower;
  final AgreementParty renter;
  final String? deliveryAddress;
  final List<AgreementTerms> terms;
  final List<String> notes;

  /// SHA-256 of the frozen content, printed on every page.
  final String fingerprint;
  final DateTime issuedAt;

  /// borrower, renter or admin.
  final String viewer;

  /// The fingerprint in groups of eight for print, for example "1a2b3c4d 5e6f...".
  String get groupedFingerprint {
    final out = StringBuffer();
    for (var i = 0; i < fingerprint.length; i += 8) {
      if (i > 0) out.write(' ');
      out.write(
        fingerprint.substring(
          i,
          i + 8 > fingerprint.length ? fingerprint.length : i + 8,
        ),
      );
    }
    return out.toString();
  }

  @override
  List<Object?> get props => [
        agreementNumber,
        bookingId,
        itemTitle,
        itemCategory,
        declaredValue,
        startDate,
        endDate,
        rentalDays,
        dailyRate,
        rentalFee,
        deposit,
        deliveryFee,
        commission,
        renterEarning,
        borrowerTotal,
        lateFeeMultiplierX100,
        borrower,
        renter,
        deliveryAddress,
        terms,
        notes,
        fingerprint,
        issuedAt,
        viewer,
      ];
}

/// The rental agreement (Build 1.7): ready from payment_verified, for the two parties and admins.
abstract class AgreementRepository {
  /// Throws AGREEMENT_NOT_READY before the payment is verified.
  Future<RentalAgreement> agreement(String bookingId);

  /// True when [fingerprint] (any case, spaces allowed) matches the issued agreement.
  Future<bool> verify(String bookingId, String fingerprint);
}
