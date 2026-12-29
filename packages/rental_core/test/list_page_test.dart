import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

List<Map<String, dynamic>> _rows(int from, int count) => [
      for (var i = from; i < from + count; i++) {'id': i, 'cursor': 'after-$i'},
    ];

int _id(Map<String, dynamic> row) => row['id'] as int;

void main() {
  test('one row more than asked for means there is another page', () {
    final page = ListPage.fromRows(_rows(1, 4), 3, _id);
    expect(page.items, [1, 2, 3]);
    expect(page.next, 'after-3', reason: 'the last row that is shown');

    final end = ListPage.fromRows(_rows(4, 3), 3, _id);
    expect(end.hasMore, isFalse);
    final all = page.followedBy(end);
    expect(all.items, [1, 2, 3, 4, 5, 6]);
    expect(all.hasMore, isFalse);

    expect(ListPage.fromRows(null, 3, _id).isEmpty, isTrue);
  });

  test('parts of a list in memory fit together', () {
    final all = [for (var i = 0; i < 7; i++) i];
    final read = <int>[];
    String? after;
    do {
      final page = ListPage.part(all, after, 3);
      read.addAll(page.items);
      after = page.next;
    } while (after != null);
    expect(read, all);
  });

  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
        MaterialApp(home: Scaffold(body: child)),
      );

  testWidgets('a part of a list says so and offers the rest', (tester) async {
    var taps = 0;
    Widget list(ListPage<int> page) => PagedListView(
          page: page,
          onMore: () => taps++,
          itemBuilder: (_, i) => Text('row $i'),
        );
    const page = ListPage([1, 2], next: 'x');

    await pump(tester, list(page));
    expect(find.text('First 2 shown. There are more.'), findsOneWidget);
    await tester.tap(find.text('Show more'));
    expect(taps, 1);

    await pump(tester, list(page.waiting()));
    await tester.tap(find.text('Loading'), warnIfMissed: false);
    expect(taps, 1, reason: 'one request at a time');

    await pump(tester, list(page.failed()));
    expect(find.textContaining('Could not load more'), findsOneWidget);
    await tester.tap(find.text('Show more'));
    expect(taps, 2);

    await pump(tester, list(const ListPage([1, 2])));
    expect(find.text('row 2'), findsOneWidget);
    expect(find.text('Show more'), findsNothing);
  });

  testWidgets('a long table keeps the button in sight', (tester) async {
    final page = ListPage([for (var i = 0; i < 50; i++) i], next: 'x');
    await pump(
      tester,
      AdminDataTable(
        columns: const ['Row'],
        rows: [
          for (final i in page.items) [Text('$i')],
        ],
        more: MoreRows(page: page, onMore: () {}),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Show more').hitTestable(), findsOneWidget);
  });
}
