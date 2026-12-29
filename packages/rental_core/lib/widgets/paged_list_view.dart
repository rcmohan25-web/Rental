import 'package:material_ui/material_ui.dart';

import '../lists/list_page.dart';
import 'primary_button.dart';

/// The end of a list that is not shown completely: how much is shown, and the button for the next
/// part. Never show a part of a list without it.
class MoreRows extends StatelessWidget {
  const MoreRows({required this.page, required this.onMore, super.key});

  final ListPage<Object?> page;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final count = page.items.length;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            page.moreFailed
                ? 'Could not load more. Please try again.'
                : 'First $count shown. There are more.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          SecondaryButton(
            label: page.loadingMore ? 'Loading' : 'Show more',
            onPressed: page.loadingMore ? null : onMore,
          ),
        ],
      ),
    );
  }
}

/// A scrolling list of the loaded rows of [page], with [MoreRows] at the end while there are more.
class PagedListView<T> extends StatelessWidget {
  const PagedListView({
    required this.page,
    required this.onMore,
    required this.itemBuilder,
    this.separator = const SizedBox(height: 12),
    this.padding,
    this.header = const [],
    this.footer,
    super.key,
  });

  final ListPage<T> page;
  final VoidCallback onMore;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final Widget separator;
  final EdgeInsetsGeometry? padding;

  /// Widgets above the rows that scroll with them.
  final List<Widget> header;

  /// A last widget under the rows.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final ends = [
      if (page.hasMore) MoreRows(page: page, onMore: onMore),
      if (footer != null) footer!,
    ];
    final rows = page.items.length;
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: padding,
      itemCount: header.length + rows + ends.length,
      separatorBuilder: (_, __) => separator,
      itemBuilder: (context, i) {
        if (i < header.length) return header[i];
        final row = i - header.length;
        return row < rows
            ? itemBuilder(context, page.items[row])
            : ends[row - rows];
      },
    );
  }
}
