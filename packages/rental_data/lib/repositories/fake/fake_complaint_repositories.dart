import 'package:rental_core/rental_core.dart' show AppException, ListPage;

import '../complaint_repository.dart';

// Fakes. Same rules as the SQL in 20270107010000_complaints.sql.

Never _fail(String code) => throw AppException(code, code: code);

/// The complaints both fakes share: the app sends them, the admin answers.
class FakeComplaintStore {
  FakeComplaintStore({this.responseDays = 15, DateTime Function()? now})
      : now = now ?? DateTime.now;

  final int responseDays;
  final DateTime Function() now;

  /// Newest last.
  final List<Complaint> all = [];

  void replace(Complaint c) => all[all.indexWhere((x) => x.id == c.id)] = c;
}

class FakeComplaintRepository implements ComplaintRepository {
  FakeComplaintRepository({
    FakeComplaintStore? store,
    this.latency = Duration.zero,
  }) : store = store ?? FakeComplaintStore();

  final FakeComplaintStore store;
  final Duration latency;

  @override
  Future<Complaint> submit({
    required ComplaintCategory category,
    required String description,
    String? bookingId,
  }) async {
    await Future<void>.delayed(latency);
    final text = description.trim();
    if (text.length < ComplaintLimits.minText ||
        text.length > ComplaintLimits.maxText) {
      _fail('INVALID_VALUE');
    }
    final open = store.all.where((c) => c.status.isOpen).toList();
    for (final c in open) {
      if (c.category == category &&
          c.description == text &&
          c.bookingId == bookingId) {
        return c;
      }
    }
    if (open.length >= ComplaintLimits.maxOpen) _fail('RATE_LIMITED');
    final n = store.all.length + 1;
    final at = store.now().toUtc();
    final complaint = Complaint(
      id: 'complaint-$n',
      number: 'C-${at.year}-${'$n'.padLeft(5, '0')}',
      category: category,
      description: text,
      status: ComplaintStatus.received,
      createdAt: at,
      dueAt: at.add(Duration(days: store.responseDays)),
      bookingId: bookingId,
    );
    store.all.add(complaint);
    return complaint;
  }

  @override
  Future<List<Complaint>> mine() async {
    await Future<void>.delayed(latency);
    return store.all.reversed.toList();
  }
}

class FakeAdminComplaintRepository implements AdminComplaintRepository {
  FakeAdminComplaintRepository({
    FakeComplaintStore? store,
    this.latency = Duration.zero,
  }) : store = store ?? FakeComplaintStore();

  final FakeComplaintStore store;
  final Duration latency;

  @override
  Future<ListPage<AdminComplaint>> list({
    bool open = true,
    String? after,
    int limit = ListPage.size,
  }) async {
    await Future<void>.delayed(latency);
    final list = store.all.where((c) => c.status.isOpen == open).toList()
      ..sort(
        (a, b) => open
            ? a.dueAt.compareTo(b.dueAt)
            : b.closedAt!.compareTo(a.closedAt!),
      );
    return ListPage.part(
      [
        for (final c in list)
          AdminComplaint(
            complaint: c,
            userName: 'Demo user',
            closedByName: open ? null : 'Sapati Admin',
          ),
      ],
      after,
      limit,
    );
  }

  Future<void> _update(
    String id,
    ComplaintStatus status,
    String? answer,
  ) async {
    await Future<void>.delayed(latency);
    final matches = store.all.where((c) => c.id == id);
    if (matches.isEmpty) _fail('NOT_FOUND');
    final c = matches.first;
    if (!c.status.isOpen || c.status == status) _fail('INVALID_STATE');
    store.replace(
      Complaint(
        id: c.id,
        number: c.number,
        category: c.category,
        description: c.description,
        status: status,
        createdAt: c.createdAt,
        dueAt: c.dueAt,
        bookingId: c.bookingId,
        itemTitle: c.itemTitle,
        answer: answer,
        closedAt: status.isOpen ? null : store.now().toUtc(),
      ),
    );
  }

  @override
  Future<void> startReview(String id) =>
      _update(id, ComplaintStatus.inReview, null);

  @override
  Future<void> close(
    String id, {
    required bool upheld,
    required String answer,
  }) async {
    final text = answer.trim();
    if (text.isEmpty) _fail('NOTE_REQUIRED');
    if (text.length < ComplaintLimits.minAnswer ||
        text.length > ComplaintLimits.maxText) {
      _fail('INVALID_VALUE');
    }
    await _update(
      id,
      upheld ? ComplaintStatus.resolved : ComplaintStatus.rejected,
      text,
    );
  }
}
