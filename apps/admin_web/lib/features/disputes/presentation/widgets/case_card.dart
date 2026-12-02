import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

/// The tone of a case flag chip.
StatusTone flagTone(CaseFlag flag) => switch (flag) {
      CaseFlag.lateReturn || CaseFlag.receiptConcern => StatusTone.warning,
      CaseFlag.escalated => StatusTone.info,
      CaseFlag.damageReport ||
      CaseFlag.returnIssue ||
      CaseFlag.overdue ||
      CaseFlag.codeLocked =>
        StatusTone.danger,
    };

/// One case in a queue: item, parties, dates, status and flags. [trailing] holds the actions.
/// Owner: Mohan.
class CaseCard extends StatelessWidget {
  const CaseCard({
    required this.item,
    this.onOpen,
    this.trailing,
    super.key,
  });

  final AdminCase item;
  final VoidCallback? onOpen;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final o = item.order;
    final b = o.booking;
    return Card(
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      o.itemTitle,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  StatusChip(label: b.status.label, tone: b.status.tone),
                ],
              ),
              const SizedBox(height: 4),
              Text('Renter ${o.lenderName}  |  Borrower ${o.borrowerName}'),
              Text(Formatters.dateRange(b.startDate, b.endDate)),
              Text(
                'Deposit held ${Formatters.npr(b.deposit)}  |  Renter earning '
                '${Formatters.npr(b.renterEarning)}',
                style: const TextStyle(color: BrandColors.textMuted),
              ),
              if (item.flags.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final f in item.flags)
                      StatusChip(
                        label: f == CaseFlag.lateReturn && item.lateDays > 0
                            ? '${f.label} (${item.lateDays} '
                                '${item.lateDays == 1 ? 'day' : 'days'})'
                            : f.label,
                        tone: flagTone(f),
                      ),
                  ],
                ),
              ],
              if (trailing != null) ...[
                const SizedBox(height: 12),
                trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
