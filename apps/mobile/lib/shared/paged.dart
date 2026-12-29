import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_core/rental_core.dart' show ListPage;

/// Loads the page that starts at [after]; null is the start of the list.
typedef LoadPage<T> = Future<ListPage<T>> Function(String? after);

/// A long list that grows page by page. Invalidate its provider to load it again from the start.
class PagedNotifier<T> extends AsyncNotifier<ListPage<T>> {
  PagedNotifier(this._create);

  final LoadPage<T> Function(Ref ref) _create;
  late LoadPage<T> _load;

  @override
  Future<ListPage<T>> build() {
    _load = _create(ref);
    return _load(null);
  }

  Future<void> loadMore() async {
    final page = state.value;
    if (page == null || !page.hasMore || page.loadingMore || state.isLoading) {
      return;
    }
    final waiting = page.waiting();
    state = AsyncData(waiting);
    ListPage<T> next;
    try {
      next = page.followedBy(await _load(page.next));
    } catch (_) {
      next = page.failed();
    }
    // The list was closed, or loaded again from the start in the meantime.
    if (!ref.mounted || !identical(state.value, waiting)) return;
    state = AsyncData(next);
  }
}
