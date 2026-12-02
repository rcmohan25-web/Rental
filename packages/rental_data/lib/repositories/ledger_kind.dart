import '../models/models.dart';

/// `ledger_entries.kind` in the database is `lender_earning` or `deposit_refund`. The frozen model
/// enum calls the first one `renter_earning`, so every repository reads the kind through this
/// function instead of [LedgerEntryType.fromWire]. Owner: Mohan (Build 0.6).
LedgerEntryType ledgerTypeFromDb(String value) => value == 'lender_earning'
    ? LedgerEntryType.renterEarning
    : LedgerEntryType.fromWire(value);

/// Text for one ledger kind, the same in the admin panel and the app.
String ledgerTypeLabel(LedgerEntryType type) => switch (type) {
      LedgerEntryType.renterEarning => 'Renter earning',
      LedgerEntryType.depositRefund => 'Deposit refund',
      LedgerEntryType.rentalFee => 'Rental fee',
      LedgerEntryType.commission => 'Sapati commission',
      LedgerEntryType.lateFee => 'Late fee',
      LedgerEntryType.damageDeduction => 'Damage deduction',
      LedgerEntryType.claimRecoverable => 'Claim to recover',
    };

/// Text for one ledger status.
String ledgerStatusLabel(LedgerStatus status) => switch (status) {
      LedgerStatus.onHold => 'On hold',
      LedgerStatus.due => 'Due',
      LedgerStatus.paid => 'Paid',
      LedgerStatus.cancelled => 'Cancelled',
    };

/// Reads a whole-NPR amount that may arrive as `9450`, `9450.0` or `"9450.00"`.
int? nprOrNull(Object? value) {
  if (value == null) return null;
  if (value is num) return value.round();
  if (value is String) return num.tryParse(value)?.round();
  return null;
}
