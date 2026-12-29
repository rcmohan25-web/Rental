@Timeout(Duration(minutes: 1))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:rental_data/rental_data.dart';
import 'package:rental_data/repositories/supabase/supabase_repositories.dart';

import 'support/local_stack.dart';
import 'support/people.dart';

/// A complaint against the real API: a user sends it, an admin answers it.
void main() {
  test('a complaint is numbered, answered and read by its sender', () async {
    final sender = await Person.signUp('Asha');
    final other = await Person.signUp('Bikash');
    final admin = await Person.newAdmin('Complaints Admin');
    final mine = SupabaseComplaintRepository(sender.client);
    final desk = SupabaseAdminComplaintRepository(admin.client);

    final sent = await mine.submit(
      category: ComplaintCategory.privacy,
      description: 'Please tell me which photos you keep.',
    );
    expect(sent.number, matches(RegExp(r'^C-\d{4}-\d{5}$')));
    expect(sent.dueAt.isAfter(sent.createdAt), isTrue);
    expect(await SupabaseComplaintRepository(other.client).mine(), isEmpty);
    expect(
      await errorCode(
        () => SupabaseAdminComplaintRepository(sender.client).list(),
      ),
      'NOT_ADMIN',
    );

    final row =
        (await desk.list()).items.firstWhere((r) => r.complaint.id == sent.id);
    expect(row.complaint.number, sent.number);
    await desk.startReview(sent.id);
    await desk.close(sent.id, upheld: true, answer: 'Only your ID photo.');
    final read = (await mine.mine()).single;
    expect(read.status, ComplaintStatus.resolved);
    expect(read.answer, 'Only your ID photo.');
  });
}
