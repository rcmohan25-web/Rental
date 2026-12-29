import 'package:rental_core/rental_core.dart' show AppException, HonestyTexts;

import '../../models/models.dart';
import '../admin_terms_repository.dart';

/// In-memory terms: version 1 published for each audience. Prototype wording only.
class FakeAdminTermsRepository implements AdminTermsRepository {
  FakeAdminTermsRepository({this.latency = Duration.zero}) {
    for (final audience in TermsAudience.values) {
      _docs.add(_doc(audience, 1, TermsStatus.published));
    }
  }

  final Duration latency;
  final List<TermsDocument> _docs = [];
  int _counter = 0;

  TermsDocument _doc(
    TermsAudience a,
    int version,
    TermsStatus status, {
    String? body,
  }) {
    _counter++;
    return TermsDocument(
      id: 'fake-terms-$_counter',
      title: switch (a) {
        TermsAudience.privacy => 'privacy policy',
        TermsAudience.peerToPeer => 'Peer-to-Peer terms',
        _ => '${a.wire} terms',
      },
      version: '$version',
      body: body ??
          (a == TermsAudience.privacy
              ? HonestyTexts.privacySummary
              : 'Prototype terms, not legal advice. Sapati operates the Rental platform.'),
      status: status,
      audience: a,
      createdAt: DateTime.now().toUtc().add(Duration(seconds: _counter)),
      publishedAt: DateTime.now().toUtc(),
    );
  }

  /// The published version of [audience], for the other fakes.
  TermsDocument? active(TermsAudience audience) =>
      _docs.where((d) => d.audience == audience && d.isActive).firstOrNull;

  @override
  Future<List<TermsDocument>> listAll() async {
    await Future<void>.delayed(latency);
    return [..._docs]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<void> publish({
    required TermsAudience audience,
    required String body,
  }) async {
    await Future<void>.delayed(latency);
    if (body.trim().isEmpty) {
      throw const AppException('Text needed.', code: 'INVALID_VALUE');
    }
    var latest = 0;
    for (var i = 0; i < _docs.length; i++) {
      final d = _docs[i];
      if (d.audience != audience) continue;
      latest = int.tryParse(d.version) ?? latest;
      if (d.status == TermsStatus.published) {
        _docs[i] = TermsDocument(
          id: d.id,
          title: d.title,
          version: d.version,
          body: d.body,
          status: TermsStatus.archived,
          audience: d.audience,
          createdAt: d.createdAt,
          publishedAt: d.publishedAt,
        );
      }
    }
    _docs.add(
      _doc(
        audience,
        latest + 1,
        TermsStatus.published,
        body: body.trim(),
      ),
    );
  }
}
