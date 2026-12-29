import 'package:material_ui/material_ui.dart';

import 'empty_state.dart';

/// Simple scrollable data table for admin screens.
/// Pass [columns] (header labels) and [rows] (cell widgets per row).
class AdminDataTable extends StatelessWidget {
  const AdminDataTable({
    required this.columns,
    required this.rows,
    this.emptyTitle = 'Nothing here yet',
    this.more,
    super.key,
  });

  final List<String> columns;
  final List<List<Widget>> rows;
  final String emptyTitle;

  /// The end of the table while there are more rows (`MoreRows`).
  final Widget? more;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty && more == null) return EmptyState(title: emptyTitle);
    final table = Card(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SingleChildScrollView(
          child: DataTable(
            columns: [
              for (final c in columns) DataColumn(label: Text(c)),
            ],
            rows: [
              for (final r in rows)
                DataRow(cells: [for (final cell in r) DataCell(cell)]),
            ],
          ),
        ),
      ),
    );
    if (more == null) return table;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [Flexible(child: table), more!],
    );
  }
}
