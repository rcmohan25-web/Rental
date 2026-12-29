// Barrel for every repository interface, grouped by domain. Implementations live in
// fake/ (in memory) and supabase/ (live); backend.dart picks one.

// Identity and account
export 'auth_repository.dart';
export 'kyc_repository.dart';
export 'profile_repository.dart';
export 'trust_repository.dart';

// Catalogue
export 'auto_accept_repository.dart';
export 'item_repository.dart';
export 'listing_repository.dart';
export 'marketplace_repository.dart';
export 'prohibited_items_repository.dart';

// Bookings and payments
export 'agreement_repository.dart';
export 'booking_repository.dart';
export 'renter_payment_repository.dart';
export 'delivery_repository.dart';
export 'gateway_payment_repository.dart';
export 'owner_booking_repository.dart';

// Handover, return and settlement
export 'renter_handover_repository.dart';
export 'handover_photos_repository.dart';
export 'ledger_kind.dart';
export 'owner_handover_repository.dart';

// Messaging, reviews and safety
export 'chat_repository.dart';
export 'conversation_repository.dart';
export 'complaint_repository.dart';
export 'notification_repository.dart';
export 'push_repository.dart';
export 'review_repository.dart';
export 'safety_repositories.dart';

// Admin panel
export 'admin_case_repository.dart';
export 'admin_insight_repositories.dart';
export 'admin_kyc_repository.dart';
export 'admin_ledger_repository.dart';
export 'admin_moderation_repository.dart';
export 'admin_order_repository.dart';
export 'admin_payment_repository.dart';
export 'admin_settings_repository.dart';
export 'admin_terms_repository.dart';
export 'admin_user_repository.dart';
export 'two_step_repository.dart';

// Platform
export 'image_upload.dart';
export 'release_repositories.dart';
export 'settings_repository.dart';
