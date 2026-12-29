/// Wording required by the honesty rules (docs/honesty-rules.md).
/// Show these in the app exactly as written.
abstract final class HonestyTexts {
  static const String manualPayment = 'Manual payment (prototype)';
  static const String manualPaymentDetail =
      'You pay the platform outside the app (eSewa, Khalti or bank transfer) '
      'and upload proof. An admin verifies it. There is no payment gateway, '
      'escrow or insurance.';

  /// Shown above the static Sapati QR codes on the payment screen.
  static const String paymentQrInstruction =
      'Scan the Sapati QR code for eSewa, Khalti or bank transfer. Pay the '
      'exact total, then upload the screenshot and the payment reference.';
  static const String payoutsRecorded =
      'Payouts and refunds are recorded here, but paid outside the app by an '
      'admin.';
  static const String identityManual =
      'Verified means checked by an admin. No automatic face matching is used.';
  static const String termsTemplate =
      'Prototype terms, not legal advice. Sapati\'s legal team reviews the '
      'wording before real use.';

  /// Shown above a privacy policy without a recorded legal review.
  static const String privacyDraft =
      'Draft wording. No lawyer has approved this policy yet.';

  /// Shown while no privacy policy is published.
  static const String privacyNotPublished =
      'The full privacy policy is not published yet. This is a short summary '
      'of what the app does with your data.';

  /// The summary itself (also in About).
  static const String privacySummary =
      'Your ID and face photo are private: only Sapati admins see them, to '
      'check your identity. Handover ID and face photos of a booking without '
      'a dispute are deleted 30 days after it is completed. Phone numbers and '
      'exact addresses are shared only between the two people of a booking, '
      'and only after the payment is verified.';

  /// Shown while the company details are not filled in.
  static const String companyNotRegistered =
      'Sapati has not published its registration details yet.';
  static const String tickIsAcceptance =
      'Ticking this box records your acceptance. It is not a certified '
      'electronic signature.';
  static const String appliesToNewRequests =
      'Applies to new requests from now on.';

  /// Shown at ID upload and at handover (template wording, no specific law
  /// until Sapati's legal team confirms it).
  static const String idMisuseWarning =
      'Using another person\'s ID, submitting a false or altered document or '
      'photo, or letting someone else use your verified account is misuse of '
      'identity. It can lead to account suspension and may be punishable '
      'according to the law.';

  static const String idConsentNotice =
      'Your ID photo is stored privately. Only Sapati admins can see it, to '
      'check your identity. It is kept only as long as needed for that check '
      'and for any open case.';

  /// Shown on the dispute screens (legal action is offline).
  static const String legalOffline =
      'Legal action is an offline process. The app records evidence, '
      'deadlines and the case status. It files nothing and enforces nothing.';

  /// Shown where a deduction or a recoverable claim is decided.
  static const String claimsRecorded =
      'Deductions come only from the deposit Sapati holds. Anything above the '
      'deposit is recorded as a claim to recover offline, never charged by the '
      'app.';

  /// Shown above ratings and on the review form.
  static const String reviewsHonest =
      'Ratings come only from the two people of a completed booking, one '
      'each, and cannot be changed later. Report a review that breaks the '
      'terms to Sapati support.';

  /// Shown on the account deletion screen.
  static const String deletionKeepsRecords =
      'Your name, phone, area, payout details and ID photos are erased and '
      'your listings are removed. Booking, payment and ledger records stay, '
      'under "Deleted user", because Sapati must keep them.';

  /// Shown in the notification centre.
  static const String notificationsInApp =
      'Every notification appears here. Push and e-mail can be switched on '
      'or off in the notification settings.';

  /// Shown on the admin overview next to the job status.
  static const String jobsAutomatic =
      'Request expiry, overdue checks, reminders and escalation notices run '
      'on a schedule in the database. Escalating a case and every money '
      'decision stay with an admin.';

  /// Shown wherever eSewa appears (chip, checkout, admin list).
  static const String gatewayTestMode = 'Test mode: no real money';

  /// Shown on the eSewa checkout.
  static const String gatewayTestModeDetail =
      'eSewa runs in TEST MODE. Use an eSewa test account: no real money '
      'moves. Sapati checks the payment with eSewa before your booking is '
      'confirmed. Refunds and payouts are still made by hand.';

  /// The QR channels keep the admin check.
  static const String qrStillManual =
      'Paying by QR (eSewa, Khalti or bank)? Upload the proof: an admin checks '
      'it by hand.';

  /// Instant bookings.
  static const String instantBooking =
      'Instant booking: the Owner accepts automatically. Pay online with '
      'eSewa within the time shown, or the dates are released.';

  /// The Owner delivers and collects.
  static const String deliveryByOwner =
      'The Owner brings the item to your address and collects it there at '
      'the end. Your exact address is shared with the Owner only after the '
      'payment is verified.';

  /// The delivery fee.
  static const String deliveryFeeToOwner =
      'The delivery fee goes to the Owner in full. Sapati takes no '
      'commission on it.';

  /// The map.
  static const String mapPinApproximate =
      'Drag the map so the pin sits on your door. The pin helps the Owner '
      'find you; it is not a verified address.';

  /// Chat.
  static const String chatMasking =
      'Phone numbers, e-mail addresses and links are hidden until the payment '
      'is verified. Keep all payments in the app.';

  /// Trust badges.
  static const String badgesMeaning =
      '"ID verified" means an admin checked the ID. Ratings come only from '
      'completed bookings.';

  /// Prohibited items. The check reads the title only.
  static const String prohibitedItemsCheck =
      'These things cannot be listed. The app checks the title of a listing, '
      'and Sapati can pause a listing that is on the list under another name.';

  static const String prohibitedItemsDraft =
      'This list is a draft and may still change. If you are not sure about '
      'an item, ask support first.';

  /// Peer-to-Peer, on the listing and above every conversation.
  static const String peerToPeer =
      'Sapati does not handle money here: no payment, deposit, delivery or '
      'insurance. You and the other person agree everything yourselves. '
      'Nothing in a message is hidden, so be careful what you share.';
}
