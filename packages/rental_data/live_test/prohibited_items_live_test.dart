@Timeout(Duration(minutes: 1))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:rental_data/rental_data.dart';
import 'package:rental_data/repositories/supabase/supabase_repositories.dart';

import 'support/local_stack.dart';
import 'support/people.dart';

/// The prohibited items list against the real API.
void main() {
  test('an admin adds a group, and users read it', () async {
    final admin = await Person.newAdmin('List Admin');
    final user = await Person.signUp('Ram');
    final desk = SupabaseProhibitedItemsRepository(admin.client);
    final app = SupabaseProhibitedItemsRepository(user.client);

    expect((await app.list()).match('Hunting rifle'), isNotNull);
    expect(await errorCode(app.adminList), 'NOT_ADMIN');

    final word = 'testword${DateTime.now().microsecondsSinceEpoch}';
    final saved = await desk.save(
      ProhibitedItem(name: 'Group $word', words: [word.toUpperCase()]),
    );
    expect(saved.words, [word]);
    expect((await app.list()).match('A $word!')?.item.id, saved.id);

    await desk.save(saved.copyWith(active: false));
    expect((await app.list()).match('A $word!'), isNull);
    expect(
      (await desk.adminList()).items.any((i) => i.id == saved.id),
      isTrue,
    );
  });
}
