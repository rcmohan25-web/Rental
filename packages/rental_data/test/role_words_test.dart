import 'package:flutter_test/flutter_test.dart';
import 'package:rental_data/rental_data.dart';

/// The database keeps its old words: `renter` and `lender_*` are the Owner (lends the item, earns
/// the fee), `borrower` and `borrower_*` the Renter (takes the item, gets the deposit back).
/// A mix-up would show or pay the wrong person, so every old value is checked here (ADR-007).
void main() {
  const lends = 'person-who-lends';
  const takes = 'person-who-takes';

  test('stored role values name the right side', () {
    expect(TermsAudience.fromWire('renter'), TermsAudience.owner);
    expect(TermsAudience.fromWire('borrower'), TermsAudience.renter);
    expect(ReviewerRole.fromWire('renter'), ReviewerRole.owner);
    expect(ReviewerRole.fromWire('borrower'), ReviewerRole.renter);
    expect(NotificationRole.fromWire('renter'), NotificationRole.owner);
    expect(NotificationRole.fromWire('borrower'), NotificationRole.renter);
    expect(
      BookingStatus.fromWire('renter_accepted'),
      BookingStatus.ownerAccepted,
    );
  });

  test('the app sends the stored values, not the new words', () {
    expect(TermsAudience.owner.wire, 'renter');
    expect(TermsAudience.renter.wire, 'borrower');
    expect(BookingStatus.ownerAccepted.wire, 'renter_accepted');
  });

  test('the labels people read use the new words', () {
    expect(TermsAudience.owner.label, 'Owner');
    expect(TermsAudience.renter.label, 'Renter');
    expect(ReviewerRole.owner.label, 'Owner');
    expect(ReviewerRole.renter.label, 'Renter');
  });

  test('a booking keeps its two people, who pays and who earns', () {
    final json = {
      'id': 'b1',
      'item_id': 'i1',
      'lender_id': lends,
      'borrower_id': takes,
      'start_date': '2026-12-10',
      'end_date': '2026-12-12',
      'status': 'renter_accepted',
      'rental_days': 3,
      'agreed_daily_rate': 1000,
      'rental_fee': 3000,
      'deposit_amount': 4000,
      'commission_amount': 300,
      'lender_earning': 2700,
      'declared_value_snapshot': 20000,
      'commission_rate': 0.1,
      'deposit_rate': 0.2,
      'late_fee_multiplier': 1.5,
      'return_grace_hours': 24,
      'created_at': '2026-12-01T00:00:00Z',
      'updated_at': '2026-12-01T00:00:00Z',
    };
    final b = Booking.fromJson(json);
    expect(b.ownerId, lends);
    expect(b.renterId, takes);
    expect(b.ownerEarning, 2700);
    final back = b.toJson();
    expect(back['lender_id'], lends);
    expect(back['borrower_id'], takes);
    expect(back['lender_earning'], 2700);
  });

  test('the earning goes to the Owner, the deposit back to the Renter', () {
    expect(ledgerTypeFromDb('lender_earning'), LedgerEntryType.ownerEarning);
    expect(ledgerTypeFromDb('deposit_refund'), LedgerEntryType.depositRefund);
    expect(ledgerTypeLabel(LedgerEntryType.ownerEarning), 'Owner earning');
  });

  test('accepted terms: the side that ticked', () {
    AcceptedTerms ticked(String role) => AcceptedTerms.fromJson({
          'acceptance_id': 'a1',
          'booking_id': 'b1',
          'start_date': '2026-12-10',
          'end_date': '2026-12-12',
          'role': role,
          'accepted_at': '2026-12-04T10:00:00Z',
          'terms': {
            'id': 't1',
            'audience': role,
            'title': '$role terms',
            'version': '1',
            'content': 'Text.',
            'status': 'published',
            'created_at': '2026-11-01T00:00:00Z',
          },
        });
    expect(ticked('renter').asOwner, isTrue);
    expect(ticked('renter').terms.audience, TermsAudience.owner);
    expect(ticked('borrower').asOwner, isFalse);
    expect(ticked('borrower').terms.audience, TermsAudience.renter);
  });

  test('text made by the database is shown in the new words', () {
    expect(termsTitleFromDb('renter terms'), 'Owner terms');
    expect(termsTitleFromDb('borrower terms'), 'Renter terms');
    expect(termsTitleFromDb('House rules'), 'House rules');
    // Both words at once: neither may be replaced twice.
    expect(
      roleWordsFromDb('General, borrower and renter terms are published.'),
      'General, renter and owner terms are published.',
    );
    expect(roleWordsFromDb('The Renter pays.'), 'The Renter pays.');
    final check = ReleaseCheck.fromJson({
      'key': 'terms_active',
      'level': 'fail',
      'detail': 'No active terms for: renter',
    });
    expect(check.detail, 'No active terms for: owner');
  });

  test('a review by a person without a name says Renter', () {
    ItemReview by(String? name) => ItemReview.fromJson({
          'rating': 5,
          'reviewer_first_name': name,
          'created_at': '2026-12-04T10:00:00Z',
        });
    expect(by('Borrower').reviewerFirstName, 'Renter');
    expect(by(null).reviewerFirstName, 'Renter');
    expect(by('Bina').reviewerFirstName, 'Bina');
  });
}
