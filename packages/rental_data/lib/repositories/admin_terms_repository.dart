import '../models/models.dart';

/// Terms versions for the admin (RPC `admin_publish_terms`).
abstract class AdminTermsRepository {
  /// Every version of every audience, newest first. Old terms without an audience may appear.
  Future<List<TermsDocument>> listAll();

  /// Publishes a new version and archives the previous one. Applies to new requests only.
  Future<void> publish({required TermsAudience audience, required String body});
}
