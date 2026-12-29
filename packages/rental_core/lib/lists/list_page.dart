/// A part of a long list. [next] is the place where the following page starts, null at the end of
/// the list; pass it back as it is.
///
/// Every long list is read this way, so that no row is out of reach and a screen can always tell
/// whether there is more ([hasMore]).
class ListPage<T> {
  const ListPage(
    this.items, {
    this.next,
    this.loadingMore = false,
    this.moreFailed = false,
  });

  /// A page from [rows], read with one row more than [limit] to know whether another page exists.
  /// Each row carries its place in the list as `cursor` (contract section 1.3).
  factory ListPage.fromRows(
    Object? rows,
    int limit,
    T Function(Map<String, dynamic> row) parse,
  ) {
    final all = [
      for (final row in (rows as List? ?? const []))
        Map<String, dynamic>.from(row as Map),
    ];
    final shown = all.length > limit ? all.sublist(0, limit) : all;
    return ListPage(
      [for (final row in shown) parse(row)],
      next: all.length > limit ? shown.last['cursor'] as String? : null,
    );
  }

  /// The page of [all] that starts at [after]. For the in-memory repositories.
  factory ListPage.part(List<T> all, String? after, int limit) {
    final start = after == null ? 0 : int.parse(after);
    final end = start + limit;
    return ListPage(
      all.skip(start).take(limit).toList(),
      next: end < all.length ? '$end' : null,
    );
  }

  /// How many rows a list asks for at a time.
  static const int size = 50;

  final List<T> items;
  final String? next;

  /// Set by the screen's controller while the next page loads, or when that failed.
  final bool loadingMore;
  final bool moreFailed;

  bool get hasMore => next != null;

  /// Nothing at all, not only an empty part of a longer list.
  bool get isEmpty => items.isEmpty && !hasMore;

  ListPage<T> waiting() => ListPage(items, next: next, loadingMore: true);

  ListPage<T> failed() => ListPage(items, next: next, moreFailed: true);

  /// This page with the following one added.
  ListPage<T> followedBy(ListPage<T> more) =>
      ListPage([...items, ...more.items], next: more.next);
}
