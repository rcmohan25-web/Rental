import 'package:flutter_test/flutter_test.dart';
import 'package:rental_core/rental_core.dart' show AppException;
import 'package:rental_data/rental_data.dart';

Matcher _code(String code) =>
    throwsA(isA<AppException>().having((e) => e.code, 'code', code));

void main() {
  late DateTime now;
  late FakeComplaintStore store;
  late FakeComplaintRepository user;
  late FakeAdminComplaintRepository admin;

  setUp(() {
    now = DateTime.utc(2027, 1, 7, 9);
    store = FakeComplaintStore(now: () => now);
    user = FakeComplaintRepository(store: store);
    admin = FakeAdminComplaintRepository(store: store);
  });

  Future<Complaint> send(String text) =>
      user.submit(category: ComplaintCategory.payment, description: text);

  test('reads the JSON of the server', () {
    final row = AdminComplaint.fromJson(const {
      'id': 'c1',
      'number': 'C-2027-00001',
      'booking_id': null,
      'item_title': null,
      'category': 'privacy',
      'description': 'Please delete my old photos.',
      'status': 'rejected',
      'created_at': '2027-01-07T09:00:00+00:00',
      'due_at': '2027-01-22T09:00:00+00:00',
      'answer': 'They are deleted already.',
      'closed_at': '2027-01-08T09:00:00+00:00',
      'user_name': 'Asha',
      'user_status': 'suspended',
      'closed_by_name': 'Admin',
    });
    expect(row.complaint.category, ComplaintCategory.privacy);
    expect(row.complaint.status, ComplaintStatus.rejected);
    expect(row.complaint.dueAt.toUtc(), DateTime.utc(2027, 1, 22, 9));
    expect(row.userStatus, 'suspended');
  });

  test('a complaint gets a number and a deadline, and is late after it',
      () async {
    final c = await send('The refund never arrived.');
    expect(c.number, 'C-2027-00001');
    expect(c.status, ComplaintStatus.received);
    expect(c.dueAt, now.add(const Duration(days: 15)));
    expect(c.isLate(now), isFalse);
    expect(c.isLate(now.add(const Duration(days: 16))), isTrue);
    expect(await send('  The refund never arrived. '), c);
  });

  test('refuses short text and a sixth open complaint', () async {
    await expectLater(send('Too short'), _code('INVALID_VALUE'));
    for (var i = 0; i < ComplaintLimits.maxOpen; i++) {
      await send('Complaint about payment $i');
    }
    await expectLater(send('One complaint too many'), _code('RATE_LIMITED'));
  });

  test('the user reads the answer, and closed stays closed', () async {
    final c = await send('The refund never arrived.');
    await admin.startReview(c.id);
    expect((await user.mine()).single.status, ComplaintStatus.inReview);
    await expectLater(admin.startReview(c.id), _code('INVALID_STATE'));
    await expectLater(
      admin.close(c.id, upheld: true, answer: ' '),
      _code('NOTE_REQUIRED'),
    );
    await admin.close(c.id, upheld: true, answer: 'Paid today.');
    expect((await user.mine()).single.answer, 'Paid today.');
    expect((await admin.list()).items, isEmpty);
    expect((await admin.list(open: false)).items.single.complaint.id, c.id);
    await expectLater(
      admin.close(c.id, upheld: false, answer: 'Changed my mind.'),
      _code('INVALID_STATE'),
    );
  });
}
