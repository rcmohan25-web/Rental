/// The database still stores the words used before Phase 2, where `renter` meant the person who
/// lends (today the Owner) and `borrower` the person who takes (today the Renter). These helpers
/// turn such text into today's words before it is shown. See docs/adr/ADR-007.
library;

final _oldRole = RegExp(r'\b(renter|borrower)\b');

/// Both words are replaced in one pass, so a word that was just replaced is never replaced again.
/// Only the lower-case stored words change; "Renter" in today's texts stays. The stored name of the
/// Peer-to-Peer terms becomes readable too.
String roleWordsFromDb(String text) => text
    .replaceAllMapped(
      _oldRole,
      (m) => m[1] == 'renter' ? 'owner' : 'renter',
    )
    .replaceAll('peer_to_peer', 'Peer-to-Peer');

/// `terms_documents.title` is made by the database, for example `renter terms` for the Owner's
/// terms. Any other title is returned unchanged.
String termsTitleFromDb(String title) => switch (title) {
      'general terms' => 'General terms',
      'borrower terms' => 'Renter terms',
      'renter terms' => 'Owner terms',
      _ => title,
    };
